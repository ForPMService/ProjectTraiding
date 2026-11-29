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
        catch (MoexTimeoutException exception)
        {
            CalendarTimeoutException timeoutException =
                exception.StatusCode == (int)HttpStatusCode.RequestTimeout
                    ? new CalendarTimeoutException(method)
                    : new CalendarTimeoutException(
                        exception.Message,
                        method,
                        exception.TimeoutSource,
                        exception.InnerException);

            if (checkStatus && exception.TimeoutSource != "body_read")
            {
                CalendarHttpLogMessages.RequestFailed(
                    _logger,
                    timeoutException,
                    _logSource,
                    method,
                    timeoutException.ErrorCategory,
                    (HttpStatusCode?)timeoutException.StatusCode,
                    timeoutException.TimeoutSource,
                    timeoutException.Message);
            }

            throw timeoutException;
        }
        catch (MoexHttpStatusException exception)
        {
            int statusCode = exception.StatusCode
                ?? throw new InvalidOperationException("MOEX status exception has no status code.");
            CalendarHttpStatusException statusException = new(
                method,
                statusCode,
                exception.ErrorCategory);

            if (checkStatus)
            {
                CalendarHttpLogMessages.RequestFailed(
                    _logger,
                    statusException,
                    _logSource,
                    method,
                    statusException.ErrorCategory,
                    (HttpStatusCode?)statusException.StatusCode,
                    null,
                    statusException.Message);
            }

            throw statusException;
        }
    }
}
