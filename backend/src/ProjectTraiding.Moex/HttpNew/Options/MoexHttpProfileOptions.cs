namespace ProjectTraiding.Moex.HttpNew.Options;

public sealed class MoexHttpProfileOptions
{
    public int MaxConnectionsPerServer { get; set; }
    public TimeSpan RateLimitAcquireTimeout { get; set; }
    public TimeSpan AttemptTimeout { get; set; }
    public TimeSpan TotalRequestTimeout { get; set; }
    public TimeSpan BodyReadTimeout { get; set; }
    public int MaxRetryAttempts { get; set; }
    public TimeSpan RetryAfterMaxDelay { get; set; }
}
