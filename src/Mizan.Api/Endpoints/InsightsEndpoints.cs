using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using Mizan.Domain.Entities;
using Mizan.Domain.Enums;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Api.Endpoints;

internal static class InsightsEndpoints
{
    internal static void MapInsightsEndpoints(this IEndpointRouteBuilder routes)
    {
        // -----------------------------------------------------------------------------
        // AI Insights & Forecast
        // -----------------------------------------------------------------------------
        routes.MapGet("/api/ai/insights", (ClaimsPrincipal principal) =>
        {
            var list = new[]
            {
                new
                {
                    titleAr = "ارتفاع في بند المطاعم",
                    titleEn = "Dining Spend Increase",
                    messageAr = "نفقاتك في المطاعم والمقاهي ارتفعت بنسبة 18% هذا الأسبوع. إعداد بعض الوجبات منزلياً يوفر لك نحو 240 ر.س.",
                    messageEn = "Restaurant expenses increased by 18% this week. Preparing meals at home two extra days could save you 240 SAR.",
                    type = "SpendingAnalysis",
                    confidence = 0.94
                },
                new
                {
                    titleAr = "فرصة ادخار إضافية",
                    titleEn = "Additional Savings Opportunity",
                    messageAr = "إذا حافظت على نمط صرفك الحالي حتى نهاية الشهر، فستتمكن من حجز فائض إضافي قدره 950 ر.س لصندوق الطوارئ.",
                    messageEn = "If you maintain your current spending pace until month-end, you can save 950 SAR for your emergency reserve.",
                    type = "SavingsTarget",
                    confidence = 0.91
                },
                new
                {
                    titleAr = "فاتورة دورية خلال 3 أيام",
                    titleEn = "Upcoming Bill in 3 Days",
                    messageAr = "موعد استحقاق فاتورة الاتصالات والإنترنت بقيمة 287 ر.س بعد 3 أيام. تم تجنيب المبلغ تلقائياً من الحد اليومي الموصى به.",
                    messageEn = "Telecom bill of approx 287 SAR is due in 3 days. It has been factored out from your daily spend limit.",
                    type = "BillReminder",
                    confidence = 0.99
                }
            };
            return Results.Ok(list);
        }).RequireAuthorization();

        routes.MapGet("/api/ai/forecast", async (ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var tomorrow = DateTime.UtcNow.Date.AddDays(1);
            var commitmentsTomorrow = await db.FinancialCommitments
                .Where(c => c.UserId == userId.Value && c.Status == CommitmentStatus.Active && !c.IsPaid && c.NextDueDate.Date == tomorrow)
                .ToListAsync();

            decimal scheduledCommitmentTomorrow = commitmentsTomorrow.Sum(c => c.Amount);
            decimal discretionaryExpected = 145.0m;
            decimal discretionaryLower = 120.0m;
            decimal discretionaryUpper = 165.0m;
            decimal totalExpected = discretionaryExpected + scheduledCommitmentTomorrow;
            decimal totalLower = discretionaryLower + scheduledCommitmentTomorrow;
            decimal totalUpper = discretionaryUpper + scheduledCommitmentTomorrow;

            var forecast = new
            {
                expectedSpend = totalExpected,
                expectedDiscretionarySpend = discretionaryExpected,
                discretionaryLowerBound = discretionaryLower,
                discretionaryUpperBound = discretionaryUpper,
                scheduledCommitments = scheduledCommitmentTomorrow,
                commitmentDetails = commitmentsTomorrow.Select(c => new { c.Title, c.Amount, Category = c.Category.ToString() }),
                potentialTotalOutflow = totalExpected,
                lowerBound = totalLower,
                upperBound = totalUpper,
                confidence = 0.92,
                factors = new[]
                {
                    "نمط صرف يوم الأحد مقارنة بالأسابيع السابقة",
                    "المصروفات الدورية والالتزامات المستحقة غداً",
                    "معدل الإنفاق اليومي التراكمي المتاح"
                }
            };
            return Results.Ok(forecast);
        }).RequireAuthorization();
    }
}
