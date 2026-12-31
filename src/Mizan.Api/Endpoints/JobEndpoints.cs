using Microsoft.EntityFrameworkCore;
using Mizan.Application.Interfaces;
using Mizan.Domain.Entities;
using Mizan.Domain.Enums;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Api.Endpoints;

internal static class JobEndpoints
{
    internal static void MapJobEndpoints(this IEndpointRouteBuilder routes)
    {
        // -----------------------------------------------------------------------------
        // Secured Internal Scheduled Jobs (Cloud Scheduler)
        // -----------------------------------------------------------------------------
        routes.MapPost("/internal/jobs/daily-summary", async (
            HttpContext context,
            IConfiguration config,
            MizanDbContext db,
            IFirebaseNotificationService notificationService) =>
        {
            var internalToken = context.Request.Headers["X-Internal-Token"].FirstOrDefault();
            var expectedToken = config["Jobs:InternalSecret"] ?? config["Internal:JobsToken"];
            if (string.IsNullOrWhiteSpace(expectedToken)) return Results.StatusCode(503);
            if (string.IsNullOrEmpty(internalToken) || !System.Security.Cryptography.CryptographicOperations.FixedTimeEquals(
                    System.Text.Encoding.UTF8.GetBytes(internalToken), System.Text.Encoding.UTF8.GetBytes(expectedToken)))
            {
                return Results.Unauthorized();
            }

            var today = DateTime.UtcNow.AddHours(3).Date.AddHours(-3);
            var usersWithTokens = await db.Users
                .Include(u => u.DeviceTokens.Where(dt => dt.IsActive))
                .Where(u => !db.Preferences.Any(p => p.UserId == u.Id && !p.NotificationDailySummary))
                .Where(u => u.DeviceTokens.Any(dt => dt.IsActive))
                .ToListAsync();

            int sentCount = 0;
            foreach (var user in usersWithTokens)
            {
                var dailySpent = await db.Transactions
                    .Where(t => t.UserId == user.Id && t.TransactionDate >= today && t.TransactionDate < today.AddDays(1) && t.Direction == TransactionDirection.Out)
                    .SumAsync(t => (decimal?)t.Amount) ?? 0m;

                var tokens = user.DeviceTokens.Where(dt => dt.IsActive).Select(dt => dt.Token).ToList();
                var isArabic = user.PreferredLanguage == "ar";
                var title = isArabic ? "ميزان — ملخصك المالي اليومي" : "MIZAN — Today's Financial Summary";
                var body = isArabic
                    ? $"مجموع مصروفاتك اليوم: {dailySpent:N2} ر.س. تابع خطتك المالية عبر ميزان."
                    : $"Your total spend today: {dailySpent:N2} SAR. Keep your financial momentum with Mizan.";

                var sent = await notificationService.SendMulticastNotificationAsync(tokens, title, body, new Dictionary<string, string>
                {
                    { "type", "daily_summary" },
                    { "date", today.ToString("yyyy-MM-dd") }
                });
                sentCount += sent;
            }

            return Results.Ok(new { success = true, notificationsSent = sentCount, usersProcessed = usersWithTokens.Count });
        }).AllowAnonymous();

        routes.MapPost("/internal/jobs/commitment-reminders", async (
            HttpContext context,
            IConfiguration config,
            MizanDbContext db,
            IFirebaseNotificationService notificationService) =>
        {
            var internalToken = context.Request.Headers["X-Internal-Token"].FirstOrDefault();
            var expectedToken = config["Jobs:InternalSecret"] ?? config["Internal:JobsToken"];
            if (string.IsNullOrWhiteSpace(expectedToken)) return Results.StatusCode(503);
            if (string.IsNullOrEmpty(internalToken) || !System.Security.Cryptography.CryptographicOperations.FixedTimeEquals(
                    System.Text.Encoding.UTF8.GetBytes(internalToken), System.Text.Encoding.UTF8.GetBytes(expectedToken)))
            {
                return Results.Unauthorized();
            }

            var upcomingWindow = DateTime.UtcNow.Date.AddDays(3);
            var now = DateTime.UtcNow.AddHours(3).Date;

            var upcomingCommitments = await db.FinancialCommitments
                .Include(c => c.User)
                    .ThenInclude(u => u!.DeviceTokens.Where(dt => dt.IsActive))
                .Where(c => !db.Preferences.Any(p => p.UserId == c.UserId && !p.NotificationBillReminders))
                .Where(c => c.Status == CommitmentStatus.Active && c.NextDueDate >= now && c.NextDueDate <= upcomingWindow)
                .ToListAsync();

            int sentCount = 0;
            foreach (var commitment in upcomingCommitments)
            {
                if (commitment.User?.DeviceTokens == null || !commitment.User.DeviceTokens.Any(dt => dt.IsActive))
                    continue;

                var tokens = commitment.User.DeviceTokens.Where(dt => dt.IsActive).Select(dt => dt.Token).ToList();
                var isArabic = commitment.User.PreferredLanguage == "ar";
                var daysRemaining = (commitment.NextDueDate - now).Days;
                var dayText = daysRemaining == 0
                    ? (isArabic ? "اليوم" : "today")
                    : (isArabic ? $"خلال {daysRemaining} أيام" : $"in {daysRemaining} days");

                var title = isArabic ? "تذكير بالتزام مالي قادم ⏰" : "Upcoming Commitment Reminder ⏰";
                var body = isArabic
                    ? $"التزامك \"{commitment.Title}\" بقيمة {commitment.Amount:N2} ر.س يستحق {dayText}."
                    : $"Your commitment \"{commitment.Title}\" ({commitment.Amount:N2} SAR) is due {dayText}.";

                var sent = await notificationService.SendMulticastNotificationAsync(tokens, title, body, new Dictionary<string, string>
                {
                    { "type", "commitment_reminder" },
                    { "commitmentId", commitment.Id.ToString() }
                });
                sentCount += sent;
            }

            return Results.Ok(new { success = true, remindersSent = sentCount, commitmentsFound = upcomingCommitments.Count });
        }).AllowAnonymous();
    }
}
