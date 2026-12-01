namespace ProjectTraiding.Moex.Options
{
    /// <summary>
    /// Сетевые настройки сохранённого транспорта диагностики и порог свежести приёма.
    /// ISS = публичный API (iss.moex.com), без ключа.
    /// APIM = платный API (apim.moex.com), с Bearer-токеном. Используется ALGOPACK, Calendar
    /// и Realtime REST.
    /// </summary>
    public class MoexOptions
    {
        /// <summary>Base URL для ISS (без ключа). Default: https://iss.moex.com/iss</summary>
        public string IssBaseUrl { get; set; } = "https://iss.moex.com/iss";

        /// <summary>Base URL для APIM: ALGOPACK, Calendar и Realtime REST. Default: https://apim.moex.com/iss</summary>
        public string ApimBaseUrl { get; set; } = "https://apim.moex.com/iss";

        /// <summary>Bearer-токен для APIM. Через user-secrets или переменные окружения.</summary>
        public string AlgKey { get; set; } = string.Empty;

        /// <summary>
        /// Предельное время на ЧТЕНИЕ тела ответа (фаза после получения заголовков).
        /// Отдельный сторож от RequestTimeout: общий HttpClient.Timeout снимается (В1),
        /// и без этого предела зависшее чтение тела висело бы бесконечно. Рвётся
        /// типизированной MoexTimeoutException с источником "body_read", запрос повторяем.
        /// </summary>
        public TimeSpan BodyReadTimeout { get; set; } = TimeSpan.FromSeconds(30);

        public int MaxConnectionsPerServer { get; set; } = 10;
        // ── Rate Limiter ────────────────────────────────────

        /// <summary>
        /// Максимум HTTP-запросов к MOEX в секунду (все клиенты суммарно).
        /// MOEX ≈ 10 req/sec на IP (частная переписка, май 2026). Держим на верхней границе 10;
        /// проверка настроек не пропускает значения вне диапазона от одного до десяти.
        /// </summary>
        public int MaxRequestsPerSecond { get; set; } = 9;

        /// <summary>
        /// Максимум запросов, ожидающих жетон в очереди rate limiter.
        /// Если очередь полна — мгновенный отказ MoexRateLimitRejectedException.
        /// 64 — достаточно для нескольких параллельных пагинаций,
        /// но не даёт копить тысячу запросов при зависании.
        /// </summary>
        public int RateLimitQueueLimit { get; set; } = 256;

        /// <summary>
        /// Предельное время ОДНОЙ попытки запроса — фазы до получения заголовков ответа.
        /// Владелец предела — слой устойчивости (Polly AttemptTimeout), а не общий тайм-аут
        /// клиента, который снят (равен бесконечности). Фазу чтения тела охраняет отдельный
        /// BodyReadTimeout. Прежде это значение было зашито в коде как две минуты.
        /// </summary>
        public TimeSpan AttemptTimeout { get; set; } = TimeSpan.FromSeconds(30);

        /// <summary>
        /// Полный бюджет запроса вместе со всеми повторными попытками и ожиданиями между ними.
        /// Владелец — слой устойчивости (Polly TotalRequestTimeout). По истечении управление
        /// возвращается вызывающему коду. Прежде это значение было зашито в коде как десять минут.
        /// </summary>
        public TimeSpan TotalRequestTimeout { get; set; } = TimeSpan.FromMinutes(5);
        /// <summary>
        /// Сколько запрос ждёт жетон, прежде чем получить отказ.
        /// Если за это время жетон не появился — MoexRateLimitRejectedException.
        /// 30 секунд — долго ждать одного жетона, значит что-то сильно не так.
        /// </summary>
        public TimeSpan RateLimitAcquireTimeout { get; set; } = TimeSpan.FromSeconds(30);

        /// <summary>
        /// Во сколько интервалов опроса укладывается допустимая пауза между успешными
        /// опросами одного инструмента. Задаётся множителем, а не длительностью: интервалы
        /// опроса у сделок, стакана и свечей настраиваются независимо, и фиксированная
        /// длительность перестала бы им соответствовать при первом же изменении.
        /// </summary>
        public int RealtimeStalePollIntervals { get; set; } = 5;

        /// <summary>
        /// Каталог с сертификатами НУЦ Минцифры, относительно каталога приложения.
        /// Внутри ожидаются подкаталоги Roots (доверенные корни) и Intermediates
        /// (выпускающие, нужны для достройки цепочки). Корни заменяют системный набор,
        /// но только для клиентов биржи.
        /// </summary>
        public string CertificatesDirectory { get; set; } = "Certificates";

        /// <summary>
        /// Политика проверки отзыва для соединений с биржей. По умолчанию отключена,
        /// что сохраняет поведение, действовавшее до подключения корня НУЦ.
        /// </summary>
        public MoexRevocationPolicy CertificateRevocationPolicy { get; set; } = MoexRevocationPolicy.Off;
    }
}
