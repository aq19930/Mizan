using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using Mizan.Contracts.Auth;
using Mizan.Domain.Entities;
using Mizan.Infrastructure.Persistence;
using Mizan.Infrastructure.Services;

namespace Mizan.Api.Endpoints;

internal static class IdentityEndpoints
{
    internal static void MapIdentityEndpoints(this IEndpointRouteBuilder routes)
    {
        // -----------------------------------------------------------------------------
        // Authentication (Rate-limited via auth-policy)
        // -----------------------------------------------------------------------------
        routes.MapPost("/api/auth/register", async (
            RegisterRequest req,
            MizanDbContext db,
            IPasswordHasher hasher,
            IJwtTokenService jwt, AuthTickets tickets) =>
        {
            if (string.IsNullOrWhiteSpace(req.FullName) || req.FullName.Trim().Length < 2)
                return Results.BadRequest(new { error = "Full name must be at least 2 characters." });

            if (string.IsNullOrWhiteSpace(req.Email) || !req.Email.Contains('@'))
                return Results.BadRequest(new { error = "A valid email address is required." });

            if (string.IsNullOrWhiteSpace(req.Password) || req.Password.Length < 8)
                return Results.BadRequest(new { error = "Password must be at least 8 characters long." });

            if (await db.Users.AnyAsync(u => u.Email.ToLower() == req.Email.ToLower()))
                return Results.Conflict(new { error = "An account with this email already exists." });

            var user = new User
            {
                FullName = req.FullName.Trim(),
                Email = req.Email.Trim().ToLowerInvariant(),
                PasswordHash = hasher.HashPassword(req.Password),
                PreferredLanguage = req.PreferredLanguage ?? "ar",
                PreferredCurrency = req.PreferredCurrency ?? "SAR",
                CreatedAt = DateTime.UtcNow
            };

            var defaultWallet = new Wallet
            {
                UserId = user.Id,
                Name = user.PreferredLanguage == "ar" ? "المحفظة الرئيسية" : "Main Wallet",
                InitialBalance = 0,
                CurrentBalance = 0,
                Currency = user.PreferredCurrency
            };

            user.Wallets.Add(defaultWallet);
            db.Users.Add(user);
            await db.SaveChangesAsync();

            var token = jwt.GenerateAccessToken(user);
            var refreshToken = jwt.GenerateRefreshToken();
            tickets.Issue("session", refreshToken, user, TimeSpan.FromDays(30));

            return Results.Ok(new AuthResponse(token, refreshToken, 900, user.Id, user.Email, user.FullName));
        }).RequireRateLimiting("auth-policy");

        routes.MapPost("/api/auth/login", async (
            LoginRequest req,
            MizanDbContext db,
            IPasswordHasher hasher,
            IJwtTokenService jwt, AuthTickets tickets) =>
        {
            var user = await db.Users.FirstOrDefaultAsync(u => u.Email.ToLower() == req.Email.ToLower());
            if (user == null || !hasher.VerifyPassword(req.Password, user.PasswordHash))
                return Results.Unauthorized();

            user.LastLoginAt = DateTime.UtcNow;
            await db.SaveChangesAsync();

            var token = jwt.GenerateAccessToken(user);
            var refreshToken = jwt.GenerateRefreshToken();
            tickets.Issue("session", refreshToken, user, TimeSpan.FromDays(30));

            return Results.Ok(new AuthResponse(token, refreshToken, 900, user.Id, user.Email, user.FullName));
        }).RequireRateLimiting("auth-policy");

        routes.MapPost("/api/auth/refresh", async (RefreshTokenRequest req, AuthTickets tickets, MizanDbContext db, IJwtTokenService jwt) =>
        {
            if (tickets.Redeem("session", req.RefreshToken) is not { } t ||
                await db.Users.FindAsync(t.Owner) is not User user || AuthTickets.Digest(user.PasswordHash) != t.Version)
                return Results.Unauthorized();
            var next = jwt.GenerateRefreshToken();
            tickets.Issue("session", next, user, TimeSpan.FromDays(30));
            return Results.Ok(new AuthResponse(jwt.GenerateAccessToken(user), next, 900, user.Id, user.Email, user.FullName));
        }).RequireRateLimiting("auth-policy");

        routes.MapPost("/api/auth/logout", (RefreshTokenRequest req, AuthTickets tickets) =>
        {
            tickets.Redeem("session", req.RefreshToken);
            return Results.NoContent();
        }).RequireRateLimiting("auth-policy");

        routes.MapPost("/api/auth/forgot-password", async (ForgotPasswordRequest req, MizanDbContext db, AuthTickets tickets, IConfiguration config) =>
        {
            if (string.IsNullOrWhiteSpace(req.Email)) return Results.BadRequest();
            if (string.IsNullOrWhiteSpace(config["Smtp:Host"]) || string.IsNullOrWhiteSpace(config["Smtp:From"]))
                return Results.StatusCode(503);
            var user = await db.Users.SingleOrDefaultAsync(u => u.Email == req.Email.Trim().ToLower());
            if (user == null) return Results.Accepted();
            var code = Convert.ToHexString(System.Security.Cryptography.RandomNumberGenerator.GetBytes(12));
            try
            {
                using var smtp = new System.Net.Mail.SmtpClient(config["Smtp:Host"], config.GetValue("Smtp:Port", 587))
                {
                    EnableSsl = true, Credentials = new System.Net.NetworkCredential(config["Smtp:User"], config["Smtp:Password"])
                };
                await smtp.SendMailAsync(config["Smtp:From"]!, user.Email, "Mizan | ميزان", $"رمز إعادة تعيين كلمة المرور صالح لمدة 15 دقيقة\n{code}");
                tickets.Issue("reset", code, user, TimeSpan.FromMinutes(15));
                return Results.Accepted();
            }
            catch (System.Net.Mail.SmtpException) { return Results.StatusCode(503); }
        }).RequireRateLimiting("auth-policy");

        routes.MapPost("/api/auth/reset-password", async (ResetPasswordRequest req, AuthTickets tickets, MizanDbContext db, IPasswordHasher hasher) =>
        {
            if (string.IsNullOrWhiteSpace(req.Password) || req.Password.Length < 8 ||
                tickets.Redeem("reset", req.Code?.Trim().ToUpperInvariant()) is not { } t ||
                await db.Users.FindAsync(t.Owner) is not User user || AuthTickets.Digest(user.PasswordHash) != t.Version)
                return Results.BadRequest();
            var hash = hasher.HashPassword(req.Password);
            if (!db.Database.IsRelational())
            {
                user.PasswordHash = hash;
                await db.SaveChangesAsync();
                return Results.NoContent();
            }
            var changed = await db.Users.Where(u => u.Id == user.Id && u.PasswordHash == user.PasswordHash)
                .ExecuteUpdateAsync(x => x.SetProperty(u => u.PasswordHash, hash));
            return changed == 1 ? Results.NoContent() : Results.BadRequest();
        }).RequireRateLimiting("auth-policy");

        // -----------------------------------------------------------------------------
        // Profile
        // -----------------------------------------------------------------------------
        routes.MapGet("/api/profile", async (ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var user = await db.Users.FindAsync(userId.Value);
            if (user == null) return Results.NotFound();

            return Results.Ok(new UserProfileResponse(
                user.Id,
                user.Email,
                user.FullName,
                user.PreferredLanguage,
                user.PreferredCurrency,
                user.CreatedAt
            ));
        }).RequireAuthorization();

        routes.MapPut("/api/profile", async (UpdateProfileRequest req, ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var user = await db.Users.FindAsync(userId.Value);
            if (user == null) return Results.NotFound();

            if (!string.IsNullOrWhiteSpace(req.FullName)) user.FullName = req.FullName.Trim();
            if (!string.IsNullOrWhiteSpace(req.PreferredLanguage)) user.PreferredLanguage = req.PreferredLanguage;
            if (!string.IsNullOrWhiteSpace(req.PreferredCurrency)) user.PreferredCurrency = req.PreferredCurrency;

            await db.SaveChangesAsync();

            return Results.Ok(new UserProfileResponse(
                user.Id,
                user.Email,
                user.FullName,
                user.PreferredLanguage,
                user.PreferredCurrency,
                user.CreatedAt
            ));
        }).RequireAuthorization();
    }
}
