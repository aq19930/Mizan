using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using Mizan.Application.Interfaces;
using Mizan.Contracts.Analytics;
using Mizan.Contracts.Transactions;
using Mizan.Domain.Entities;
using Mizan.Domain.Enums;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Api.Endpoints;

internal static class DashboardEndpoints
{
    internal static void MapDashboardEndpoints(this IEndpointRouteBuilder routes)
    {
        // -----------------------------------------------------------------------------
        // Dashboard & Analytics
        // -----------------------------------------------------------------------------
        routes.MapGet("/api/analytics/dashboard", async (
            ClaimsPrincipal principal,
            MizanDbContext db,
            IBudgetEngine budgetEngine) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var now = DateTime.UtcNow.AddHours(3);
            var todayStart = now.Date;

            var wallets = await db.Wallets.Where(w => w.UserId == userId.Value).ToListAsync();
            var currentBalance = wallets.Sum(w => w.CurrentBalance);

            var transactions = await db.Transactions
                .Include(t => t.Category)
                .Where(t => t.UserId == userId.Value)
                .ToListAsync();

            var commitments = await db.FinancialCommitments
                .Include(c => c.Occurrences)
                .Where(c => c.UserId == userId.Value && c.Status == CommitmentStatus.Active)
                .ToListAsync();

            var spentToday = transactions
                .Where(t => t.TransactionDate >= todayStart.AddHours(-3) && t.TransactionDate < todayStart.AddHours(21) && t.TransactionType == TransactionType.Purchase)
                .Sum(t => t.Amount);

            var currentMonthExpenses = transactions
                .Where(t => t.TransactionDate.AddHours(3).Month == now.Month &&
                            t.TransactionDate.AddHours(3).Year == now.Year &&
                            t.TransactionType == TransactionType.Purchase)
                .ToList();

            var totalBudgets = await db.Budgets
                .Where(b => b.UserId == userId.Value && b.Month == now.Month && b.Year == now.Year)
                .SumAsync(b => b.Amount);

            var totalSpentMonth = currentMonthExpenses.Sum(t => t.Amount);

            // Commitments calculation
            var upcomingCommitments = commitments
                .Where(c => !c.IsPaid && c.NextDueDate >= todayStart)
                .OrderBy(c => c.NextDueDate)
                .ToList();

            var committedAmount = upcomingCommitments.Sum(c => c.Amount);
            var emergencyReserve = 0m;
            var savingsReserve = 0m;

            // Available for spending: CurrentBalance - Committed - Reserves
            var availableToSpend = Math.Max(0, currentBalance - committedAmount - emergencyReserve - savingsReserve);

            var effectiveBudget = totalBudgets > 0 ? totalBudgets : currentBalance;
            var budgetReport = budgetEngine.EvaluateBudgetWithCommitments(
                effectiveBudget,
                totalSpentMonth,
                currentBalance,
                committedAmount,
                emergencyReserve,
                savingsReserve,
                now);

            var recent = transactions
                .OrderByDescending(t => t.TransactionDate)
                .Take(5)
                .Select(t => new TransactionResponse(
                    t.Id,
                    t.WalletId,
                    (int)t.TransactionType,
                    t.Amount,
                    t.Currency,
                    t.Merchant,
                    t.NormalizedMerchant,
                    t.CategoryId,
                    t.Category?.NameAr,
                    t.Category?.NameEn,
                    t.Category?.Icon,
                    t.Category?.ColorHex,
                    t.TransactionDate,
                    (int)t.Source,
                    t.Confidence,
                    t.IsVerified,
                    t.Notes,
                    t.ReferenceNumber,
                    t.CreatedAt, Fee: t.Fee, TotalDebit: t.TotalDebit, TotalCredit: t.TotalCredit,
                    Direction: t.Direction.ToString().ToUpperInvariant()
                )).ToList();

            var spendingByCategory = currentMonthExpenses
                .GroupBy(t => t.Category)
                .Select(g => new CategorySpendingItem(
                    g.Key?.Id,
                    g.Key?.NameAr ?? "أخرى",
                    g.Key?.NameEn ?? "Other",
                    g.Key?.Icon ?? "more_horiz",
                    g.Key?.ColorHex ?? "#6B7280",
                    g.Sum(t => t.Amount),
                    totalSpentMonth > 0 ? (double)(g.Sum(t => t.Amount) / totalSpentMonth * 100) : 0
                ))
                .OrderByDescending(c => c.SpentAmount)
                .ToList();

            var dailyLimit = budgetReport.RecommendedDailyLimit;
            var expectedTomorrow = dailyLimit * 0.95m;

            string insightAr;
            string insightEn;

            if (committedAmount > 0)
            {
                insightAr = $"لديك {currentBalance:N0} ر.س حالياً، لكن {committedAmount:N0} ر.س محجوزة لالتزامات قادمة. المتاح الفعلي للصرف هو {availableToSpend:N0} ر.س، والحد اليومي المقترح {dailyLimit:N0} ر.س.";
                insightEn = $"You currently have {currentBalance:N0} SAR, but {committedAmount:N0} SAR is reserved for upcoming commitments. Available to spend is {availableToSpend:N0} SAR, with a recommended daily limit of {dailyLimit:N0} SAR.";
            }
            else
            {
                insightAr = spentToday > dailyLimit
                    ? "مصروف اليوم تجاوز الحد اليومي المقترح. حاول موازنة النفقات في الأيام القادمة."
                    : "ممتاز! مصروف اليوم يقع ضمن حدود ميزانيتك الآمنة، متبقي لليوم " + Math.Max(0, dailyLimit - spentToday).ToString("N0") + " ر.س.";

                insightEn = spentToday > dailyLimit
                    ? "Today's spend is higher than the recommended limit. Try to balance expenses tomorrow."
                    : "Great job! Today's spend is well within your safe daily budget.";
            }

            return Results.Ok(new DashboardSummaryResponse(
                currentBalance,
                spentToday,
                dailyLimit,
                expectedTomorrow,
                budgetReport.Status.ToString(),
                recent,
                spendingByCategory,
                insightAr,
                insightEn,
                committedAmount,
                availableToSpend,
                committedAmount,
                upcomingCommitments.Take(3).Select(CommitmentEndpoints.MapCommitmentToResponse).ToList()
            ));
        }).RequireAuthorization();
    }
}
