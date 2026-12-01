using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Options;
using System.Diagnostics.CodeAnalysis;
using ProjectTraiding.Moex.Clients;
using ProjectTraiding.Moex.Infrastructure;
using ProjectTraiding.Moex.Infrastructure.Telemetry;
using ProjectTraiding.Moex.HttpNew.Requests;
using ProjectTraiding.Moex.HttpNew.Options;
using ProjectTraiding.Moex.Series;
using ProjectTraiding.Moex.StorageBase.ClickHouse;
using ProjectTraiding.Moex.StorageBase.Postgres;
using System.Diagnostics;

namespace ProjectTraiding.Moex.Realtime.CurrentDay;

/// <summary>
/// Периодически получает последние публикации TradeStats, OBStats, OrderStats и FUTOI,
/// а Hi2 и MegaAlerts читает курсором по общему списку подписок. Каждый вид данных имеет
/// собственный срок запуска, а высокая отметка ряда предотвращает повторную запись данных.
/// </summary>
public sealed class AlgopackCurrentDayService : BackgroundService
{
    private static readonly TimeSpan TurnInterval = TimeSpan.FromSeconds(10);

    private readonly MoexReceiverInstrumentReader _instrumentReader;
    private readonly MoexPageReader _pageReader;
    private readonly ClickHouseInsertExecutor _executor;
    private readonly StreamCursorWriter _cursorWriter;
    private readonly FutoiSubjectReader _futoiSubjectReader;
    private readonly ILogger<AlgopackCurrentDayService> _logger;
    private readonly int _batchSize;
    private readonly MoexRealtimeSeriesOptions _hi2Options;
    private readonly TimeOnly _hi2DailyTime;
    private readonly TimeSpan _hi2RetryInterval;
    private readonly PeriodicKind[] _periodicKinds;
    private readonly Dictionary<Hi2InstrumentKey, long> _hi2LastAttempts = new();

    public AlgopackCurrentDayService(
        MoexReceiverInstrumentReader instrumentReader,
        MoexPageReader pageReader,
        ClickHouseInsertExecutor executor,
        StreamCursorWriter cursorWriter,
        FutoiSubjectReader futoiSubjectReader,
        int batchSize,
        IOptionsMonitor<MoexRealtimeSeriesOptions> options,
        ILogger<AlgopackCurrentDayService> logger)
    {
        _instrumentReader = instrumentReader;
        _pageReader = pageReader;
        _executor = executor;
        _cursorWriter = cursorWriter;
        _futoiSubjectReader = futoiSubjectReader;
        _batchSize = batchSize > 0 ? batchSize : throw new ArgumentOutOfRangeException(nameof(batchSize));
        _logger = logger;

        MoexRealtimeSeriesOptions hi2 = options.Get("hi2");
        _hi2Options = hi2;
        _hi2DailyTime = hi2.PublicationTimeMsk!.Value;
        _hi2RetryInterval = hi2.DataRetryInterval;
        _periodicKinds =
        [
            new PeriodicKind("tradestats", options.Get("tradestats")),
            new PeriodicKind("obstats", options.Get("obstats")),
            new PeriodicKind("orderstats", options.Get("orderstats")),
            new PeriodicKind("futoi", options.Get("futoi")),
            new PeriodicKind("mega_alerts", options.Get("mega_alerts")),
        ];
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        AlgopackCurrentDayLogMessages.Started(_logger, TurnInterval);

        try
        {
            while (!stoppingToken.IsCancellationRequested)
            {
                try
                {
                    await RunTurnAsync(stoppingToken);
                }
                catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
                {
                    break;
                }
                catch (Exception ex)
                {
                    AlgopackCurrentDayLogMessages.TurnFailed(_logger, ex);
                }

                try
                {
                    await Task.Delay(TurnInterval, stoppingToken);
                }
                catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
                {
                    break;
                }
            }
        }
        finally
        {
            AlgopackCurrentDayLogMessages.Stopped(_logger);
        }
    }

    private async Task RunTurnAsync(CancellationToken ct)
    {
        DateOnly today = MoexTime.Today;

        for (int i = 0; i < _periodicKinds.Length; i++)
        {
            PeriodicKind kind = _periodicKinds[i];
            long attemptTimestamp = Stopwatch.GetTimestamp();
            if (kind.HasAttempted
                && Stopwatch.GetElapsedTime(kind.LastAttemptTimestamp, attemptTimestamp) < kind.Interval)
            {
                continue;
            }

            kind.HasAttempted = true;
            kind.LastAttemptTimestamp = attemptTimestamp;

            try
            {
                await RunDataKindAsync(kind, today, ct);
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                throw;
            }
            catch (Exception ex)
            {
                AlgopackCurrentDayLogMessages.DataKindFailed(_logger, ex, kind.DataKind);
            }
        }

        try
        {
            await RunHi2Async(today, ct);
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            AlgopackCurrentDayLogMessages.DataKindFailed(_logger, ex, "hi2");
        }
    }

    private async Task RunDataKindAsync(PeriodicKind kind, DateOnly today, CancellationToken ct)
    {
        string dataKind = kind.DataKind;
        IReadOnlyList<ReceiverInstrument> instruments =
            await _instrumentReader.GetEnabledForDataKindAsync(dataKind, ct);

        if (dataKind == "futoi")
            instruments = await ResolveFutoiSubjectsAsync(instruments, ct);

        for (int i = 0; i < instruments.Count; i++)
        {
            ReceiverInstrument instrument = instruments[i];
            MoexSeriesSpec? spec = MoexSeriesRegistry.FindSpec(dataKind, instrument.Market);
            if (spec is null)
                continue;

            try
            {
                await ProcessInstrumentAsync(
                    spec, instrument.Secid, instrument.Market, today,
                    skipIfWrittenToday: false, kind.Options, ct);
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                throw;
            }
            catch (Exception ex)
            {
                AlgopackCurrentDayLogMessages.InstrumentFailed(
                    _logger, ex, dataKind, instrument.Secid, instrument.Market);
            }
        }
    }

    private async Task RunHi2Async(DateOnly today, CancellationToken ct)
    {
        DateTime moscowNow = MoexTime.Now;
        if (TimeOnly.FromDateTime(moscowNow) < _hi2DailyTime)
            return;

        IReadOnlyList<ReceiverInstrument> instruments =
            await _instrumentReader.GetEnabledForDataKindAsync("hi2", ct);

        for (int i = 0; i < instruments.Count; i++)
        {
            ReceiverInstrument instrument = instruments[i];
            MoexSeriesSpec? spec = MoexSeriesRegistry.FindSpec("hi2", instrument.Market);
            if (spec is null)
                continue;

            Hi2InstrumentKey key = new(instrument.Secid, instrument.Market);
            long attemptTimestamp = Stopwatch.GetTimestamp();
            if (_hi2LastAttempts.TryGetValue(key, out long lastAttempt)
                && Stopwatch.GetElapsedTime(lastAttempt, attemptTimestamp) < _hi2RetryInterval)
            {
                continue;
            }

            _hi2LastAttempts[key] = attemptTimestamp;

            try
            {
                await ProcessInstrumentAsync(
                    spec, instrument.Secid, instrument.Market, today,
                    skipIfWrittenToday: true, _hi2Options, ct);
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                throw;
            }
            catch (Exception ex)
            {
                AlgopackCurrentDayLogMessages.InstrumentFailed(
                    _logger, ex, "hi2", instrument.Secid, instrument.Market);
            }
        }
    }

    private async Task<IReadOnlyList<ReceiverInstrument>> ResolveFutoiSubjectsAsync(
        IReadOnlyList<ReceiverInstrument> instruments,
        CancellationToken ct)
    {
        List<string> contractSecids = new(instruments.Count);
        for (int i = 0; i < instruments.Count; i++)
        {
            ReceiverInstrument instrument = instruments[i];
            if (MoexSeriesRegistry.FindSpec("futoi", instrument.Market) is not null)
                contractSecids.Add(instrument.Secid);
        }

        Dictionary<string, string> resolved =
            await _futoiSubjectReader.ResolveAsync(contractSecids.ToArray(), ct);
        HashSet<string> uniqueSubjects = new(StringComparer.Ordinal);
        List<ReceiverInstrument> subjects = new(resolved.Count);

        for (int i = 0; i < contractSecids.Count; i++)
        {
            if (!resolved.TryGetValue(contractSecids[i], out string? subject)
                || !uniqueSubjects.Add(subject))
            {
                continue;
            }

            subjects.Add(new ReceiverInstrument(subject, MoexMarkets.Futures));
        }

        return subjects;
    }

    private async Task ProcessInstrumentAsync(
        MoexSeriesSpec spec,
        string secid,
        string market,
        DateOnly today,
        bool skipIfWrittenToday,
        MoexRealtimeSeriesOptions options,
        CancellationToken ct)
    {
        string boardId = MoexSeriesRegistry.GetBoardId(market);
        StreamCursorState? cursor = await _cursorWriter.TryGetAsync(
            secid, market, boardId, spec.DataKind, spec.CandleInterval, ct);

        DateTime? lastSourceTime = cursor?.LastSourceTime;
        if (skipIfWrittenToday
            && lastSourceTime is DateTime completedTime
            && DateOnly.FromDateTime(completedTime) == today)
        {
            return;
        }

        string telemetryDataKind = MoexDataKinds.FromTaskDataKind(spec.DataKind);
        MoexOperationTags operationTags = new(
            MoexLogSources.Algopack,
            MoexOperations.RealtimeAlgopackCurrentDayPoll,
            telemetryDataKind,
            market,
            MoexFlows.Realtime);
        StorageInsertContext insertContext = new(
            telemetryDataKind,
            market,
            MoexFlows.Realtime);
        bool latest = spec.DataKind is
            "tradestats" or "obstats" or "orderstats" or "futoi";
        PaginationKind pagination = latest
            ? PaginationKind.None
            : spec.Pagination;
        string method = MoexRequestBuilder.CreateSeriesMethod(spec, secid);
        IReadOnlyDictionary<string, string> query = latest
            ? MoexRequestBuilder.CreateLatestQuery(spec, today)
            : MoexRequestBuilder.CreateHistoryQuery(spec, today, today);

        using Activity? pollActivity =
            MoexTelemetry.ActivitySource.StartActivity("moex.realtime.instrument.poll");
        pollActivity?.SetTag(MoexTelemetryAttributes.DataKind, telemetryDataKind);
        pollActivity?.SetTag(MoexTelemetryAttributes.Market, market);
        pollActivity?.SetTag(MoexTelemetryAttributes.Secid, secid);

        try
        {
            if (spec.DataKind == "tradestats" && market == MoexMarkets.Stock)
            {
                StorageInsertContext candleInsertContext = new(
                    MoexDataKinds.Candles, market, MoexFlows.Realtime, 5);
                ProtobufBatchWriter<TradeStatsStockRow> statsWriter = new(
                    _executor, spec.Table, spec.Columns, insertContext);
                ProtobufBatchWriter<CandleRow> candleWriter = new(
                    _executor, MoexSeriesRegistry.TradeStatsCandleTable, CandleRow.InsertColumns,
                    candleInsertContext);
                await ProcessSeriesInstrumentAsync(
                    spec,
                    method,
                    query,
                    pagination,
                    secid,
                    market,
                    boardId,
                    lastSourceTime,
                    statsWriter,
                    candleWriter,
                    operationTags, options.InstrumentFetchTimeout,
                    ct);
            }
            else if (spec.DataKind == "tradestats" && market == MoexMarkets.Futures)
            {
                StorageInsertContext candleInsertContext = new(
                    MoexDataKinds.Candles, market, MoexFlows.Realtime, 5);
                ProtobufBatchWriter<TradeStatsFuturesRow> statsWriter = new(
                    _executor, spec.Table, spec.Columns, insertContext);
                ProtobufBatchWriter<CandleRow> candleWriter = new(
                    _executor, MoexSeriesRegistry.TradeStatsCandleTable, CandleRow.InsertColumns,
                    candleInsertContext);
                await ProcessSeriesInstrumentAsync(
                    spec,
                    method,
                    query,
                    pagination,
                    secid,
                    market,
                    boardId,
                    lastSourceTime,
                    statsWriter,
                    candleWriter,
                    operationTags, options.InstrumentFetchTimeout,
                    ct);
            }
            else
            {
                if (spec.DataKind == "obstats" && market == MoexMarkets.Stock)
                    await ProcessSeriesInstrumentAsync<ObStatsStockRow>(spec, method, query, pagination,
                        secid, market, boardId, lastSourceTime, new(_executor, spec.Table, spec.Columns, insertContext),
                        candleWriter: null, operationTags, options.InstrumentFetchTimeout, ct);
                else if (spec.DataKind == "obstats" && market == MoexMarkets.Futures)
                    await ProcessSeriesInstrumentAsync<ObStatsFuturesRow>(spec, method, query, pagination,
                        secid, market, boardId, lastSourceTime, new(_executor, spec.Table, spec.Columns, insertContext),
                        candleWriter: null, operationTags, options.InstrumentFetchTimeout, ct);
                else if (spec.DataKind == "orderstats" && market == MoexMarkets.Stock)
                    await ProcessSeriesInstrumentAsync<OrderStatsStockRow>(spec, method, query, pagination,
                        secid, market, boardId, lastSourceTime, new(_executor, spec.Table, spec.Columns, insertContext),
                        candleWriter: null, operationTags, options.InstrumentFetchTimeout, ct);
                else if (spec.DataKind == "futoi" && market == MoexMarkets.Futures)
                    await ProcessSeriesInstrumentAsync<FutoiRow>(spec, method, query, pagination,
                        secid, market, boardId, lastSourceTime, new(_executor, spec.Table, spec.Columns, insertContext),
                        candleWriter: null, operationTags, options.InstrumentFetchTimeout, ct);
                else if (spec.DataKind == "hi2" && market == MoexMarkets.Stock)
                    await ProcessSeriesInstrumentAsync<Hi2StockRow>(spec, method, query, pagination,
                        secid, market, boardId, lastSourceTime, new(_executor, spec.Table, spec.Columns, insertContext),
                        candleWriter: null, operationTags, options.InstrumentFetchTimeout, ct);
                else if (spec.DataKind == "hi2" && market == MoexMarkets.Futures)
                    await ProcessSeriesInstrumentAsync<Hi2FuturesRow>(spec, method, query, pagination,
                        secid, market, boardId, lastSourceTime, new(_executor, spec.Table, spec.Columns, insertContext),
                        candleWriter: null, operationTags, options.InstrumentFetchTimeout, ct);
                else if (spec.DataKind == "mega_alerts" && market == MoexMarkets.Stock)
                    await ProcessSeriesInstrumentAsync<MegaAlertsStockRow>(spec, method, query, pagination,
                        secid, market, boardId, lastSourceTime, new(_executor, spec.Table, spec.Columns, insertContext),
                        candleWriter: null, operationTags, options.InstrumentFetchTimeout, ct);
                else if (spec.DataKind == "mega_alerts" && market == MoexMarkets.Futures)
                    await ProcessSeriesInstrumentAsync<MegaAlertsFuturesRow>(spec, method, query, pagination,
                        secid, market, boardId, lastSourceTime, new(_executor, spec.Table, spec.Columns, insertContext),
                        candleWriter: null, operationTags, options.InstrumentFetchTimeout, ct);
                else
                    throw new InvalidOperationException(
                        $"Нет типизированного обработчика текущего дня {spec.DataKind}/{market}.");
            }

            MoexMetrics.RecordRealtimePoll(in operationTags, MoexOutcomes.Success);
            pollActivity?.SetStatus(ActivityStatusCode.Ok);
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            pollActivity?.SetStatus(ActivityStatusCode.Ok);
            MoexMetrics.RecordRealtimePoll(in operationTags, MoexOutcomes.Cancelled);
            throw;
        }
        catch (Exception ex)
        {
            pollActivity?.SetStatus(ActivityStatusCode.Error, ex.Message);
            MoexMetrics.RecordRealtimePoll(in operationTags, MoexOutcomes.Error);
            throw;
        }
    }

    private async Task ProcessSeriesInstrumentAsync<
        [DynamicallyAccessedMembers(DynamicallyAccessedMemberTypes.All)] TRow>(
        MoexSeriesSpec spec, string method, IReadOnlyDictionary<string, string> query,
        PaginationKind pagination, string secid, string market, string boardId,
        DateTime? lastSourceTime, ProtobufBatchWriter<TRow> writer,
        ProtobufBatchWriter<CandleRow>? candleWriter,
        MoexOperationTags operationTags, TimeSpan instrumentFetchTimeout, CancellationToken ct)
        where TRow : struct
    {
        MoexReadState state = new(_logger, operationTags, secid, lastSourceTime);
        Exception? fetchFailure = null;
        long rowsInsertedReported = 0;
        bool betweenPageFailure = false;

        async ValueTask AfterPage(CancellationToken token)
        {
            bool flushMain = writer.RowCount >= _batchSize;
            bool flushCandles = candleWriter is not null && candleWriter.RowCount >= _batchSize;
            if (!flushMain && !flushCandles)
                return;
            try
            {
                rowsInsertedReported += candleWriter is null
                    ? await writer.FlushAsync(token)
                    : await writer.FlushWithAsync(candleWriter, flushMain, flushCandles, token);
            }
            catch
            {
                betweenPageFailure = true;
                throw;
            }
        }

        try
        {
            await _pageReader.ReadPagesAsync(
                method, query, spec.RootKey, spec.InputColumns, pagination,
                dayRange: null, secid, operationTags, writer, candleWriter,
                lastSourceTime, ingestPriority: 0, state, AfterPage, ct, instrumentFetchTimeout);
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch (ProjectTraiding.Moex.Clients.Errors.MoexTimeoutException exception)
            when (!betweenPageFailure && exception.TimeoutSource == "instrument_fetch")
        {
            AlgopackCurrentDayLogMessages.InstrumentFetchTimedOut(
                _logger, secid, market, spec.DataKind, instrumentFetchTimeout);
            fetchFailure = exception;
        }
        catch (Exception exception) when (!betweenPageFailure)
        {
            fetchFailure = exception;
        }

        ct.ThrowIfCancellationRequested();
        try
        {
            rowsInsertedReported += candleWriter is null
                ? await writer.FlushAsync(ct)
                : await writer.FlushWithAsync(candleWriter, true, true, ct);
        }
        catch (Exception flushFailure) when (fetchFailure is not null && !ct.IsCancellationRequested)
        {
            throw new AggregateException(
                "Ошибка чтения ALGOPACK и последующая ошибка отправки уже разобранных строк.",
                fetchFailure, flushFailure);
        }
        ClickHouseWriterLogMessages.RangeWritten(_logger, secid, state.RowsRead, rowsInsertedReported);
        if (fetchFailure is null && state.SignificantSkippedRows == 0 && state.ReadErrorCount == 0
            && state.MaxAcceptedSourceTime is DateTime maxSourceTime)
        {
            await _cursorWriter.UpsertAsync(
                secid, market, boardId, spec.DataKind, spec.CandleInterval,
                maxSourceTime, lastTradeNo: null, ct);
        }
        if (fetchFailure is not null)
            System.Runtime.ExceptionServices.ExceptionDispatchInfo.Capture(fetchFailure).Throw();
        if (state.SignificantSkippedRows > 0 || state.ReadErrorCount > 0)
            throw new InvalidOperationException("Данные ALGOPACK обработаны частично.");
    }

    private sealed class PeriodicKind
    {
        public PeriodicKind(string dataKind, MoexRealtimeSeriesOptions options)
        {
            DataKind = dataKind;
            Options = options;
        }

        public string DataKind { get; }
        public MoexRealtimeSeriesOptions Options { get; }
        public TimeSpan Interval => Options.UpdateInterval!.Value;
        public bool HasAttempted { get; set; }
        public long LastAttemptTimestamp { get; set; }
    }

    private readonly record struct Hi2InstrumentKey(string Secid, string Market);

}

internal static partial class AlgopackCurrentDayLogMessages
{
    [LoggerMessage(
        EventId = 490,
        EventName = "MoexAlgopackCurrentDayStarted",
        Level = LogLevel.Information,
        Message = "MOEX ALGOPACK current-day service started: turnInterval={TurnInterval}.")]
    public static partial void Started(ILogger logger, TimeSpan turnInterval);

    [LoggerMessage(
        EventId = 491,
        EventName = "MoexAlgopackCurrentDayStopped",
        Level = LogLevel.Information,
        Message = "MOEX ALGOPACK current-day service stopped.")]
    public static partial void Stopped(ILogger logger);

    [LoggerMessage(
        EventId = 492,
        EventName = "MoexAlgopackCurrentDayTurnFailed",
        Level = LogLevel.Error,
        Message = "MOEX ALGOPACK current-day turn failed.")]
    public static partial void TurnFailed(ILogger logger, Exception exception);

    [LoggerMessage(
        EventId = 493,
        EventName = "MoexAlgopackCurrentDayDataKindFailed",
        Level = LogLevel.Warning,
        Message = "MOEX ALGOPACK current-day data kind failed: dataKind={DataKind}.")]
    public static partial void DataKindFailed(
        ILogger logger, Exception exception, string dataKind);

    [LoggerMessage(
        EventId = 494,
        EventName = "MoexAlgopackCurrentDayInstrumentFailed",
        Level = LogLevel.Warning,
        Message = "MOEX ALGOPACK current-day instrument failed: dataKind={DataKind}, secid={Secid}, market={Market}.")]
    public static partial void InstrumentFailed(
        ILogger logger,
        Exception exception,
        string dataKind,
        string secid,
        string market);

    [LoggerMessage(
        EventId = 495,
        EventName = "MoexAlgopackCurrentDayInstrumentFetchTimedOut",
        Level = LogLevel.Warning,
        Message = "MOEX ALGOPACK current-day fetch timed out: secid={Secid}, market={Market}, dataKind={DataKind}, timeout={Timeout}.")]
    public static partial void InstrumentFetchTimedOut(
        ILogger logger,
        string secid,
        string market,
        string dataKind,
        TimeSpan timeout);
}
