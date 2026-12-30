using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using Mizan.Contracts.Settings;

namespace Mizan.Api.Endpoints;

internal static class SettingsEndpoints
{
    internal static void MapSettingsEndpoints(this IEndpointRouteBuilder routes)
    {
        // -----------------------------------------------------------------------------
        // Settings
        // -----------------------------------------------------------------------------
        routes.MapGet("/api/settings", (ClaimsPrincipal principal) =>
        {
            return Results.Ok(new UserSettingsResponse(
                NotificationTransactions: true,
                NotificationDailySummary: true,
                NotificationBudgetWarnings: true,
                NotificationBillReminders: true,
                SmartDetectionEnabled: true,
                PreferredLanguage: "ar",
                PreferredCurrency: "SAR",
                ThemeMode: "light"
            ));
        }).RequireAuthorization();

        routes.MapPut("/api/settings", (UpdateSettingsRequest req, ClaimsPrincipal principal) =>
        {
            return Results.Ok(new UserSettingsResponse(
                NotificationTransactions: req.NotificationTransactions ?? true,
                NotificationDailySummary: req.NotificationDailySummary ?? true,
                NotificationBudgetWarnings: req.NotificationBudgetWarnings ?? true,
                NotificationBillReminders: req.NotificationBillReminders ?? true,
                SmartDetectionEnabled: req.SmartDetectionEnabled ?? true,
                PreferredLanguage: req.PreferredLanguage ?? "ar",
                PreferredCurrency: req.PreferredCurrency ?? "SAR",
                ThemeMode: req.ThemeMode ?? "light"
            ));
        }).RequireAuthorization();
    }
}
