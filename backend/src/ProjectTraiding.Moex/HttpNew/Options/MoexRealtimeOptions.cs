namespace ProjectTraiding.Moex.HttpNew.Options;

/// <summary>
/// Настройки нового контура получения текущего дня из Moex:Realtime:Enabled.
/// </summary>
public sealed class MoexRealtimeOptions
{
    /// <summary>
    /// Общий флаг четырёх фоновых служб приёма текущих данных MOEX.
    /// </summary>
    public bool Enabled { get; set; }

    /// <summary>
    /// Допустимая пауза между успешными опросами инструмента, выраженная
    /// в периодах опроса конкретного приёмника.
    /// </summary>
    public int RealtimeStalePollIntervals { get; set; } = 5;
}
