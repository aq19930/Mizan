using Mizan.Domain.Entities;
using Mizan.Domain.Enums;

public class BillCalendarTests
{
    private static FinancialCommitment Monthly(DateTime due) => new()
    {
        NextDueDate = due, DueDate = due, Frequency = CommitmentFrequency.Monthly, Amount = 100m
    };

    [Fact]
    public void OldSqlMidnightUsesRiyadhDayAndAnchor()
    {
        var bill = Monthly(new DateTime(2027, 2, 28, 21, 0, 0));
        var due = BillCalendar.Label(bill.NextDueDate);
        Assert.Equal(DateTimeKind.Utc, due.Kind);
        Assert.Equal(new DateTime(2027, 3, 1), due);
        Assert.Equal(new DateTime(2027, 4, 1), BillCalendar.Next(bill, due));
    }

    [Fact]
    public void NinetyDaysIncludesThreeMonthlyPaymentsAndRestoresDay()
    {
        var start = new DateTime(2028, 1, 15);
        var bill = Monthly(new DateTime(2028, 1, 31));
        var dates = BillCalendar.Dates(bill, start, start.AddDays(90)).ToArray();
        Assert.Equal(new[] {31, 29, 31}, dates.Select(d => d.Day));
        Assert.Equal(300m, dates.Length * bill.Amount);
    }

    [Fact]
    public void WeeklyEndInclusiveAndRangeEndExclusive()
    {
        var first = new DateTime(2027, 3, 1);
        var bill = Monthly(first);
        bill.Frequency = CommitmentFrequency.Weekly;
        bill.EndDate = first.AddDays(14);
        Assert.Equal(3, BillCalendar.Dates(bill, first, first.AddMonths(1)).Count());
        Assert.Equal(2, BillCalendar.Dates(bill, first, first.AddDays(14)).Count());
        bill.IsRecurring = false;
        Assert.Single(BillCalendar.Dates(bill, first, first.AddMonths(1)));
        bill.IsPaid = true;
        Assert.Empty(BillCalendar.Dates(bill, first, first.AddMonths(1)));
    }

    [Fact]
    public void DistantAnnualBillDoesNotAffectThisMonth()
    {
        var first = new DateTime(2027, 1, 1);
        var bill = Monthly(first.AddMonths(10));
        bill.Frequency = CommitmentFrequency.Annual;
        Assert.Empty(BillCalendar.Dates(bill, first, first.AddMonths(1)));
    }
}
