namespace ProjectTraiding.Moex.HttpNew.Options;

public sealed class MoexRealtimeSeriesOptions
{
    public TimeSpan? UpdateInterval { get; set; }
    public TimeOnly? PublicationTimeMsk { get; set; }
    public TimeSpan PublicationDelay { get; set; }
    public TimeSpan RequestDelay { get; set; }
    public TimeSpan InstrumentFetchTimeout { get; set; }
    public int DataRetryCount { get; set; }
    public TimeSpan DataRetryInterval { get; set; }
}
