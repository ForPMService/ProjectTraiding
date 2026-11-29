namespace ProjectTraiding.Moex.HttpNew.Options;

public sealed class MoexHttpLimitsOptions
{
    public int MaxRequestsPerSecond { get; set; }
    public int RateLimitQueueLimit { get; set; }
}
