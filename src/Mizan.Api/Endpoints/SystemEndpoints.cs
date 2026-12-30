using Microsoft.EntityFrameworkCore;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Api.Endpoints;

internal static class SystemEndpoints
{
    internal static void MapSystemEndpoints(this IEndpointRouteBuilder routes)
    {
        // -----------------------------------------------------------------------------
        // Health & Info (Google Cloud Run & Monitoring)
        // -----------------------------------------------------------------------------
        routes.MapGet("/health", () => Results.Ok(new { status = "Healthy" }))
           .AllowAnonymous();

        routes.MapGet("/health/ready", async (MizanDbContext db, CancellationToken ct) =>
        {
            try
            {
                await db.Wallets.AsNoTracking().AnyAsync(ct);
                await db.Transactions.AsNoTracking().AnyAsync(ct);
                return Results.Ok(new { status = "Ready" });
            }
            catch (Exception) when (!ct.IsCancellationRequested)
            {
                return Results.StatusCode(StatusCodes.Status503ServiceUnavailable);
            }
        }).AllowAnonymous();

        routes.MapGet("/api/health", () => Results.Ok(new
        {
            status = "Healthy",
            app = "MIZAN Core API",
            version = "1.0.0",
            timestamp = DateTime.UtcNow
        })).AllowAnonymous();

        routes.MapGet("/api/system/version", (IHostEnvironment env) => Results.Ok(new
        {
            version = "1.0.0",
            name = "MIZAN Core API",
            environment = env.EnvironmentName
        })).AllowAnonymous();

        routes.MapGet("/api/info", () => Results.Ok(new
        {
            name = "MIZAN — ميزان",
            tagline = "Balance your money. Own your future. / وازن مالك. امك مستقبلك.",
            currency = "SAR",
            market = "Saudi Arabia"
        })).AllowAnonymous();

        // -----------------------------------------------------------------------------
        // Categories
        // -----------------------------------------------------------------------------
        routes.MapGet("/api/categories", async (MizanDbContext db) =>
        {
            var categories = await db.Categories
                .OrderBy(c => c.NameAr)
                .Select(c => new
                {
                    c.Id,
                    c.Key,
                    c.NameAr,
                    c.NameEn,
                    c.Icon,
                    c.ColorHex
                })
                .ToListAsync();
            return Results.Ok(categories);
        });
    }
}
