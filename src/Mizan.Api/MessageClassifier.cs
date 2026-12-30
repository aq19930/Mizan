using Mizan.Application.Interfaces;

public static class MessageClassifier
{
    private static readonly HashSet<string> Allowed = new(
        "purchase debit credit deposit refund salary transfer incoming outgoing payment paid bill due invoice outstanding issued received sent withdrawal fee subscription".Split(' '));
    public static bool Valid(string[] cues) => cues.Length is > 0 and <= 24 && cues.All(Allowed.Contains);
    public static async Task<string?> Classify(IAIProvider ai, string[] cues)
    {
        if (!Valid(cues)) return null;
        var result = (await ai.GenerateResponseAsync(
            "Classify ordered financial SMS cues. Reply ONLY one label PURCHASE, DEPOSIT, REFUND, SALARY, TRANSFER_IN, TRANSFER_OUT, BILL_PAYMENT, ATM_WITHDRAWAL, FEE, SUBSCRIPTION, DUE or UNKNOWN. Unpaid or issued invoices are DUE. A bill is BILL_PAYMENT only if explicitly paid. Ambiguous means UNKNOWN.",
            string.Join(" ", cues))).Trim();
        if (cues.Any(c => c is "due" or "outstanding" or "issued") && !cues.Contains("paid")) return "DUE";
        if (result == "BILL_PAYMENT" && !cues.Contains("paid")) return null;
        return result is "PURCHASE" or "DEPOSIT" or "REFUND" or "SALARY" or "TRANSFER_IN" or "TRANSFER_OUT" or "BILL_PAYMENT" or "ATM_WITHDRAWAL" or "FEE" or "SUBSCRIPTION" or "DUE" ? result : null;
    }
}
