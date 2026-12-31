namespace Mizan.Domain.Entities;

// Keep the receipt after a posting is deleted so a delayed retry cannot resurrect it.
public sealed class ManualReceipt
{
    public Guid UserId { get; set; }
    public required string Reference { get; set; }
    public Guid TransactionId { get; set; }
}

public sealed class DeviceSession
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid UserId { get; set; }
    public required string TokenDigest { get; set; }
    public required string PasswordVersion { get; set; }
    public DateTime ExpiresAt { get; set; }
}

public sealed class UserPreferences
{
    public Guid UserId { get; set; }
    public bool NotificationTransactions { get; set; } = true;
    public bool NotificationDailySummary { get; set; } = true;
    public bool NotificationBudgetWarnings { get; set; } = true;
    public bool NotificationBillReminders { get; set; } = true;
    public bool SmartDetectionEnabled { get; set; } = true;
    public string ThemeMode { get; set; } = "light";
}
