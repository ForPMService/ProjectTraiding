namespace ProjectTraiding.Moex.HttpNew.Options;

/// <summary>
/// Параметры организации исторических загрузчиков из Moex:History.
/// </summary>
public sealed class MoexHistoryOptions
{
    /// <summary>
    /// Положительное число параллельных исторических загрузчиков; не выше MaxConnectionsPerServer итогового профиля History.
    /// </summary>
    public int LoadWorkerConcurrency { get; set; }
}
