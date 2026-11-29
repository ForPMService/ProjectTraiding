using ProjectTraiding.CustomFeatures.Errors;
using ProjectTraiding.Moex.Clients.Errors;
using ProjectTraiding.Moex.HttpNew.Clients;
using ProjectTraiding.Moex.Infrastructure.Buffers;
using System.Net;

namespace ProjectTraiding.CustomFeatures.Clients;

/// <summary>
/// Адаптирует общие HTTP-ошибки к публичным исключениям и итоговому событию календаря.
/// Сетевой отправкой и чтением тела владеет MoexHttpClient.ReadAsync.
/// </summary>
public sealed class CalendarHttpTransport
{
    private readonly HttpClient _httpClient;
    private readonly ILogger _logger;
    private readonly TimeSpan _bodyReadTimeout;
    private readonly string _logSource;
    private readonly bool _requiresApiKey;

    public CalendarHttpTransport(
        HttpClient httpClient,
        ILogger logger,
        TimeSpan bodyReadTimeout,
        string logSource,
        bool requiresApiKey)
    {
        _httpClient = httpClient;
        _logger = logger;
        _bodyReadTimeout = bodyReadTimeout;
        _logSource = logSource;
        _requiresApiKey = requiresApiKey;
    }

    /// <summary>
    /// Получает тело календарного ответа; адаптер сохраняет прежние ошибки и EventId 312,
    /// а общий клиент владеет запросом, статусом, телом и ограничением времени чтения.
    /// </summary>
    public async Task<RentedBuffer> GetAsync(
        string method,
        Dictionary<string, string>? queryParams,
        CancellationToken cancellationToken,
        bool checkStatus = true)
    {
        try
        {
            return await MoexHttpClient.ReadAsync(
                _httpClient,
                method,
                queryParams,
                _bodyReadTimeout,
                _requiresApiKey,
                checkStatus,
                cancellationToken).ConfigureAwait(false);
        }
        catch (MoexHttpException exception)
        {
            CalendarHttpException calendarException;
            switch (exception)
            {
                case MoexTimeoutException timeout:
                    calendarException = timeout.StatusCode ==
                        (int)HttpStatusCode.RequestTimeout
                            ? new CalendarTimeoutException(method)
                            : new CalendarTimeoutException(
                                timeout.Message,
                                method,
                                timeout.TimeoutSource,
                                timeout.InnerException);
                    break;

                case MoexHttpStatusException status:
                    calendarException = new CalendarHttpStatusException(
                        method,
                        status.StatusCode ?? throw new InvalidOperationException(
                            "MOEX status exception has no status code."),
                        status.ErrorCategory);
                    break;

                default:
                    throw;
            }

            if (checkStatus &&
                exception is not MoexTimeoutException { TimeoutSource: "body_read" })
            {
                CalendarHttpLogMessages.RequestFailed(
                    _logger,
                    calendarException,
                    _logSource,
                    method,
                    calendarException.ErrorCategory,
                    (HttpStatusCode?)calendarException.StatusCode,
                    (calendarException as CalendarTimeoutException)?.TimeoutSource,
                    calendarException.Message);
            }

            throw calendarException;
        }
    }
}
