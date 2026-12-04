using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Http.Resilience;
using Microsoft.Extensions.Options;
using Polly.Timeout;
using ProjectTraiding.Moex.Options;
using ProjectTraiding.Moex.Infrastructure.Telemetry;
using System;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Net.Security;
using System.Security.Cryptography.X509Certificates;
using System.Threading.RateLimiting;

namespace ProjectTraiding.Moex.Clients;

/// <summary>
/// Регистрирует именованные HTTP-конвейеры и единый бюджет запросов всех клиентов проекта Moex.
/// </summary>
public static class MoexHttpClientRegistration
{
    /// <summary>
    /// Добавляет четыре именованных клиента, один общий бюджет попыток и один
    /// приоритетный диспетчер MOEX. Options регистрируются здесь один раз.
    /// </summary>
    public static IServiceCollection AddMoexHttpClients(
        this IServiceCollection services,
        IConfiguration configuration)
    {
        MoexMetrics.EnsureInitialized();
        services.AddMoexOptions(configuration);

        // Единственные bucket и диспетчер принадлежат DI. Диагностические запросы
        // используют тот же диспетчер без отдельного бюджета или алиаса.
        services.AddSingleton<TokenBucketRateLimiter>(
            static sp =>
            {
                MoexHttpLimitsOptions limits =
                    sp.GetRequiredService<IOptions<MoexHttpLimitsOptions>>().Value;
                return new TokenBucketRateLimiter(new TokenBucketRateLimiterOptions
                {
                    TokenLimit = limits.MaxRequestsPerSecond,
                    TokensPerPeriod = limits.MaxRequestsPerSecond,
                    ReplenishmentPeriod = TimeSpan.FromSeconds(1),
                    AutoReplenishment = true,
                    QueueProcessingOrder = QueueProcessingOrder.OldestFirst,
                    QueueLimit = 1,
                });
            });

        services.AddSingleton<MoexPriorityRateLimiter>(
            static sp => new MoexPriorityRateLimiter(
                sp.GetRequiredService<TokenBucketRateLimiter>(),
                sp.GetRequiredService<IOptions<MoexHttpLimitsOptions>>().Value.RateLimitQueueLimit));

        // Фабрика singleton лениво загружает доверие только при первой сборке APIM-
        // обработчика; ISS использует системное хранилище и этот сервис не разрешает.
        services.AddSingleton<MoexCertificateTrust>(sp =>
        {
            MoexHttpEndpointsOptions endpoints =
                sp.GetRequiredService<IOptions<MoexHttpEndpointsOptions>>().Value;
            string certificatesDirectory =
                System.IO.Path.Combine(AppContext.BaseDirectory, endpoints.CertificatesDirectory);
            return new MoexCertificateTrust(
                certificatesDirectory,
                endpoints.CertificateRevocationPolicy);
        });

        services.AddKeyedSingleton<HttpMessageInvoker>(
            "MoexWebSocket",
            static (sp, _) =>
            {
                MoexCertificateTrust trust =
                    sp.GetRequiredService<MoexCertificateTrust>();

                SocketsHttpHandler handler = new()
                {
                    SslOptions = new SslClientAuthenticationOptions
                    {
                        CertificateChainPolicy = trust.CreateChainPolicy(),
                    },
                };

                return new HttpMessageInvoker(handler, disposeHandler: true);
            });

        services.AddSingleton<MoexHttpClient>();

        RegisterClient(services, MoexHttpClientNames.History);
        RegisterClient(services, MoexHttpClientNames.Realtime);
        RegisterClient(services, MoexHttpClientNames.CatalogIss);
        RegisterClient(services, MoexHttpClientNames.CatalogApim);

        return services;
    }

    /// <summary>
    /// Устанавливает общий адрес и Bearer для именованного или календарного HttpClient.
    /// Пустой ключ оставляет публичный ISS доступным и не попадает в URI или журнал.
    /// </summary>
    public static void ConfigureEndpoint(HttpClient client, string baseUrl, string? algKey)
    {
        ArgumentNullException.ThrowIfNull(client);
        client.BaseAddress = EnsureTrailingSlash(baseUrl);
        client.Timeout = Timeout.InfiniteTimeSpan;
        client.DefaultRequestHeaders.Authorization = string.IsNullOrWhiteSpace(algKey)
            ? null
            : new AuthenticationHeaderValue("Bearer", algKey);
    }

    /// <summary>
    /// Общий порядок каждого независимого пула: HttpClient, сокет, стандартная
    /// устойчивость, ограничитель попыток и существующий HTTP-журналировщик.
    /// </summary>
    private static void RegisterClient(
        IServiceCollection services,
        string clientName)
    {
        (string Profile, bool IsApim, string Flow, string Source) clientConfiguration =
            MoexHttpClientNames.GetConfiguration(clientName);

        IHttpClientBuilder builder = services.AddHttpClient(clientName)
            .ConfigureHttpClient((sp, client) =>
            {
                MoexHttpEndpointsOptions endpoints =
                    sp.GetRequiredService<IOptions<MoexHttpEndpointsOptions>>().Value;
                string baseUrl = clientConfiguration.IsApim
                    ? endpoints.ApimBaseUrl
                    : endpoints.IssBaseUrl;
                ConfigureEndpoint(
                    client,
                    baseUrl,
                    clientConfiguration.IsApim ? endpoints.AlgKey : null);
            })
            .ConfigurePrimaryHttpMessageHandler(sp =>
            {
                MoexHttpProfileOptions profile = sp
                    .GetRequiredService<IOptionsMonitor<MoexHttpProfileOptions>>()
                    .Get(clientConfiguration.Profile);
                SocketsHttpHandler handler = new()
                {
                    AutomaticDecompression = DecompressionMethods.All,
                    PooledConnectionLifetime = TimeSpan.FromMinutes(10),
                    PooledConnectionIdleTimeout = TimeSpan.FromMinutes(2),
                    MaxConnectionsPerServer = profile.MaxConnectionsPerServer,
                };

                if (clientConfiguration.IsApim)
                {
                    MoexCertificateTrust trust =
                        sp.GetRequiredService<MoexCertificateTrust>();
                    handler.SslOptions = new SslClientAuthenticationOptions
                    {
                        CertificateChainPolicy = trust.CreateChainPolicy(),
                    };
                }

                return handler;
            })
            // Ротацией сокетов владеет PooledConnectionLifetime; фабрика не ротирует
            // поверх неё отдельный handler каждые две минуты.
            .SetHandlerLifetime(Timeout.InfiniteTimeSpan);

        builder.AddStandardResilienceHandler().Configure((options, sp) =>
            ConfigureStandardResilience(
                options,
                sp,
                clientConfiguration.Profile,
                clientName,
                clientConfiguration.Source));

        // Обработчики добавлены отдельными вызовами после resilience: повтор снова
        // проходит общий лимитер и получает один жетон; журналируется допущенная попытка.
        builder.AddHttpMessageHandler(sp => new MoexRateLimitHandler(
            sp.GetRequiredService<MoexPriorityRateLimiter>(),
            sp.GetRequiredService<IOptionsMonitor<MoexHttpProfileOptions>>()
                .Get(clientConfiguration.Profile).RateLimitAcquireTimeout,
            sp.GetRequiredService<ILogger<MoexRateLimitHandler>>(),
            clientConfiguration.Source,
            clientConfiguration.Flow));

        builder.AddHttpMessageHandler(sp => new MoexHttpLoggingHandler(
            sp.GetRequiredService<ILogger<MoexHttpLoggingHandler>>(),
            clientConfiguration.Source));
    }

    /// <summary>
    /// Настраивает штатный Polly pipeline по Options данного профиля. Стандартные
    /// предикаты повторов и circuit breaker остаются без собственной реализации.
    /// </summary>
    private static void ConfigureStandardResilience(
        HttpStandardResilienceOptions options,
        IServiceProvider serviceProvider,
        string profileName,
        string clientName,
        string source)
    {
        MoexHttpProfileOptions profile = serviceProvider
            .GetRequiredService<IOptionsMonitor<MoexHttpProfileOptions>>()
            .Get(profileName);

        // Это ограничение параллельности штатного pipeline, а частоту всех клиентов
        // отдельно ограничивает общий MoexPriorityRateLimiter ниже повторов.
        options.RateLimiter.DefaultRateLimiterOptions = new ConcurrencyLimiterOptions
        {
            PermitLimit = 1_000,
            QueueLimit = 0,
            QueueProcessingOrder = QueueProcessingOrder.OldestFirst,
        };

        options.TotalRequestTimeout.Timeout = profile.TotalRequestTimeout;
        options.AttemptTimeout.Timeout = profile.AttemptTimeout;
        TimeSpan attemptPlusMargin = profile.AttemptTimeout + TimeSpan.FromMinutes(3);
        TimeSpan twiceAttempt = profile.AttemptTimeout + profile.AttemptTimeout;
        options.CircuitBreaker.SamplingDuration =
            attemptPlusMargin >= twiceAttempt ? attemptPlusMargin : twiceAttempt;
        options.Retry.MaxRetryAttempts = profile.MaxRetryAttempts;

        options.Retry.DelayGenerator = args =>
        {
            if (args.Outcome.Result is HttpResponseMessage
                { StatusCode: HttpStatusCode.TooManyRequests } response)
            {
                return ValueTask.FromResult(
                    HttpClientHelpers.GetRetryAfterForPolly(
                        response,
                        profile.RetryAfterMaxDelay));
            }

            return ValueTask.FromResult<TimeSpan?>(null);
        };

        ILogger retryLogger = serviceProvider.GetRequiredService<ILoggerFactory>()
            .CreateLogger($"{typeof(MoexHttpClientRegistration).FullName}.{clientName}.Retry");
        options.Retry.OnRetry = args => OnRetryHandler(
            args,
            retryLogger,
            source,
            profile.MaxRetryAttempts);
    }

    /// <summary>Нормализует BaseAddress, не теряя путь /iss.</summary>
    private static Uri EnsureTrailingSlash(string value)
    {
        Uri address = new(value, UriKind.Absolute);
        if (address.AbsolutePath.EndsWith("/", StringComparison.Ordinal))
            return address;

        UriBuilder builder = new(address)
        {
            Path = address.AbsolutePath + "/",
        };
        return builder.Uri;
    }

    /// <summary>Пишет штатную телеметрию повторной попытки.</summary>
    private static ValueTask OnRetryHandler(
        Polly.Retry.OnRetryArguments<HttpResponseMessage> args,
        ILogger logger,
        string source,
        int maxRetryAttempts)
    {
        HttpStatusCode? statusCode = args.Outcome.Result?.StatusCode;
        string endpoint = args.Outcome.Result?.RequestMessage?.RequestUri?.PathAndQuery
            ?? "unknown";
        int? status = (int?)statusCode;

        string errorType = status switch
        {
            null when args.Outcome.Exception is TimeoutRejectedException => MoexErrorTypes.Timeout,
            null when args.Outcome.Exception is TaskCanceledException => MoexErrorTypes.Timeout,
            null when args.Outcome.Exception is HttpRequestException => MoexErrorTypes.TransportError,
            null => MoexErrorTypes.Unknown,
            _ => HttpClientHelpers.ClassifyStatus(status.Value),
        };

        MoexLogMessages.RetryAttempt(
            logger,
            source,
            endpoint,
            args.AttemptNumber + 1,
            maxRetryAttempts,
            errorType,
            args.RetryDelay,
            statusCode);

        MoexMetrics.HttpRetries.Add(
            1,
            new KeyValuePair<string, object?>(MoexTelemetryAttributes.Source, source),
            new KeyValuePair<string, object?>(MoexTelemetryAttributes.ErrorType, errorType));

        return default;
    }
}
