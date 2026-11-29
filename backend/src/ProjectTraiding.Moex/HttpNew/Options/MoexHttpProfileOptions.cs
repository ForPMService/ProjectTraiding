namespace ProjectTraiding.Moex.HttpNew.Options;

/// <summary>
/// Параметры сетевого конвейера профиля из Moex:Http:Defaults с индивидуальными переопределениями в Moex:Http:&lt;имя профиля&gt;.
/// </summary>
public sealed class MoexHttpProfileOptions
{
    /// <summary>
    /// Положительный максимум соединений с сервером для профиля; это не число загрузчиков.
    /// </summary>
    public int MaxConnectionsPerServer { get; set; }
    /// <summary>
    /// Положительный бюджет ожидания разрешения общего ограничителя в рамках попытки.
    /// </summary>
    public TimeSpan RateLimitAcquireTimeout { get; set; }
    /// <summary>
    /// Положительный бюджет одной сетевой попытки до получения заголовков, включая ожидание ограничителя.
    /// </summary>
    public TimeSpan AttemptTimeout { get; set; }
    /// <summary>
    /// Положительный общий бюджет до получения заголовков, включающий повторы и паузы.
    /// </summary>
    public TimeSpan TotalRequestTimeout { get; set; }
    /// <summary>
    /// Отдельный положительный бюджет чтения тела ответа после получения заголовков.
    /// </summary>
    public TimeSpan BodyReadTimeout { get; set; }
    /// <summary>
    /// Положительное число дополнительных сетевых попыток после первой; это не повторы публикации данных.
    /// </summary>
    public int MaxRetryAttempts { get; set; }
    /// <summary>
    /// Положительный предел учитываемой задержки Retry-After.
    /// </summary>
    public TimeSpan RetryAfterMaxDelay { get; set; }
}
