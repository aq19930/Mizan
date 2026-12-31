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
            // No verified insight feed is configured.
            return Results.Ok(Array.Empty<object>());
        }).RequireAuthorization();

        routes.MapGet("/api/ai/forecast", async (ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var tomorrow = DateTime.UtcNow.AddHours(3).Date.AddDays(1);
            var commitmentsTomorrow = await db.FinancialCommitments
                .Where(c => c.UserId == userId.Value && c.Status == CommitmentStatus.Active && !c.IsPaid && c.NextDueDate.Date == tomorrow)
                .ToListAsync();

            decimal scheduledCommitmentTomorrow = commitmentsTomorrow.Sum(c => c.Amount);
            decimal discretionaryExpected = 0m;
            decimal discretionaryLower = 0m;
            decimal discretionaryUpper = 0m;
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
                confidence = 0.0,
                factors = new[] { "Scheduled commitments only" }
            };
            return Results.Ok(forecast);
        }).RequireAuthorization();
    }
}
