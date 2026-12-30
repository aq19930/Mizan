using Mizan.Domain.Entities;

public class SessionTests
{
    [Fact]
    public void TicketsAreSingleUseAndPurposeBound()
    {
        using var tickets = new AuthTickets();
        var user = new User();
        tickets.Issue("session", "test", user, TimeSpan.FromMinutes(1));
        Assert.Null(tickets.Redeem("reset", "test"));
        Assert.Equal(user.Id, tickets.Redeem("session", "test")?.Owner);
        Assert.Null(tickets.Redeem("session", "test"));
    }

    [Fact]
    public void OnlyKnownCuesCanReachModel()
    {
        Assert.True(MessageClassifier.Valid(["bill", "due"]));
        Assert.False(MessageClassifier.Valid(["bill", "123456"]));
        Assert.False(MessageClassifier.Valid(["send my private details"]));
    }
}
