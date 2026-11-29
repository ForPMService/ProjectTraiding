namespace ProjectTraiding.Moex.HttpNew.Options;

public sealed class MoexLoadingOptions
{
    public int MaxPagesPerLoad { get; set; }
    public TimeSpan TaskQueuePollInterval { get; set; }
}
