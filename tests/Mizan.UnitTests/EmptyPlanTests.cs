using Mizan.Application.Services;
using Mizan.Contracts.AI;

public class EmptyPlanTests
{
    [Fact]
    public void NoSampleAmountsForEmptyAccount()
    {
        var context = new FinancialContextDto("SAR", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 30, 0, new());
        var plan = new FinancialPlanEngine().CalculateSalaryPlan(new(), context);
        Assert.Equal(0m, plan.Commitments);
        var budget = new FinancialSchedulingEngine().OptimizeBudget(new(), context);
        Assert.Equal(0m, budget.CurrentPlan.DailySpendTarget);
        Assert.Equal(0m, budget.OptimizedPlan.DailySpendTarget);
    }
}
