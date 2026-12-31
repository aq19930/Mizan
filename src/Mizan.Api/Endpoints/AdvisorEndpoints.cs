using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using Mizan.Application.Interfaces;
using Mizan.Contracts.AI;
using Mizan.Domain.Entities;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Api.Endpoints;

internal static class AdvisorEndpoints
{
    internal static void MapAdvisorEndpoints(this IEndpointRouteBuilder routes)
    {
        // -----------------------------------------------------------------------------
        // AI Chat & Conversations (Section 122)
        // -----------------------------------------------------------------------------
        routes.MapPost("/api/ai/chat", async (AIChatRequest req, IAIChatService chatService, MizanDbContext db, ClaimsPrincipal principal) =>
        {
            var userIdClaim = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!Guid.TryParse(userIdClaim, out var userId)) return Results.Unauthorized();

            if (!await db.Users.AnyAsync(u => u.Id == userId && u.AiChatEnabled)) return Results.Forbid();
            if (req.ConversationId is Guid conversationId &&
                !await db.AIConversations.AnyAsync(c => c.Id == conversationId && c.UserId == userId))
                return Results.NotFound();

            var response = await chatService.ProcessChatAsync(userId, req);
            return Results.Ok(response);
        }).RequireAuthorization().RequireRateLimiting("ai-policy");

        routes.MapGet("/api/ai/conversations", async (MizanDbContext db, ClaimsPrincipal principal) =>
        {
            var userIdClaim = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!Guid.TryParse(userIdClaim, out var userId)) return Results.Unauthorized();

            var convs = await db.AIConversations
                .Where(c => c.UserId == userId)
                .OrderByDescending(c => c.UpdatedAt)
                .Select(c => new AIConversationResponse(
                    c.Id,
                    c.Title,
                    c.CreatedAt,
                    c.UpdatedAt,
                    c.Messages.Count
                ))
                .ToListAsync();

            return Results.Ok(convs);
        }).RequireAuthorization();

        routes.MapGet("/api/ai/conversations/{id:guid}", async (Guid id, MizanDbContext db, ClaimsPrincipal principal) =>
        {
            var userIdClaim = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!Guid.TryParse(userIdClaim, out var userId)) return Results.Unauthorized();

            var conv = await db.AIConversations
                .Include(c => c.Messages.OrderBy(m => m.CreatedAt))
                .FirstOrDefaultAsync(c => c.Id == id && c.UserId == userId);

            if (conv == null) return Results.NotFound();

            var messages = conv.Messages.Select(m => new AIMessageResponse(
                m.Id,
                m.ConversationId,
                m.Role,
                m.Content,
                m.StructuredPayload,
                m.CreatedAt
            )).ToList();

            return Results.Ok(new
            {
                conv.Id,
                conv.Title,
                conv.CreatedAt,
                conv.UpdatedAt,
                Messages = messages
            });
        }).RequireAuthorization();

        routes.MapDelete("/api/ai/conversations/{id:guid}", async (Guid id, MizanDbContext db, ClaimsPrincipal principal) =>
        {
            var userIdClaim = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!Guid.TryParse(userIdClaim, out var userId)) return Results.Unauthorized();

            var conv = await db.AIConversations
                .FirstOrDefaultAsync(c => c.Id == id && c.UserId == userId);

            if (conv == null) return Results.NotFound();

            db.AIConversations.Remove(conv);
            await db.SaveChangesAsync();

            return Results.NoContent();
        }).RequireAuthorization();

        routes.MapPost("/api/ai/conversations", async (CreateConversationRequest req, MizanDbContext db, ClaimsPrincipal principal) =>
        {
            var userIdClaim = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!Guid.TryParse(userIdClaim, out var userId)) return Results.Unauthorized();

            var conv = new AIConversation
            {
                UserId = userId,
                Title = string.IsNullOrWhiteSpace(req.Title) ? "محادثة مالية جديدة" : req.Title.Trim()
            };
            db.AIConversations.Add(conv);
            await db.SaveChangesAsync();

            return Results.Ok(new AIConversationResponse(conv.Id, conv.Title, conv.CreatedAt, conv.UpdatedAt, 0));
        }).RequireAuthorization();

        routes.MapPost("/api/ai/loan-scenario", async (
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

        routes.MapPost("/api/ai/purchase-scenario", async (
            PurchaseScenarioRequest req,
            IFinancialContextService contextSvc,
            IPurchaseFeasibilityEngine purchaseEngine,
            ClaimsPrincipal principal) =>
        {
            var userIdClaim = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!Guid.TryParse(userIdClaim, out var userId)) return Results.Unauthorized();

            var ctx = await contextSvc.BuildContextAsync(userId, DateTime.UtcNow);
            var result = purchaseEngine.CalculatePurchaseScenario(req, ctx);
            return Results.Ok(result);
        }).RequireAuthorization();

        routes.MapPost("/api/ai/financial-plan", async (
            FinancialPlanRequest req,
            IFinancialContextService contextSvc,
            IFinancialPlanEngine planEngine,
            ClaimsPrincipal principal) =>
        {
            var userIdClaim = principal.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!Guid.TryParse(userIdClaim, out var userId)) return Results.Unauthorized();

            var ctx = await contextSvc.BuildContextAsync(userId, DateTime.UtcNow);
            var result = planEngine.CalculateSalaryPlan(req, ctx);
            return Results.Ok(result);
        }).RequireAuthorization();

        routes.MapGet("/api/ai/suggested-questions", () =>
        {
            var questionsAr = new List<string>
            {
                "حلل وضعي المالي",
                "كم أقدر أصرف؟",
                "وش التزاماتي القادمة؟",
                "رتب لي الراتب",
                "هل أقدر آخذ قرض؟",
                "هل أقدر أشتري سيارة؟",
                "كيف أوفر أكثر؟",
                "توقع رصيدي نهاية الشهر"
            };

            var questionsEn = new List<string>
            {
                "Analyze my financial position",
                "How much can I safely spend?",
                "What are my upcoming commitments?",
                "Organize my next salary",
                "Can I afford a loan?",
                "Can I afford a car purchase?",
                "How can I save more?",
                "Forecast my month-end balance"
            };

            return Results.Ok(new AISuggestedQuestionsResponse(questionsAr, questionsEn));
        });
    }
}
