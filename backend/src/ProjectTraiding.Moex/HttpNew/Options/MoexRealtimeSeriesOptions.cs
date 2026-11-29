namespace ProjectTraiding.Moex.HttpNew.Options;

/// <summary>
/// Настройки получения текущего дня из Moex:Realtime:Defaults с переопределениями в Moex:Realtime:Series:&lt;имя серии&gt;.
/// </summary>
public sealed class MoexRealtimeSeriesOptions
{
    /// <summary>
    /// Положительный период обновления или опроса; null означает, что используется PublicationTimeMsk.
    /// </summary>
    public TimeSpan? UpdateInterval { get; set; }
    /// <summary>
    /// Ежедневный ориентир публикации по Москве, а не время записи; null означает использование UpdateInterval. Полночь допустима.
    /// </summary>
    public TimeOnly? PublicationTimeMsk { get; set; }
    /// <summary>
    /// Неотрицательная предполагаемая задержка после границы обновления; это не гарантия источника.
    /// </summary>
    public TimeSpan PublicationDelay { get; set; }
    /// <summary>
    /// Неотрицательная дополнительная задержка после ожидаемой публикации перед первым запросом.
    /// </summary>
    public TimeSpan RequestDelay { get; set; }
    /// <summary>
    /// Положительный общий бюджет получения данных одного инструмента, включая страницы; не бюджет записи и не период опроса.
    /// </summary>
    public TimeSpan InstrumentFetchTimeout { get; set; }
    /// <summary>
    /// Неотрицательное число дополнительных запросов при успешном ответе без ожидаемой записи; 0 отключает повторы публикации и не влияет на сетевые повторы.
    /// </summary>
    public int DataRetryCount { get; set; }
    /// <summary>
    /// Неотрицательный шаг повторов ожидаемой записи; строго положительный, если DataRetryCount больше нуля.
    /// </summary>
    public TimeSpan DataRetryInterval { get; set; }
}
