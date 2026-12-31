using System.Diagnostics;
using System.Text.Json;
using System.Net;
using System.Net.Http.Json;
using System.Net.Sockets;
using Mizan.Contracts.Auth;

public class ApiTests
{
    [Fact]
    public async Task SessionsAndReviewedMessages()
    {
        using var socket = new TcpListener(IPAddress.Loopback, 0);
        socket.Start();
        var port = ((IPEndPoint)socket.LocalEndpoint).Port;
        socket.Stop();
        var start = new ProcessStartInfo("dotnet", "Mizan.Api.dll") {
            WorkingDirectory = AppContext.BaseDirectory,
            CreateNoWindow = true, UseShellExecute = false
        };
        start.Environment["PORT"] = port.ToString();
        start.Environment["ASPNETCORE_ENVIRONMENT"] = start.Environment["DOTNET_ENVIRONMENT"] = "Testing";
        start.Environment["AI__Provider"] = "Local";
        start.Environment["AUTO_MIGRATE"] = "false";
        start.Environment["RUN_MIGRATIONS"] = "false";
        start.Environment["Jobs__InternalSecret"] = "";
        start.Environment["Internal__JobsToken"] = "";
        using var server = Process.Start(start)!;
        try
        {
            using var client = new HttpClient { BaseAddress = new Uri($"http://127.0.0.1:{port}/api/") };
            for (int attempt = 0; attempt < 50; attempt++)
            {
                try { await client.GetAsync("/health"); break; }
                catch (HttpRequestException) when (!server.HasExited) { await Task.Delay(200); }
            }
            (await client.GetAsync("/health/ready")).EnsureSuccessStatusCode();
            Assert.Equal(HttpStatusCode.ServiceUnavailable,
                (await client.PostAsync("/internal/jobs/daily-summary", null)).StatusCode);
            Assert.Equal(HttpStatusCode.Unauthorized, (await client.GetAsync("transactions")).StatusCode);
            var reg = await client.PostAsJsonAsync("auth/register", new RegisterRequest("Test User", "test@example.org", "Example123!"));
            var auth = (await reg.EnsureSuccessStatusCode().Content.ReadFromJsonAsync<AuthResponse>())!;
            Assert.Equal(HttpStatusCode.Unauthorized, (await client.PostAsJsonAsync("auth/login", new LoginRequest(auth.Email,"wrong"))).StatusCode);
            var ticket = new RefreshTokenRequest(auth.RefreshToken);
            var refresh = await client.PostAsJsonAsync("auth/refresh", ticket);
            var next = (await refresh.EnsureSuccessStatusCode().Content.ReadFromJsonAsync<AuthResponse>())!;
            Assert.Equal(HttpStatusCode.Unauthorized, (await client.PostAsJsonAsync("auth/refresh", ticket)).StatusCode);
            client.DefaultRequestHeaders.Authorization = new("Bearer", next.AccessToken);
            Assert.Equal(HttpStatusCode.BadRequest, (await client.PostAsJsonAsync("messages/classify",new[]{"1234"})).StatusCode);
            Assert.Equal(HttpStatusCode.NoContent, (await client.PostAsJsonAsync("messages/classify",new[]{"purchase"})).StatusCode);
            Assert.Empty((await client.GetFromJsonAsync<object[]>("transactions"))!);
            var opening = new { name = "Synthetic", initialBalance = 1000m, currency = "SAR" };
            (await client.PostAsJsonAsync("wallets", opening)).EnsureSuccessStatusCode();
            var purchase = new { type = "PURCHASE", amount = 45, fee = 5, totalDebit = 1, currency = "SAR", merchant = "Test", transactionDate = DateTime.UtcNow, source = "SMS", confidence = 1, messageHash = "test-message" };
            for (var i=0; i<2; i++)
                (await client.PostAsJsonAsync("transactions/detected", purchase)).EnsureSuccessStatusCode();
            Assert.Single((await client.GetFromJsonAsync<object[]>("transactions"))!);
            var posted = Assert.Single((await client.GetFromJsonAsync<JsonElement[]>("transactions"))!);
            Assert.Equal(50m, posted.GetProperty("totalDebit").GetDecimal());
            Assert.Equal(5m, posted.GetProperty("fee").GetDecimal());
            (await client.PostAsJsonAsync("wallets", opening)).EnsureSuccessStatusCode();
            var wallet = Assert.Single((await client.GetFromJsonAsync<JsonElement[]>("wallets"))!);
            Assert.Equal(950m, wallet.GetProperty("currentBalance").GetDecimal());
            Assert.Equal(HttpStatusCode.Conflict, (await client.PostAsJsonAsync("wallets",
                opening with { name = "Other", initialBalance = 500m })).StatusCode);
            var original = Assert.Single((await client.GetFromJsonAsync<JsonElement[]>("wallets"))!);
            Assert.Equal("Synthetic", original.GetProperty("name").GetString());
            Assert.Equal(950m, original.GetProperty("currentBalance").GetDecimal());
            var bill = new { title="Bill", category="Utilities", amount=100, currency="SAR", frequency="OneTime", startDate=DateTime.UtcNow, dueDate=DateTime.UtcNow.AddDays(2), isRecurring=false, autoRenew=false, reference="sms:test-bill" };
            for (var i=0; i<2; i++)
                (await client.PostAsJsonAsync("commitments", bill)).EnsureSuccessStatusCode();
            var invoice = Assert.Single((await client.GetFromJsonAsync<JsonElement[]>("commitments"))!);
            var path = $"commitments/{invoice.GetProperty("id").GetGuid()}/mark-paid";
            Assert.Equal(HttpStatusCode.NotFound,
                (await client.PostAsJsonAsync(path, new { transactionId = Guid.NewGuid() })).StatusCode);
            (await client.PostAsJsonAsync(path, new { transactionId = posted.GetProperty("id").GetGuid() })).EnsureSuccessStatusCode();
            Assert.Equal(HttpStatusCode.Conflict, (await client.PostAsJsonAsync(path, new { })).StatusCode);
            var manual = new { walletId = wallet.GetProperty("id").GetGuid(), transactionType = 0,
                amount = 120.50m, currency = "SAR", merchant = "Synthetic", transactionDate = DateTime.UtcNow,
                referenceNumber = "manual-retry-1" };
            async Task<Guid> Submit()
            {
                var result = await client.PostAsJsonAsync("transactions", manual);
                return (await result.EnsureSuccessStatusCode().Content.ReadFromJsonAsync<JsonElement>()).GetProperty("id").GetGuid();
            }
            var saved = await Submit();
            Assert.Equal(saved, await Submit());
            var offset = await client.PostAsJsonAsync("transactions", new
            {
                manual.walletId, manual.transactionType, manual.amount, manual.currency, manual.merchant,
                transactionDate = new DateTimeOffset(manual.transactionDate).ToOffset(TimeSpan.FromHours(3)),
                manual.referenceNumber
            });
            Assert.Equal(saved, (await offset.EnsureSuccessStatusCode().Content.ReadFromJsonAsync<JsonElement>())
                .GetProperty("id").GetGuid());
            Assert.Equal(HttpStatusCode.Conflict, (await client.PostAsJsonAsync("transactions", manual with { amount = 125m })).StatusCode);
            Assert.Equal(829.50m, Assert.Single((await client.GetFromJsonAsync<JsonElement[]>("wallets"))!).GetProperty("currentBalance").GetDecimal());
            (await client.DeleteAsync($"transactions/{saved}")).EnsureSuccessStatusCode();
            Assert.Equal(HttpStatusCode.Conflict, (await client.PostAsJsonAsync("transactions", manual)).StatusCode);

            var due = new DateTime(2028, 1, 31, 12, 0, 0, DateTimeKind.Utc);
            var monthly = new { title="Rent", category="Housing", amount=100, currency="SAR",
                frequency="Monthly", startDate=due, dueDate=due, isRecurring=true, autoRenew=false };
            var rent = await client.PostAsJsonAsync("commitments", monthly);
            var rentId = (await rent.EnsureSuccessStatusCode().Content.ReadFromJsonAsync<JsonElement>())
                .GetProperty("id").GetGuid();
            var settle = $"commitments/{rentId}/mark-paid";
            Assert.Equal(HttpStatusCode.Conflict,
                (await client.PostAsJsonAsync(settle, new { transactionId = posted.GetProperty("id").GetGuid() })).StatusCode);
            foreach (var expected in new[] { due.AddMonths(1), due.AddMonths(2) })
            {
                var response = await client.PostAsJsonAsync(settle, new { });
                var updated = await response.EnsureSuccessStatusCode().Content.ReadFromJsonAsync<JsonElement>();
                Assert.Equal(expected, updated.GetProperty("nextDueDate").GetDateTime());
            }
            Assert.Single((await client.GetFromJsonAsync<object[]>("transactions"))!);
        }
        finally { if (!server.HasExited) { server.Kill(); await server.WaitForExitAsync(); } }
    }
}
