using Microsoft.AspNetCore.WebUtilities;
using Microsoft.Extensions.Http;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Polly.Timeout;
using ProjectTraiding.Moex.Clients;
using ProjectTraiding.Moex.Clients.Errors;
using ProjectTraiding.Moex.HttpNew.Options;
using ProjectTraiding.Moex.Infrastructure.Buffers;
using System;
using System.Collections.Generic;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Threading;
using System.Threading.Tasks;

namespace ProjectTraiding.Moex.HttpNew.Clients;

/// <summary>
/// Выполняет именованные запросы MOEX и передаёт вызывающему коду единственный
/// арендованный буфер ответа. Предметное содержимое здесь не разбирается.
/// </summary>
public sealed class MoexHttpClient
{
    private readonly IHttpClientFactory _httpClientFactory;
    private readonly IOptionsMonitor<MoexHttpProfileOptions> _profiles;
    private readonly ILogger<MoexHttpClient> _logger;

    /// <summary>Создаёт клиент без состояния отдельных запросов.</summary>
    public MoexHttpClient(
        IHttpClientFactory httpClientFactory,
        IOptionsMonitor<MoexHttpProfileOptions> profiles,
        ILogger<MoexHttpClient> logger)
    {
        _httpClientFactory = httpClientFactory;
        _profiles = profiles;
        _logger = logger;
    }

    /// <summary>Получает успешный HTTP-ответ и передаёт владение его буфером вызывающему.</summary>
    public Task<RentedBuffer> GetAsync(
        string clientName,
        string method,
        Dictionary<string, string>? queryParams,
        CancellationToken cancellationToken)
    {
        return GetNamedAsync(clientName, method, queryParams, checkStatus: true, cancellationToken);
    }

    /// <summary>
    /// Получает тело любого финального HTTP-статуса без классификации статуса;
    /// тайм-аут фазы отправки также проходит без классификации. TLS, авторизация,
    /// лимитер, Polly и журналирование попыток остаются активны.
    /// </summary>
    public Task<RentedBuffer> GetRawAsync(
        string clientName,
        string method,
        Dictionary<string, string>? queryParams,
        CancellationToken cancellationToken)
    {
        return GetNamedAsync(clientName, method, queryParams, checkStatus: false, cancellationToken);
    }

    private async Task<RentedBuffer> GetNamedAsync(
        string clientName,
        string method,
        Dictionary<string, string>? queryParams,
        bool checkStatus,
        CancellationToken cancellationToken)
    {
        (string Profile, bool IsApim, string Flow, string Source) clientConfiguration =
            MoexHttpClientNames.GetConfiguration(clientName);
        MoexHttpProfileOptions profile = _profiles.Get(clientConfiguration.Profile);

        try
        {
            // HttpClientFactory владеет пулом handler-ов; этот экземпляр живёт до конца
            // чтения тела, после чего освобождается без закрытия общего пула.
            using HttpClient client = _httpClientFactory.CreateClient(clientName);
            return await ReadAsync(
                client,
                method,
                queryParams,
                profile.BodyReadTimeout,
                clientConfiguration.IsApim,
                checkStatus,
                cancellationToken).ConfigureAwait(false);
        }
        catch (MoexHttpException exception)
            when (checkStatus && exception is not MoexTimeoutException { TimeoutSource: "body_read" })
        {
            MoexLogMessages.RequestFailed(
                _logger,
                exception,
                clientConfiguration.Source,
                method,
                exception.ErrorCategory,
                (HttpStatusCode?)exception.StatusCode,
                (exception as MoexTimeoutException)?.TimeoutSource,
                exception.Message);
            throw;
        }
    }

    /// <summary>
    /// Общий календарный и MOEX механизм GET/чтения. Не освобождает переданный HttpClient;
    /// вызывающий код сохраняет его до завершения чтения. Returned RentedBuffer принадлежит
    /// вызывающему и должен быть освобождён им ровно один раз.
    /// </summary>
    /// <param name="client">Уже настроенный HttpClient; этот метод не меняет его настройки.</param>
    /// <param name="method">Относительный путь MOEX, с необязательным одним начальным слэшем.</param>
    /// <param name="queryParams">Дополнительные пары запроса; исходный словарь не изменяется.</param>
    /// <param name="bodyReadTimeout">Отдельный бюджет чтения тела после получения заголовков.</param>
    /// <param name="requiresApiKey">Если true, настроенный клиент обязан иметь непустой Bearer.</param>
    /// <param name="checkStatus">Если true, проверяется статус и тайм-ауты отправки переводятся в типизированные исключения; false сохраняет raw-поведение, но тайм-аут чтения тела классифицируется всегда.</param>
    /// <param name="cancellationToken">Отмена отправки и чтения тела.</param>
    public static async Task<RentedBuffer> ReadAsync(
        HttpClient client,
        string method,
        Dictionary<string, string>? queryParams,
        TimeSpan bodyReadTimeout,
        bool requiresApiKey,
        bool checkStatus,
        CancellationToken cancellationToken)
    {
        ArgumentNullException.ThrowIfNull(client);
        if (string.IsNullOrWhiteSpace(method))
            throw new ArgumentException("MOEX method must not be empty.", nameof(method));

        if (requiresApiKey)
        {
            AuthenticationHeaderValue? authorization = client.DefaultRequestHeaders.Authorization;
            if (authorization is null
                || !string.Equals(authorization.Scheme, "Bearer", StringComparison.OrdinalIgnoreCase)
                || string.IsNullOrWhiteSpace(authorization.Parameter))
            {
                throw new InvalidOperationException(
                    "MOEX API key is not configured. Set the APIM Bearer key before sending a request.");
            }
        }

        Uri requestUri = CreateSafeUri(client, method, queryParams);
        using HttpRequestMessage request = new(HttpMethod.Get, requestUri);
        HttpResponseMessage response;
        try
        {
            response = await client.SendAsync(
                request,
                HttpCompletionOption.ResponseHeadersRead,
                cancellationToken).ConfigureAwait(false);
        }
        catch (TaskCanceledException exception)
            when (checkStatus && !cancellationToken.IsCancellationRequested)
        {
            throw new MoexTimeoutException(
                $"MOEX request timeout for {method}", method, "http_client", exception);
        }
        catch (TimeoutRejectedException exception) when (checkStatus)
        {
            throw new MoexTimeoutException(
                $"MOEX attempt timeout for {method}", method, "polly_attempt", exception);
        }

        using (response)
        {
            if (checkStatus)
                HttpClientHelpers.EnsureSuccessOrThrow(response, method);

            return await RentedBuffer.RentFromResponseAsync(
                response,
                bodyReadTimeout,
                method,
                cancellationToken).ConfigureAwait(false);
        }
    }

    private static Uri CreateSafeUri(
        HttpClient client,
        string method,
        Dictionary<string, string>? queryParams)
    {
        Uri? baseAddress = client.BaseAddress;
        if (baseAddress is null
            || !baseAddress.IsAbsoluteUri
            || !string.Equals(baseAddress.Scheme, Uri.UriSchemeHttps, StringComparison.OrdinalIgnoreCase)
            || !baseAddress.AbsolutePath.EndsWith("/", StringComparison.Ordinal)
            || baseAddress.Query.Length > 0
            || baseAddress.Fragment.Length > 0
            || baseAddress.UserInfo.Length > 0)
        {
            throw new InvalidOperationException(
                "MOEX HttpClient must have an absolute HTTPS BaseAddress ending with '/'.");
        }

        if (method.Contains('\\') || method.Contains('#')
            || method.StartsWith("//", StringComparison.Ordinal))
        {
            throw new ArgumentException(
                "MOEX method must be a relative path inside the configured endpoint.",
                nameof(method));
        }

        string relativeMethod = method.StartsWith("/", StringComparison.Ordinal)
            ? method[1..]
            : method;
        if (relativeMethod.Length == 0 || relativeMethod[0] == '?'
            || Uri.TryCreate(relativeMethod, UriKind.Absolute, out _))
        {
            throw new ArgumentException(
                "MOEX method must be a non-empty relative path inside the configured endpoint.",
                nameof(method));
        }

        string requestTarget = relativeMethod;
        if (queryParams is { Count: > 0 })
        {
            foreach (KeyValuePair<string, string> parameter in queryParams)
            {
                requestTarget = QueryHelpers.AddQueryString(
                    requestTarget,
                    parameter.Key,
                    parameter.Value);
            }
        }

        if (!Uri.TryCreate(baseAddress, requestTarget, out Uri? requestUri)
            || requestUri is null
            || !string.Equals(requestUri.Scheme, baseAddress.Scheme, StringComparison.OrdinalIgnoreCase)
            || !string.Equals(requestUri.IdnHost, baseAddress.IdnHost, StringComparison.OrdinalIgnoreCase)
            || requestUri.Port != baseAddress.Port
            || requestUri.Fragment.Length > 0
            || requestUri.UserInfo.Length > 0
            || !baseAddress.IsBaseOf(requestUri))
        {
            throw new ArgumentException(
                "MOEX method resolves outside the configured HTTPS endpoint.",
                nameof(method));
        }

        return requestUri;
    }
}
