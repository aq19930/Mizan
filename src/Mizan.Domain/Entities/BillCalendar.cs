using Mizan.Domain.Enums;

namespace Mizan.Domain.Entities;

public static class BillCalendar
{
    // SQL loses Kind. Older Riyadh clients serialized midnight as 21:00 the previous day.
    public static DateTime Label(DateTime date) =>
        DateTime.SpecifyKind(date.TimeOfDay == TimeSpan.FromHours(21) && date.Date < DateTime.MaxValue.Date
            ? date.Date.AddDays(1) : date, DateTimeKind.Utc);

    public static DateTime? Next(FinancialCommitment bill, DateTime due)
    {
        if (!bill.IsRecurring) return null;
        int months = bill.Frequency switch
        {
            CommitmentFrequency.Monthly => 1,
            CommitmentFrequency.Quarterly => 3,
            CommitmentFrequency.SemiAnnual => 6,
            CommitmentFrequency.Annual => 12,
            _ => 0
        };
        DateTime next;
        if (bill.Frequency == CommitmentFrequency.Weekly && due <= DateTime.MaxValue.AddDays(-7))
            next = due.AddDays(7);
        else if (months > 0 && due <= DateTime.MaxValue.AddMonths(-months))
        {
            var month = due.AddMonths(months);
            var day = Math.Min(Label(bill.DueDate).Day, DateTime.DaysInMonth(month.Year, month.Month));
            next = month.AddDays(day - month.Day);
        }
        else return null;
        return bill.EndDate is { } end && next.Date > Label(end).Date ? null : next;
    }

    public static IEnumerable<DateTime> Dates(FinancialCommitment bill, DateTime start, DateTime until)
    {
        if (bill.IsPaid || bill.Status is not (CommitmentStatus.Active or CommitmentStatus.Upcoming)) yield break;
        var date = Label(bill.NextDueDate).Date;
        if (bill.EndDate is { } end && date > Label(end).Date) yield break;
        while (date < until)
        {
            if (date >= start) yield return date;
            if (Next(bill, date) is not { } next) yield break;
            date = next;
        }
    }
}
