namespace ProjectTraiding.Moex.HttpNew.Options;

/// <summary>
/// Общие ограничения фактических HTTP-попыток и очереди для всех профилей из Moex:Http:Limits.
/// </summary>
public sealed class MoexHttpLimitsOptions
{
    /// <summary>
    /// Максимум фактических HTTP-попыток в секунду для общего ограничителя; допустимый диапазон — от 1 до 10 включительно.
    /// </summary>
    public int MaxRequestsPerSecond { get; set; }
    /// <summary>
    /// Положительный максимум запросов, ожидающих разрешения общего ограничителя.
    /// </summary>
    public int RateLimitQueueLimit { get; set; }
}
