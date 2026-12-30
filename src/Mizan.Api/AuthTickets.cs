using System.Security.Cryptography;
using System.Text;
using Microsoft.Extensions.Caching.Memory;
using Mizan.Domain.Entities;

public sealed class AuthTickets : IDisposable
{
    private readonly MemoryCache cache = new(new MemoryCacheOptions { SizeLimit = 50000 });
    private readonly object gate = new();
    private record Ticket(Guid Owner, string Version);
    public static string Digest(string text) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(text)));
    public void Issue(string purpose, string secret, User user, TimeSpan lifetime)
    {
        lock (gate)
            cache.Set(purpose + Digest(secret), new Ticket(user.Id, Digest(user.PasswordHash)),
                new MemoryCacheEntryOptions().SetSize(1).SetAbsoluteExpiration(lifetime));
    }
    public (Guid Owner, string Version)? Redeem(string purpose, string? secret)
    {
        if (string.IsNullOrWhiteSpace(secret) || secret.Length > 256) return null;
        var key = purpose + Digest(secret);
        lock (gate)
        {
            if (cache.Get<Ticket>(key) is not Ticket ticket) return null;
            cache.Remove(key);
            return (ticket.Owner, ticket.Version);
        }
    }
    public void Dispose() => cache.Dispose();
}
