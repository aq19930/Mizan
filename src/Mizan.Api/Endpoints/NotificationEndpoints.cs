using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using Mizan.Domain.Entities;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Api.Endpoints;

internal static class NotificationEndpoints
{
    internal static void MapNotificationEndpoints(this IEndpointRouteBuilder routes)
    {
        // -----------------------------------------------------------------------------
        // FCM Device Token Management
        // -----------------------------------------------------------------------------
        routes.MapPost("/api/notifications/fcm-token", async (
            RegisterFcmTokenRequest req,
            ClaimsPrincipal principal,
            MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();
            if (string.IsNullOrWhiteSpace(req.Token))
                return Results.BadRequest(new { error = "Token is required." });

            // Deactivate existing duplicate tokens for other users/devices
            var duplicates = await db.UserDeviceTokens
                .Where(t => t.Token == req.Token && t.UserId != userId.Value)
                .ToListAsync();
            foreach (var dup in duplicates)
            {
                dup.IsActive = false;
                dup.LastUpdatedAt = DateTime.UtcNow;
            }

            var existing = await db.UserDeviceTokens
                .FirstOrDefaultAsync(t => t.UserId == userId.Value && t.Token == req.Token);

            if (existing != null)
            {
                existing.IsActive = true;
                existing.DeviceType = req.DeviceType ?? existing.DeviceType;
                existing.LastUpdatedAt = DateTime.UtcNow;
            }
            else
            {
                db.UserDeviceTokens.Add(new UserDeviceToken
                {
                    UserId = userId.Value,
                    Token = req.Token,
                    DeviceType = req.DeviceType ?? "android",
                    IsActive = true,
                    CreatedAt = DateTime.UtcNow,
                    LastUpdatedAt = DateTime.UtcNow
                });
            }

            await db.SaveChangesAsync();
            return Results.Ok(new { success = true });
        }).RequireAuthorization();

        routes.MapDelete("/api/notifications/fcm-token", async (
            [AsParameters] DeactivateFcmTokenRequest req,
            ClaimsPrincipal principal,
            MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            if (string.IsNullOrWhiteSpace(req.Token))
            {
                return Results.BadRequest(new { error = "Token is required." });
            }

            var existing = await db.UserDeviceTokens
                .FirstOrDefaultAsync(t => t.UserId == userId.Value && t.Token == req.Token);

            if (existing != null)
            {
                existing.IsActive = false;
                existing.LastUpdatedAt = DateTime.UtcNow;
                await db.SaveChangesAsync();
            }

            return Results.Ok(new { success = true });
        }).RequireAuthorization();
    }
}

// -----------------------------------------------------------------------------
// FCM Notification DTOs
// -----------------------------------------------------------------------------
public record RegisterFcmTokenRequest(string Token, string? DeviceType);
public record DeactivateFcmTokenRequest(string Token);
