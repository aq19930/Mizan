using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using Mizan.Application.Interfaces;
using Mizan.Contracts.AI;
using Mizan.Domain.Enums;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Api.Endpoints;

internal static class AnalyticsEndpoints
{
    internal static void MapAnalyticsEndpoints(this IEndpointRouteBuilder routes)
    {
        // -----------------------------------------------------------------------------
        // Financial Analysis & Scenarios (Section 122)
        // -----------------------------------------------------------------------------
        routes.MapGet("/api/analysis/financial-health", async (
            IFinancialContextService contextSvc,
            IFinancialHealthEngine healthEngine,
            MizanDbContext db,
            ClaimsPrincipal principal) =>
        {
            var userIdClaim = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!Guid.TryParse(userIdClaim, out var userId)) return Results.Unauthorized();

            var now = DateTime.UtcNow;
            var ctx = await contextSvc.BuildContextAsync(userId, now);
            int overdueCount = await db.FinancialCommitments.CountAsync(c => c.UserId == userId && (c.Status == CommitmentStatus.Active || c.Status == CommitmentStatus.Upcoming) && c.NextDueDate < now);

            var health = healthEngine.EvaluateHealth(ctx, overdueCount);
            return Results.Ok(health);
        }).RequireAuthorization();

        routes.MapGet("/api/analysis/forecast", async (
            IFinancialContextService contextSvc,
            IFinancialForecastEngine forecastEngine,
            MizanDbContext db,
            ClaimsPrincipal principal) =>
        {
            var userIdClaim = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!Guid.TryParse(userIdClaim, out var userId)) return Results.Unauthorized();

            var now = DateTime.UtcNow;
            var ctx = await contextSvc.BuildContextAsync(userId, now);
            int txCount = await db.Transactions.CountAsync(t => t.UserId == userId);

            var forecast = forecastEngine.ForecastMonthEnd(ctx, txCount, now);
            return Results.Ok(forecast);
        }).RequireAuthorization();

        routes.MapGet("/api/analysis/commitments", async (
            int? months,
            ICommitmentScheduleService scheduleSvc,
            ClaimsPrincipal principal) =>
        {
            var userIdClaim = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!Guid.TryParse(userIdClaim, out var userId)) return Results.Unauthorized();

            var schedule = await scheduleSvc.GetScheduleAsync(userId, months ?? 12, DateTime.UtcNow);
            return Results.Ok(schedule);
        }).RequireAuthorization();

        routes.MapGet("/api/analysis/summary", async (
            IFinancialContextService contextSvc,
            IFinancialHealthEngine healthEngine,
            IFinancialForecastEngine forecastEngine,
            ICommitmentScheduleService scheduleSvc,
            IAIProvider aiProvider,
            MizanDbContext db,
            ClaimsPrincipal principal) =>
        {
            var userIdClaim = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!Guid.TryParse(userIdClaim, out var userId)) return Results.Unauthorized();

            var now = DateTime.UtcNow;
            var ctx = await contextSvc.BuildContextAsync(userId, now);
            int overdueCount = await db.FinancialCommitments.CountAsync(c => c.UserId == userId && (c.Status == CommitmentStatus.Active || c.Status == CommitmentStatus.Upcoming) && c.NextDueDate < now);
            int txCount = await db.Transactions.CountAsync(t => t.UserId == userId);

            var health = healthEngine.EvaluateHealth(ctx, overdueCount);
            var forecast = forecastEngine.ForecastMonthEnd(ctx, txCount, now);
            var commitments = await scheduleSvc.GetScheduleAsync(userId, 6, now);

            decimal safeDaily = ctx.DaysRemaining > 0 ? Math.Round(ctx.AvailableToSpend / ctx.DaysRemaining, 1) : ctx.AvailableToSpend;

            string textAr = $"وضعك المالي مستقر حاليًا بدرجة صحة مالية {health.Score}/100. " +
                $"تمثل الالتزامات {(ctx.CommitmentRatio * 100):F1}% من دخلك الشهري. " +
                $"إذا حافظت على صرف يومي أقل من {safeDaily:N0} ريال، فمن المتوقع إنهاء الشهر برصيد يقارب {forecast.MonthEndBalance.Expected:N0} ريال دون تجاوز الميزانية.";

            string textEn = $"Your financial position is stable with a health score of {health.Score}/100. " +
                $"Commitments account for {(ctx.CommitmentRatio * 100):F1}% of monthly income. " +
                $"If you maintain a daily spending pace under {safeDaily:N0} SAR, you are projected to close the month near {forecast.MonthEndBalance.Expected:N0} SAR.";

            return Results.Ok(new AnalysisSummaryResponse(
                health,
                forecast,
                commitments,
                textAr,
                textEn,
                safeDaily,
                now
            ));
        }).RequireAuthorization();

        routes.MapPost("/api/analysis/optimize-budget", async (
            BudgetOptimizationRequest req,
            IFinancialContextService contextSvc,
            IFinancialSchedulingEngine scheduleEngine,
            ClaimsPrincipal principal) =>
        {
            var userIdClaim = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!Guid.TryParse(userIdClaim, out var userId)) return Results.Unauthorized();

            var ctx = await contextSvc.BuildContextAsync(userId, DateTime.UtcNow);
            var result = scheduleEngine.OptimizeBudget(req, ctx);
            return Results.Ok(result);
        }).RequireAuthorization();

        routes.MapPost("/api/scenarios/loan", async (
            LoanScenarioRequest req,
            IFinancialContextService contextSvc,
            ILoanCalculationEngine loanEngine,
            ClaimsPrincipal principal) =>
        {
            var userIdClaim = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!Guid.TryParse(userIdClaim, out var userId)) return Results.Unauthorized();

            var ctx = await contextSvc.BuildContextAsync(userId, DateTime.UtcNow);
            var result = loanEngine.CalculateLoanScenario(req, ctx);
            return Results.Ok(result);
        }).RequireAuthorization();

        routes.MapPost("/api/scenarios/loan/compare", async (
            LoanCompareRequest req,
            IFinancialContextService contextSvc,
            ILoanCalculationEngine loanEngine,
            ClaimsPrincipal principal) =>
        {
            var userIdClaim = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!Guid.TryParse(userIdClaim, out var userId)) return Results.Unauthorized();

            var ctx = await contextSvc.BuildContextAsync(userId, DateTime.UtcNow);
            var result = loanEngine.CompareLoans(req, ctx);
            return Results.Ok(result);
        }).RequireAuthorization();

        routes.MapPost("/api/scenarios/what-if", async (
            WhatIfScenarioRequest req,
            IFinancialContextService contextSvc,
            ILoanCalculationEngine loanEngine,
            ClaimsPrincipal principal) =>
        {
            var userIdClaim = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!Guid.TryParse(userIdClaim, out var userId)) return Results.Unauthorized();

            var ctx = await contextSvc.BuildContextAsync(userId, DateTime.UtcNow);

            // Deterministic calculation for What-If scenario
            string titleAr;
            string titleEn;
            decimal immediateImpact;
            decimal newCommitments = ctx.MonthlyCommitments;
            decimal newDisposable = ctx.AvailableToSpend;
            string ratingAr;
            string ratingEn;
            string explAr;
            string explEn;

            switch (req.ScenarioType.ToLowerInvariant())
            {
                case "salaryraise":
                    titleAr = $"زيادة في الراتب (+{req.Amount:N0} ريال)";
                    titleEn = $"Salary Increase (+{req.Amount:N0} SAR)";
                    immediateImpact = req.Amount;
                    decimal newIncome = ctx.MonthlyIncome + req.Amount;
                    newDisposable = ctx.AvailableToSpend + req.Amount;
                    double newDtiRaise = newIncome > 0 ? (double)(newCommitments / newIncome) : 0.0;
                    ratingAr = "إيجابي جداً";
                    ratingEn = "Highly Favorable";
                    explAr = $"زيادة الراتب بمقدار {req.Amount:N0} ريال ستخفض نسبة التزاماتك إلى {(newDtiRaise * 100):F1}%، وترفع السيولة المتاحة شهرياً إلى {newDisposable:N0} ريال.";
                    explEn = $"A salary increase of {req.Amount:N0} SAR drops your commitment ratio to {(newDtiRaise * 100):F1}% and raises disposable liquidity to {newDisposable:N0} SAR.";
                    return Results.Ok(new WhatIfScenarioResult(req.ScenarioType, titleAr, titleEn, immediateImpact, newCommitments, newDisposable, newDtiRaise, ratingAr, ratingEn, explAr, explEn));

                case "majorpurchase":
                    titleAr = $"شراء سلعة كبرى ({req.Amount:N0} ريال)";
                    titleEn = $"Major Purchase ({req.Amount:N0} SAR)";
                    immediateImpact = -req.Amount;
                    newDisposable = ctx.AvailableToSpend - req.Amount;
                    bool canAfford = newDisposable >= 0;
                    ratingAr = canAfford ? (newDisposable > 1500 ? "ممكن بأمان" : "ممكن مع ضغط سيولة") : "غير موصى به حالياً";
                    ratingEn = canAfford ? (newDisposable > 1500 ? "Safe" : "Tight Liquidity") : "Not Recommended";
                    explAr = canAfford
                        ? $"يمكن تغطية الشراء، لكن السيولة المتاحة ستنخفض إلى {newDisposable:N0} ريال. ستحتاج لترشيد الصرف اليومي حتى موعد الراتب."
                        : $"الشراء سيتسبب في عجز نقدي بقيمة {Math.Abs(newDisposable):N0} ريال بعد حجز الالتزامات القادمة.";
                    explEn = canAfford
                        ? $"The purchase is feasible, but available liquidity will contract to {newDisposable:N0} SAR."
                        : $"The purchase causes a cash shortfall of {Math.Abs(newDisposable):N0} SAR after reserving commitments.";
                    return Results.Ok(new WhatIfScenarioResult(req.ScenarioType, titleAr, titleEn, immediateImpact, newCommitments, Math.Max(0m, newDisposable), ctx.CommitmentRatio, ratingAr, ratingEn, explAr, explEn));

                case "expensereduction":
                    titleAr = $"خفض المصروفات بمقدار ({req.Amount:N0} ريال)";
                    titleEn = $"Expense Cut ({req.Amount:N0} SAR)";
                    immediateImpact = req.Amount;
                    newDisposable = ctx.AvailableToSpend + req.Amount;
                    ratingAr = "مكسب ادخاري ممتاز";
                    ratingEn = "Excellent Savings Gain";
                    explAr = $"خفض المصاريف غير الأساسية بمقدار {req.Amount:N0} ريال شهرياً يتيح لك إضافة {req.Amount * 12:N0} ريال لمدخراتك سنوياً.";
                    explEn = $"Trimming {req.Amount:N0} SAR monthly in non-essentials adds {req.Amount * 12:N0} SAR to annual savings.";
                    return Results.Ok(new WhatIfScenarioResult(req.ScenarioType, titleAr, titleEn, immediateImpact, newCommitments, newDisposable, ctx.CommitmentRatio, ratingAr, ratingEn, explAr, explEn));

                case "extracommitment":
                default:
                    titleAr = $"إضافة التزام شهري جديد ({req.Amount:N0} ريال)";
                    titleEn = $"New Monthly Commitment ({req.Amount:N0} SAR)";
                    immediateImpact = 0m;
                    newCommitments += req.Amount;
                    double newDtiExtra = ctx.MonthlyIncome > 0 ? (double)(newCommitments / ctx.MonthlyIncome) : 0.0;
                    newDisposable = Math.Max(0m, ctx.AvailableToSpend - req.Amount);
                    ratingAr = newDtiExtra <= 0.33 ? "مقبول" : (newDtiExtra <= 0.45 ? "ضغط مالي مرتفع" : "حرج");
                    ratingEn = newDtiExtra <= 0.33 ? "Acceptable" : (newDtiExtra <= 0.45 ? "High Pressure" : "Critical");
                    explAr = $"إضافة التزام شهري بقيمة {req.Amount:N0} ريال سيرفع نسبة الالتزامات إلى {(newDtiExtra * 100):F1}%. المتبقي للصرف اليومي سينخفض إلى {newDisposable:N0} ريال.";
                    explEn = $"Adding {req.Amount:N0} SAR monthly raises commitment ratio to {(newDtiExtra * 100):F1}%, lowering available cash to {newDisposable:N0} SAR.";
                    return Results.Ok(new WhatIfScenarioResult(req.ScenarioType, titleAr, titleEn, immediateImpact, newCommitments, newDisposable, newDtiExtra, ratingAr, ratingEn, explAr, explEn));
            }
        }).RequireAuthorization();

        routes.MapGet("/api/analysis/cash-flow", async (
            string? range,
            MizanDbContext db,
            IFinancialContextService contextSvc,
            ClaimsPrincipal principal) =>
        {
            var userIdClaim = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!Guid.TryParse(userIdClaim, out var userId)) return Results.Unauthorized();

            var now = DateTime.UtcNow;
            var ctx = await contextSvc.BuildContextAsync(userId, now);

            string rangeKey = range?.ToLowerInvariant() ?? "month_end";
            int days = rangeKey switch
            {
                "7d" => 7,
                "30d" => 30,
                "90d" => 90,
                _ => ctx.DaysRemaining
            };

            var points = new List<CashFlowPointDto>();
            decimal runningBalance = ctx.CurrentBalance;
            decimal dailySpend = ctx.AverageDailySpending;
            var scheduled = await db.FinancialCommitments.AsNoTracking()
                .Where(c => c.UserId == userId && !c.IsPaid &&
                    (c.Status == CommitmentStatus.Active || c.Status == CommitmentStatus.Upcoming))
                .ToListAsync();
            var first = now.AddHours(3).Date.AddDays(1);
            var amounts = scheduled.SelectMany(c => Mizan.Domain.Entities.BillCalendar.Dates(c, first, first.AddDays(days))
                    .Select(date => (date, c.Amount)))
                .ToLookup(item => item.date, item => item.Amount);

            for (int i = 1; i <= days; i++)
            {
                var targetDate = now.AddHours(3).Date.AddDays(i);
                decimal income = 0m;
                decimal commitments = amounts[targetDate].Sum();
                decimal spend = dailySpend;

                runningBalance = runningBalance + income - commitments - spend;

                points.Add(new CashFlowPointDto(
                    targetDate,
                    targetDate.ToString("dd MMM"),
                    income,
                    spend,
                    commitments,
                    Math.Round(runningBalance, 2)
                ));
            }

            return Results.Ok(new CashFlowResponse(
                rangeKey,
                ctx.AvailableToSpend,
                points.Sum(point => point.UpcomingCommitments),
                Math.Round(dailySpend * days, 2),
                Math.Round(runningBalance, 2),
                points
            ));
        }).RequireAuthorization();
    }
}
