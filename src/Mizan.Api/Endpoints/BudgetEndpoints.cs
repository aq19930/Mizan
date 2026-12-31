using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using Mizan.Application.Interfaces;
using Mizan.Contracts.Budgets;
using Mizan.Domain.Entities;
using Mizan.Domain.Enums;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Api.Endpoints;

internal static class BudgetEndpoints
{
    internal static void MapBudgetEndpoints(this IEndpointRouteBuilder routes)
    {
        // -----------------------------------------------------------------------------
        // Budgets
        // -----------------------------------------------------------------------------
        routes.MapGet("/api/budgets", async (
            ClaimsPrincipal principal,
            MizanDbContext db,
            IBudgetEngine budgetEngine,
            int? month,
            int? year) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var now = DateTime.UtcNow.AddHours(3);
            var targetMonth = month ?? now.Month;
            var targetYear = year ?? now.Year;

            var budgets = await db.Budgets
                .Include(b => b.Category)
                .Where(b => b.UserId == userId.Value && b.Month == targetMonth && b.Year == targetYear)
                .ToListAsync();

            var transactions = await db.Transactions
                .Where(t => t.UserId == userId.Value &&
                            t.TransactionDate.AddHours(3).Month == targetMonth &&
                            t.TransactionDate.AddHours(3).Year == targetYear &&
                            t.TransactionType == TransactionType.Purchase)
                .ToListAsync();

            var results = budgets.Select(b =>
            {
                var spent = transactions
                    .Where(t => t.CategoryId == b.CategoryId)
                    .Sum(t => t.Amount);

                var report = budgetEngine.EvaluateBudget(b.Amount, spent, now);

                return new BudgetResponse(
                    b.Id,
                    b.CategoryId,
                    b.Category?.NameAr ?? "???",
                    b.Category?.NameEn ?? "General",
                    b.Category?.Icon ?? "wallet",
                    b.Amount,
                    spent,
                    report.BudgetRemaining,
                    report.PercentageUsed,
                    report.Status.ToString()
                );
            }).ToList();

            return Results.Ok(results);
        }).RequireAuthorization();

        routes.MapPost("/api/budgets", async (CreateBudgetRequest req, ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            if (req.CategoryId is Guid category && !await db.Categories.AnyAsync(c =>
                c.Id == category && (c.UserId == null || c.UserId == userId.Value)))
                return Results.BadRequest(new { error = "Invalid category." });

            var existing = await db.Budgets.FirstOrDefaultAsync(b =>
                b.UserId == userId.Value &&
                b.CategoryId == req.CategoryId &&
                b.Month == req.Month &&
                b.Year == req.Year);

            if (existing != null)
            {
                existing.Amount = req.Amount;
                existing.UpdatedAt = DateTime.UtcNow;
            }
            else
            {
                var budget = new Budget
                {
                    UserId = userId.Value,
                    CategoryId = req.CategoryId,
                    Amount = req.Amount,
                    Currency = req.Currency ?? "SAR",
                    Month = req.Month,
                    Year = req.Year
                };
                db.Budgets.Add(budget);
            }

            await db.SaveChangesAsync();
            return Results.Ok(new { success = true });
        }).RequireAuthorization();

        routes.MapPut("/api/budgets/{id:guid}", async (Guid id, UpdateBudgetRequest req, ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var existing = await db.Budgets.FirstOrDefaultAsync(b => b.Id == id && b.UserId == userId.Value);
            if (existing == null) return Results.NotFound();

            existing.Amount = req.Amount;
            existing.UpdatedAt = DateTime.UtcNow;

            await db.SaveChangesAsync();
            return Results.Ok(new { success = true });
        }).RequireAuthorization();
    }
}
