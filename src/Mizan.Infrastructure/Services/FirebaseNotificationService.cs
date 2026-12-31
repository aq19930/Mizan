using System.Text.Json;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using Mizan.Application.Interfaces;

namespace Mizan.Infrastructure.Services;

public class FirebaseNotificationService : IFirebaseNotificationService
{
    private readonly IConfiguration _configuration;
    private readonly ILogger<FirebaseNotificationService> _logger;
    private readonly HttpClient _httpClient;
    private readonly string? _projectId;
    private readonly bool _isEnabled;

    public FirebaseNotificationService(
        IConfiguration configuration,
        ILogger<FirebaseNotificationService> _logger,
        HttpClient httpClient)
    {
        _configuration = configuration;
        this._logger = _logger;
        _httpClient = httpClient;

        _projectId = _configuration["Firebase:ProjectId"];
        var enabledConfig = _configuration["Notification:Enabled"] ?? _configuration["Firebase:Enabled"] ?? "true";
        _isEnabled = bool.TryParse(enabledConfig, out var isEn) ? isEn : true;
    }

    public Task<bool> SendPushNotificationAsync(
        string token,
        string title,
        string body,
        Dictionary<string, string>? data = null,
        CancellationToken cancellationToken = default)
    {
        if (!_isEnabled || string.IsNullOrWhiteSpace(token))
        {
            _logger.LogInformation("FCM notification skipped. Enabled: {IsEnabled}, Token present: {HasToken}", _isEnabled, !string.IsNullOrWhiteSpace(token));
            return Task.FromResult(false);
        }

        // No authenticated delivery adapter is configured. Never count a simulated send.
        _logger.LogWarning("Push transport unavailable. No notification was sent.");
        return Task.FromResult(false);
    }

    public async Task<int> SendMulticastNotificationAsync(
        IEnumerable<string> tokens,
        string title,
        string body,
        Dictionary<string, string>? data = null,
        CancellationToken cancellationToken = default)
    {
        var tokenList = tokens?.Where(t => !string.IsNullOrWhiteSpace(t)).Distinct().ToList() ?? new List<string>();
        if (tokenList.Count == 0) return 0;

        int sentCount = 0;
        foreach (var token in tokenList)
        {
            var sent = await SendPushNotificationAsync(token, title, body, data, cancellationToken);
            if (sent) sentCount++;
        }

        return sentCount;
    }
}
