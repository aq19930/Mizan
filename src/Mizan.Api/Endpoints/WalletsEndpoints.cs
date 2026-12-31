using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using Mizan.Application.Interfaces;
using Mizan.Contracts.Wallets;
using Mizan.Domain.Entities;
using Mizan.Domain.Enums;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Api.Endpoints;

internal static class WalletsEndpoints
{
    // Only bootstrap writes share this primary key. Other wallets retain independent IDs.
    internal static Guid FirstWalletId(Guid owner)
    {
        var bytes = System.Text.Encoding.UTF8.GetBytes($"Mizan:first-wallet:{owner:N}");
        return new Guid(System.Security.Cryptography.SHA256.HashData(bytes).AsSpan(0, 16));
    }

    internal static void MapWalletsEndpoints(this IEndpointRouteBuilder routes)
    {
        // -----------------------------------------------------------------------------
        // Wallets
        // -----------------------------------------------------------------------------
        routes.MapGet("/api/wallets", async (ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var wallets = await db.Wallets
                .Where(w => w.UserId == userId.Value)
                .OrderByDescending(w => w.CreatedAt)
                .Select(w => new WalletResponse(w.Id, w.Name, w.InitialBalance, w.CurrentBalance, w.Currency, w.CreatedAt, w.LastUpdated))
                .ToListAsync();

            return Results.Ok(wallets);
        }).RequireAuthorization();

        routes.MapPost("/api/wallets", async (
            CreateWalletRequest req,
            ClaimsPrincipal principal,
            MizanDbContext db,
            IBalanceEngine balanceEngine) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var existingWallet = await db.Wallets
                .Include(w => w.Transactions)
                .FirstOrDefaultAsync(w => w.UserId == userId.Value);

            if (existingWallet != null)
            {
                // Registration creates an empty primary wallet before onboarding.
                var bootstrap = existingWallet.InitialBalance == 0m && existingWallet.CurrentBalance == 0m &&
                    existingWallet.Transactions.Count == 0 && existingWallet.Name is "Main Wallet" or "المحفظة الرئيسية";
                if ((!bootstrap && !string.IsNullOrWhiteSpace(req.Name) && req.Name != existingWallet.Name) ||
                    !string.Equals(existingWallet.Currency, req.Currency ?? "SAR", StringComparison.OrdinalIgnoreCase))
                    return Results.Conflict(new { error = "Wallet already exists." });
                if (!bootstrap && existingWallet.InitialBalance == req.InitialBalance)
                    return Results.Ok(new WalletResponse(existingWallet.Id, existingWallet.Name,
                        existingWallet.InitialBalance, existingWallet.CurrentBalance, existingWallet.Currency,
                        existingWallet.CreatedAt, existingWallet.LastUpdated));
                if (existingWallet.InitialBalance != 0m)
                    return Results.Conflict(new { error = "Wallet already initialized." });
                existingWallet.Name = string.IsNullOrWhiteSpace(req.Name) ? existingWallet.Name : req.Name;
                existingWallet.InitialBalance = req.InitialBalance;
                existingWallet.Currency = req.Currency ?? "SAR";
                existingWallet.LastUpdated = DateTime.UtcNow;

                var bal = existingWallet.InitialBalance;
                foreach (var tx in existingWallet.Transactions)
                {
                    bal = balanceEngine.CalculateNewBalance(bal, tx.TransactionType, tx.Amount, tx.Fee);
                }
                existingWallet.CurrentBalance = bal;

                await db.SaveChangesAsync();

                return Results.Ok(new WalletResponse(
                    existingWallet.Id,
                    existingWallet.Name,
                    existingWallet.InitialBalance,
                    existingWallet.CurrentBalance,
                    existingWallet.Currency,
                    existingWallet.CreatedAt,
                    existingWallet.LastUpdated
                ));
            }

            var wallet = new Wallet
            {
                Id = FirstWalletId(userId.Value),
                UserId = userId.Value,
                Name = req.Name,
                InitialBalance = req.InitialBalance,
                CurrentBalance = req.InitialBalance,
                Currency = req.Currency ?? "SAR"
            };

            db.Wallets.Add(wallet);
            try
            {
                await db.SaveChangesAsync();
            }
            catch (DbUpdateException)
            {
                if (await db.Wallets.AnyAsync(w => w.Id == wallet.Id && w.UserId == userId.Value))
                    return Results.Conflict();
                throw;
            }

            return Results.Ok(new WalletResponse(
                wallet.Id,
                wallet.Name,
                wallet.InitialBalance,
                wallet.CurrentBalance,
                wallet.Currency,
                wallet.CreatedAt,
                wallet.LastUpdated
            ));
        }).RequireAuthorization();

        routes.MapPut("/api/wallets/{id:guid}", async (
            Guid id,
            UpdateWalletRequest req,
            ClaimsPrincipal principal,
            MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var wallet = await db.Wallets.FirstOrDefaultAsync(w => w.Id == id && w.UserId == userId.Value);
            if (wallet == null) return Results.NotFound();

            wallet.Name = req.Name;
            wallet.CurrentBalance = req.CurrentBalance;
            wallet.LastUpdated = DateTime.UtcNow;

            await db.SaveChangesAsync();

            return Results.Ok(new WalletResponse(
                wallet.Id,
                wallet.Name,
                wallet.InitialBalance,
                wallet.CurrentBalance,
                wallet.Currency,
                wallet.CreatedAt,
                wallet.LastUpdated
            ));
        }).RequireAuthorization();
    }
}
