using ProjectTraiding.Moex.Clients;
using ProjectTraiding.Moex.Clients.Errors;
using ProjectTraiding.Moex.Infrastructure.Telemetry;
using System;
using System.Diagnostics;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;

namespace ProjectTraiding.Moex.HttpNew.Clients;

/// <summary>
/// Берёт один жетон общего приоритетного диспетчера перед каждой допущенной HTTP-попыткой.
/// Устойчивость расположена снаружи, поэтому каждый её повтор проходит обработчик отдельно.
/// </summary>
internal sealed class MoexRateLimitHandler : DelegatingHandler
{
    private const double QueuedThresholdMs = 50;

    private readonly MoexPriorityRateLimiter _limiter;
    private readonly TimeSpan _rateLimitAcquireTimeout;
    private readonly ILogger<MoexRateLimitHandler> _logger;
    private readonly string _source;
    private readonly string _flow;

    /// <summary>
    /// Flow и бюджет ожидания принадлежат регистрации именованного клиента, а не запросу.
    /// </summary>
    internal MoexRateLimitHandler(
        MoexPriorityRateLimiter limiter,
        TimeSpan rateLimitAcquireTimeout,
        ILogger<MoexRateLimitHandler> logger,
        string source,
        string flow)
    {
        _limiter = limiter;
        _rateLimitAcquireTimeout = rateLimitAcquireTimeout;
        _logger = logger;
        _source = source;
        _flow = flow;
    }

    protected override async Task<HttpResponseMessage> SendAsync(
        HttpRequestMessage request,
        CancellationToken cancellationToken)
    {
        string endpoint = request.RequestUri?.PathAndQuery ?? "unknown";
        long waitStart = Stopwatch.GetTimestamp();

        // Быстрый и асинхронный пути входят в существующий диспетчер: он атомарно
        // проверяет ожидающий Realtime до выдачи History-жетона.
        bool acquired = !cancellationToken.IsCancellationRequested
            && _limiter.AttemptAcquire(_flow);

        if (!acquired)
        {
            using CancellationTokenSource timeoutCts =
                CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
            timeoutCts.CancelAfter(_rateLimitAcquireTimeout);

            try
            {
                acquired = await _limiter.AcquireAsync(_flow, timeoutCts.Token)
                    .ConfigureAwait(false);
            }
            catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
            {
                TimeSpan waitTime = Stopwatch.GetElapsedTime(waitStart);
                throw Reject(endpoint, "acquire_timeout", waitTime);
            }
        }

        // Отмена вызывающим кодом проходит дальше как отмена, а не как отказ лимитера.
        double waitMs = Stopwatch.GetElapsedTime(waitStart).TotalMilliseconds;
        if (!acquired)
        {
            throw Reject(endpoint, "queue_full", null);
        }

        MoexLogMessages.RateLimitAcquired(_logger, endpoint, waitMs);
        MoexMetrics.RateLimitWaitDuration.Record(
            waitMs,
            new KeyValuePair<string, object?>(MoexTelemetryAttributes.Source, _source));

        if (waitMs > QueuedThresholdMs)
        {
            MoexLogMessages.RateLimitQueued(_logger, endpoint, waitMs);
            MoexMetrics.RateLimitQueued.Add(
                1,
                new KeyValuePair<string, object?>(MoexTelemetryAttributes.Source, _source));
        }

        return await base.SendAsync(request, cancellationToken).ConfigureAwait(false);
    }

    private MoexRateLimitRejectedException Reject(
        string endpoint, string reason, TimeSpan? waitTime)
    {
        MoexMetrics.RateLimitRejected.Add(
            1,
            new KeyValuePair<string, object?>(MoexTelemetryAttributes.Source, _source),
            new KeyValuePair<string, object?>("reason", reason));
        MoexLogMessages.RateLimitRejected(
            _logger, _source, endpoint, reason, waitTime?.TotalMilliseconds ?? 0);
        return new MoexRateLimitRejectedException(endpoint, reason, waitTime);
    }
}
