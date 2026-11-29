namespace ProjectTraiding.Moex.HttpNew.Options;

/// <summary>
/// Общие параметры организации загрузки и задач из Moex:Loading.
/// </summary>
public sealed class MoexLoadingOptions
{
    /// <summary>
    /// Положительный максимум страниц одной операции загрузки, а не размер страницы источника.
    /// </summary>
    public int MaxPagesPerLoad { get; set; }
    /// <summary>
    /// Положительный интервал проверки пустой очереди фоновых задач загрузки и удаления.
    /// </summary>
    public TimeSpan TaskQueuePollInterval { get; set; }
}
