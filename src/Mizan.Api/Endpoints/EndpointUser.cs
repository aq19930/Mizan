using System.Security.Claims;

namespace Mizan.Api.Endpoints;

internal static class EndpointUser
{
    internal static Guid? GetUserId(ClaimsPrincipal principal) =>
        Guid.TryParse(principal.FindFirstValue(ClaimTypes.NameIdentifier), out var id) ? id : null;
}
