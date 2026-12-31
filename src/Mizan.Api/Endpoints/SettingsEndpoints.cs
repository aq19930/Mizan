using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using Mizan.Contracts.Settings;
using Mizan.Domain.Entities;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Api.Endpoints;

internal static class SettingsEndpoints
{
    private static UserSettingsResponse Response(User user, UserPreferences p) =>
        new(p.NotificationTransactions, p.NotificationDailySummary, p.NotificationBudgetWarnings,
            p.NotificationBillReminders, p.SmartDetectionEnabled, user.PreferredLanguage,
            user.PreferredCurrency, p.ThemeMode);

    internal static void MapSettingsEndpoints(this IEndpointRouteBuilder routes)
    {
        routes.MapGet("/api/settings", async (ClaimsPrincipal principal, MizanDbContext db) =>
        {
            if (EndpointUser.GetUserId(principal) is not Guid id || await db.Users.FindAsync(id) is not User user)
                return Results.Unauthorized();
            return Results.Ok(Response(user, await db.Preferences.FindAsync(id) ?? new UserPreferences()));
        }).RequireAuthorization();

        routes.MapPut("/api/settings", async (UpdateSettingsRequest req, ClaimsPrincipal principal, MizanDbContext db) =>
        {
            if (EndpointUser.GetUserId(principal) is not Guid id || await db.Users.FindAsync(id) is not User user)
                return Results.Unauthorized();
            var p = await db.Preferences.FindAsync(id);
            if (p == null)
            {
                p = new UserPreferences { UserId = id };
                db.Preferences.Add(p);
            }
            p.NotificationTransactions = req.NotificationTransactions ?? p.NotificationTransactions;
            p.NotificationDailySummary = req.NotificationDailySummary ?? p.NotificationDailySummary;
            p.NotificationBudgetWarnings = req.NotificationBudgetWarnings ?? p.NotificationBudgetWarnings;
            p.NotificationBillReminders = req.NotificationBillReminders ?? p.NotificationBillReminders;
            p.SmartDetectionEnabled = req.SmartDetectionEnabled ?? p.SmartDetectionEnabled;
            p.ThemeMode = req.ThemeMode ?? p.ThemeMode;
            user.PreferredLanguage = req.PreferredLanguage ?? user.PreferredLanguage;
            user.PreferredCurrency = req.PreferredCurrency ?? user.PreferredCurrency;
            try { await db.SaveChangesAsync(); }
            catch (DbUpdateException) when (db.Entry(p).State == EntityState.Added)
            {
                if (await db.Preferences.AnyAsync(x => x.UserId == id)) return Results.Conflict();
                throw;
            }
            return Results.Ok(Response(user, p));
        }).RequireAuthorization();
    }
}
