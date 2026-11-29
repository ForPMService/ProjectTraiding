namespace ProjectTraiding.Moex.HttpNew.Options;

/// <summary>
/// Настройки нового контура получения текущего дня из Moex:Realtime:Enabled.
/// </summary>
public sealed class MoexRealtimeOptions
{
    /// <summary>
    /// Общий флаг будущего нового приёмника: false отключает его и не меняет старый контур.
    /// </summary>
    public bool Enabled { get; set; }
}
