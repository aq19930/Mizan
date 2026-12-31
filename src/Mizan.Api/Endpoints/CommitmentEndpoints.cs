using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using Mizan.Contracts.Commitments;
using Mizan.Domain.Entities;
using Mizan.Domain.Enums;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Api.Endpoints;

internal static class CommitmentEndpoints
{
    // -----------------------------------------------------------------------------
    // Financial Commitments
    // -----------------------------------------------------------------------------
    static (string NameAr, string NameEn) GetCommitmentCategoryNames(CommitmentCategory category) => category switch
    {
        CommitmentCategory.Housing => ("سكن", "Housing"),
        CommitmentCategory.Car => ("سيارة", "Car"),
        CommitmentCategory.Loan => ("قرض", "Loan"),
        CommitmentCategory.CreditCard => ("بطاقة ائتمانية", "Credit Card"),
        CommitmentCategory.Utilities => ("فواتير خدمات", "Utilities"),
        CommitmentCategory.Telecommunications => ("اتصالات", "Telecommunications"),
        CommitmentCategory.Insurance => ("تأمين", "Insurance"),
        CommitmentCategory.Subscriptions => ("اشتراكات", "Subscriptions"),
        CommitmentCategory.Education => ("تعليم", "Education"),
        CommitmentCategory.Family => ("التزامات عائلية", "Family Support"),
        CommitmentCategory.BNPL => ("تقسيط / اشتر الآن وادفع لاحقًا", "BNPL"),
        CommitmentCategory.GovernmentFees => ("رسوم حكومية", "Government Fees"),
        CommitmentCategory.Healthcare => ("صحة", "Healthcare"),
        _ => ("أخرى", "Other")
    };

    static CommitmentCategory ParseCommitmentCategory(string? cat) => cat?.ToLowerInvariant() switch
    {
        "housing" => CommitmentCategory.Housing,
        "car" => CommitmentCategory.Car,
        "loan" => CommitmentCategory.Loan,
        "creditcard" => CommitmentCategory.CreditCard,
        "utilities" => CommitmentCategory.Utilities,
        "telecommunications" or "telecom" => CommitmentCategory.Telecommunications,
        "insurance" => CommitmentCategory.Insurance,
        "subscriptions" => CommitmentCategory.Subscriptions,
        "education" => CommitmentCategory.Education,
        "family" => CommitmentCategory.Family,
        "bnpl" => CommitmentCategory.BNPL,
        "governmentfees" or "government" => CommitmentCategory.GovernmentFees,
        "healthcare" or "health" => CommitmentCategory.Healthcare,
        _ => CommitmentCategory.Other
    };

    static CommitmentFrequency ParseCommitmentFrequency(string? freq) => freq?.ToLowerInvariant() switch
    {
        "onetime" => CommitmentFrequency.OneTime,
        "weekly" => CommitmentFrequency.Weekly,
        "monthly" => CommitmentFrequency.Monthly,
        "quarterly" => CommitmentFrequency.Quarterly,
        "semiannual" => CommitmentFrequency.SemiAnnual,
        "annual" => CommitmentFrequency.Annual,
        _ => CommitmentFrequency.Monthly
    };

    static CommitmentPriority ParseCommitmentPriority(string? pri) => pri?.ToLowerInvariant() switch
    {
        "low" => CommitmentPriority.Low,
        "high" => CommitmentPriority.High,
        "critical" => CommitmentPriority.Critical,
        _ => CommitmentPriority.Medium
    };

    // Calendar labels use UTC midnight. Older clients sent Riyadh midnight as 21:00Z.
    private static DateTime CalendarDate(DateTime value) =>
        value.Kind == DateTimeKind.Utc && value.TimeOfDay == TimeSpan.FromHours(21)
            ? value.AddHours(3)
            : DateTime.SpecifyKind(value, DateTimeKind.Utc);

    static DateTime CalculateNextDueDate(DateTime currentDue, CommitmentFrequency frequency, int originalDay)
    {
        if (frequency == CommitmentFrequency.Weekly) return currentDue.AddDays(7);
        int months = frequency switch
        {
            CommitmentFrequency.Monthly => 1,
            CommitmentFrequency.Quarterly => 3,
            CommitmentFrequency.SemiAnnual => 6,
            CommitmentFrequency.Annual => 12,
            _ => 0
        };
        if (months == 0) return currentDue;
        var next = currentDue.AddMonths(months);
        var day = Math.Min(originalDay, DateTime.DaysInMonth(next.Year, next.Month));
        return next.AddDays(day - next.Day);
    }

    internal static CommitmentResponse MapCommitmentToResponse(FinancialCommitment c)
    {
        var (nameAr, nameEn) = GetCommitmentCategoryNames(c.Category);
        return new CommitmentResponse(
            c.Id,
            c.UserId,
            c.Title,
            c.Description,
            c.Category.ToString(),
            nameAr,
            nameEn,
            c.Amount,
            c.Currency,
            c.Frequency.ToString(),
            c.StartDate,
            c.DueDate,
            c.NextDueDate,
            c.EndDate,
            c.IsRecurring,
            c.AutoRenew,
            c.Priority.ToString(),
            c.PaymentMethod,
            c.Merchant,
            c.Reference,
            c.Status.ToString(),
            c.ReminderDaysBefore,
            c.IsPaid,
            c.CreatedAt,
            c.Occurrences?.Select(o => new CommitmentOccurrenceResponse(
                o.Id,
                o.CommitmentId,
                o.ExpectedDate,
                o.ExpectedAmount,
                o.ActualTransactionId,
                o.Status.ToString(),
                o.PaidAt,
                o.ActualAmount
            )).ToList()
        );
    }

    internal static void MapCommitmentEndpoints(this IEndpointRouteBuilder routes)
    {
        routes.MapGet("/api/commitments", async (ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var list = await db.FinancialCommitments
                .Include(c => c.Occurrences)
                .Where(c => c.UserId == userId.Value)
                .OrderBy(c => c.NextDueDate)
                .ToListAsync();

            return Results.Ok(list.Select(MapCommitmentToResponse));
        }).RequireAuthorization();

        routes.MapPost("/api/commitments", async (CreateCommitmentRequest req, ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            if (req.Reference?.StartsWith("sms:") == true &&
                await db.FinancialCommitments.AnyAsync(c => c.UserId == userId.Value && c.Reference == req.Reference))
                return Results.Ok();
            var category = ParseCommitmentCategory(req.Category);
            var frequency = ParseCommitmentFrequency(req.Frequency);
            var priority = ParseCommitmentPriority(req.Priority);

            var commitment = new FinancialCommitment
            {
                UserId = userId.Value,
                Title = req.Title,
                Description = req.Description,
                Category = category,
                Amount = req.Amount,
                Currency = req.Currency ?? "SAR",
                Frequency = frequency,
                StartDate = CalendarDate(req.StartDate),
                DueDate = CalendarDate(req.DueDate),
                NextDueDate = CalendarDate(req.DueDate),
                EndDate = req.EndDate.HasValue ? CalendarDate(req.EndDate.Value) : null,
                IsRecurring = req.IsRecurring,
                AutoRenew = req.AutoRenew,
                Priority = priority,
                PaymentMethod = req.PaymentMethod,
                Merchant = req.Merchant,
                Reference = req.Reference,
                ReminderDaysBefore = req.ReminderDaysBefore,
                Status = CommitmentStatus.Active,
                IsPaid = false,
                CreatedAt = DateTime.UtcNow,
                UpdatedAt = DateTime.UtcNow
            };

            // Generate initial occurrence
            var occurrence = new CommitmentOccurrence
            {
                CommitmentId = commitment.Id,
                ExpectedDate = CalendarDate(req.DueDate),
                ExpectedAmount = req.Amount,
                Status = OccurrenceStatus.Pending
            };
            commitment.Occurrences.Add(occurrence);

            db.FinancialCommitments.Add(commitment);
            await db.SaveChangesAsync();

            return Results.Ok(MapCommitmentToResponse(commitment));
        }).RequireAuthorization();

        routes.MapGet("/api/commitments/{id:guid}", async (Guid id, ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var commitment = await db.FinancialCommitments
                .Include(c => c.Occurrences)
                .FirstOrDefaultAsync(c => c.Id == id && c.UserId == userId.Value);

            if (commitment == null) return Results.NotFound();
            return Results.Ok(MapCommitmentToResponse(commitment));
        }).RequireAuthorization();

        routes.MapPut("/api/commitments/{id:guid}", async (Guid id, UpdateCommitmentRequest req, ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var commitment = await db.FinancialCommitments
                .Include(c => c.Occurrences)
                .FirstOrDefaultAsync(c => c.Id == id && c.UserId == userId.Value);

            if (commitment == null) return Results.NotFound();

            if (req.Title != null) commitment.Title = req.Title;
            if (req.Description != null) commitment.Description = req.Description;
            if (req.Category != null) commitment.Category = ParseCommitmentCategory(req.Category);
            if (req.Amount.HasValue) commitment.Amount = req.Amount.Value;
            if (req.Currency != null) commitment.Currency = req.Currency;
            if (req.Frequency != null) commitment.Frequency = ParseCommitmentFrequency(req.Frequency);
            if (req.DueDate.HasValue)
            {
                commitment.DueDate = CalendarDate(req.DueDate.Value);
                commitment.NextDueDate = CalendarDate(req.DueDate.Value);
            }
            if (req.EndDate.HasValue) commitment.EndDate = CalendarDate(req.EndDate.Value);
            if (req.Priority != null) commitment.Priority = ParseCommitmentPriority(req.Priority);
            if (req.PaymentMethod != null) commitment.PaymentMethod = req.PaymentMethod;
            if (req.Merchant != null) commitment.Merchant = req.Merchant;
            if (req.Reference != null) commitment.Reference = req.Reference;
            if (req.ReminderDaysBefore.HasValue) commitment.ReminderDaysBefore = req.ReminderDaysBefore.Value;
            if (req.Status != null && Enum.TryParse<CommitmentStatus>(req.Status, true, out var status))
            {
                commitment.Status = status;
            }
            commitment.UpdatedAt = DateTime.UtcNow;

            await db.SaveChangesAsync();
            return Results.Ok(MapCommitmentToResponse(commitment));
        }).RequireAuthorization();

        routes.MapDelete("/api/commitments/{id:guid}", async (Guid id, ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var commitment = await db.FinancialCommitments
                .FirstOrDefaultAsync(c => c.Id == id && c.UserId == userId.Value);

            if (commitment == null) return Results.NotFound();

            db.FinancialCommitments.Remove(commitment);
            await db.SaveChangesAsync();
            return Results.Ok(new { success = true });
        }).RequireAuthorization();

        routes.MapPost("/api/commitments/{id:guid}/mark-paid", async (
            Guid id,
            MarkPaidRequest req,
            ClaimsPrincipal principal,
            MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var commitment = await db.FinancialCommitments
                .Include(c => c.Occurrences)
                .FirstOrDefaultAsync(c => c.Id == id && c.UserId == userId.Value);

            if (commitment == null) return Results.NotFound();

            var now = DateTime.UtcNow;

            if (commitment.IsPaid) return Results.Conflict();
            if (req.TransactionId is Guid transactionId &&
                !await db.Transactions.AnyAsync(t => t.Id == transactionId && t.UserId == userId.Value))
                return Results.NotFound();

            if (req.TransactionId.HasValue &&
                await db.CommitmentOccurrences.AnyAsync(o => o.ActualTransactionId == req.TransactionId))
                return Results.Conflict();

            // Find occurrence to mark as paid
            CommitmentOccurrence? occurrence = null;
            if (req.OccurrenceId.HasValue)
            {
                occurrence = commitment.Occurrences.FirstOrDefault(o => o.Id == req.OccurrenceId.Value);
                if (occurrence == null) return Results.NotFound();
                if (occurrence.Status == OccurrenceStatus.Paid) return Results.Conflict();
            }
            else
            {
                occurrence = commitment.Occurrences
                    .Where(o => o.Status == OccurrenceStatus.Pending || o.Status == OccurrenceStatus.Upcoming)
                    .OrderBy(o => o.ExpectedDate)
                    .FirstOrDefault();
            }

            if (occurrence != null)
            {
                occurrence.Status = OccurrenceStatus.Paid;
                occurrence.PaidAt = now;
                occurrence.ActualAmount = req.ActualAmount ?? commitment.Amount;
                occurrence.ActualTransactionId = req.TransactionId;
            }
            else
            {
                occurrence = new CommitmentOccurrence
                {
                    CommitmentId = commitment.Id,
                    ExpectedDate = commitment.NextDueDate,
                    ExpectedAmount = commitment.Amount,
                    ActualAmount = req.ActualAmount ?? commitment.Amount,
                    ActualTransactionId = req.TransactionId,
                    Status = OccurrenceStatus.Paid,
                    PaidAt = now
                };
                db.CommitmentOccurrences.Add(occurrence);
            }

            if (commitment.IsRecurring)
            {
                commitment.NextDueDate = CalculateNextDueDate(commitment.NextDueDate, commitment.Frequency, commitment.DueDate.Day);
                commitment.IsPaid = false;

                // Add next pending occurrence
                db.CommitmentOccurrences.Add(new CommitmentOccurrence
                {
                    CommitmentId = commitment.Id,
                    ExpectedDate = commitment.NextDueDate,
                    ExpectedAmount = commitment.Amount,
                    Status = OccurrenceStatus.Pending
                });
            }
            else
            {
                commitment.IsPaid = true;
                commitment.Status = CommitmentStatus.Paid;
            }

            commitment.UpdatedAt = now;
            try
            {
                await db.SaveChangesAsync();
            }
            catch (DbUpdateException) when (req.TransactionId.HasValue)
            {
                // The unique link can be claimed after the ownership check.
                if (await db.CommitmentOccurrences.AnyAsync(o => o.ActualTransactionId == req.TransactionId))
                    return Results.Conflict();
                throw;
            }

            return Results.Ok(MapCommitmentToResponse(commitment));
        }).RequireAuthorization();

        routes.MapGet("/api/commitments/upcoming", async (ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var now = DateTime.UtcNow.AddHours(3).Date;
            var list = await db.FinancialCommitments
                .Include(c => c.Occurrences)
                .Where(c => c.UserId == userId.Value && c.Status == CommitmentStatus.Active && !c.IsPaid)
                .OrderBy(c => c.NextDueDate)
                .ToListAsync();

            return Results.Ok(list.Select(MapCommitmentToResponse));
        }).RequireAuthorization();

        routes.MapGet("/api/commitments/summary", async (ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var now = DateTime.UtcNow;
            var today = now.AddHours(3).Date;
            var weekFromNow = today.AddDays(7);

            var commitments = await db.FinancialCommitments
                .Include(c => c.Occurrences)
                .Where(c => c.UserId == userId.Value)
                .ToListAsync();

            var active = commitments.Where(c => c.Status == CommitmentStatus.Active).ToList();

            decimal totalMonthly = active
                .Where(c => c.Frequency == CommitmentFrequency.Monthly)
                .Sum(c => c.Amount);

            decimal upcomingThisMonth = active
                .Where(c => !c.IsPaid && c.NextDueDate.Month == now.Month && c.NextDueDate.Year == now.Year)
                .Sum(c => c.Amount);

            int dueSoon = active.Count(c => !c.IsPaid && c.NextDueDate >= today && c.NextDueDate <= weekFromNow);
            int overdue = active.Count(c => !c.IsPaid && c.NextDueDate < today);

            return Results.Ok(new CommitmentSummaryResponse(
                totalMonthly,
                upcomingThisMonth,
                dueSoon,
                overdue,
                active.Select(MapCommitmentToResponse).ToList()
            ));
        }).RequireAuthorization();

        routes.MapPost("/api/commitments/match-transaction", async (MatchCommitmentRequest req, ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var activeCommitments = await db.FinancialCommitments
                .Include(c => c.Occurrences)
                .Where(c => c.UserId == userId.Value && c.Status == CommitmentStatus.Active && !c.IsPaid)
                .ToListAsync();

            if (!activeCommitments.Any())
            {
                return Results.Ok(new CommitmentMatchResponse(null, null, 0, false, null, null, null));
            }

            FinancialCommitment? bestMatch = null;
            double bestScore = 0;

            foreach (var c in activeCommitments)
            {
                double score = 0;

                // Amount matching
                decimal diff = Math.Abs(c.Amount - req.TransactionAmount);
                if (diff < 0.01m) score += 0.50;
                else if (diff / c.Amount <= 0.10m) score += 0.25;

                // Merchant matching
                if (!string.IsNullOrEmpty(req.Merchant))
                {
                    var merchant = req.Merchant.ToLowerInvariant();
                    var title = c.Title.ToLowerInvariant();
                    var provider = (c.Merchant ?? "").ToLowerInvariant();

                    if (merchant.Contains(title) || title.Contains(merchant)) score += 0.35;
                    else if (!string.IsNullOrEmpty(provider) && (merchant.Contains(provider) || provider.Contains(merchant))) score += 0.35;
                }

                // Date proximity (+/- 7 days)
                int dayDiff = Math.Abs((c.NextDueDate.Date - req.TransactionDate.Date).Days);
                if (dayDiff <= 3) score += 0.15;
                else if (dayDiff <= 7) score += 0.10;

                if (score > bestScore)
                {
                    bestScore = score;
                    bestMatch = c;
                }
            }

            if (bestMatch != null && bestScore >= 0.70)
            {
                var occurrence = bestMatch.Occurrences
                    .FirstOrDefault(o => o.Status == OccurrenceStatus.Pending || o.Status == OccurrenceStatus.Upcoming);

                return Results.Ok(new CommitmentMatchResponse(
                    bestMatch.Id,
                    bestMatch.Title,
                    Math.Round(bestScore, 2),
                    bestScore >= 0.95,
                    occurrence?.Id,
                    $"هذا يبدو أنه سداد التزام {bestMatch.Title}.",
                    $"This appears to be payment for commitment: {bestMatch.Title}."
                ));
            }

            return Results.Ok(new CommitmentMatchResponse(null, null, 0, false, null, null, null));
        }).RequireAuthorization();
    }
}
