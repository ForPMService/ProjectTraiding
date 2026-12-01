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
    private readonly PeriodicKind[] _periodicKinds;
    private readonly Dictionary<InstrumentKey, (int Attempts, DateTime NextAttemptAt, bool Complete)> _hi2Attempts = new();
    private readonly HashSet<InstrumentKey> _hi2ActiveInstruments = new();
    private DateOnly _hi2AttemptDate;
    private DateTime _hi2SubscriptionsNextCheckAt;
    private readonly HashSet<InstrumentKey> _desiredInstruments = new();
    private readonly List<InstrumentKey> _removedAttempts = new();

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
                    await Task.Delay(GetDelayUntilNextPoll(), stoppingToken);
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
        for (int i = 0; i < _periodicKinds.Length; i++)
        {
            ct.ThrowIfCancellationRequested();
            PeriodicKind kind = _periodicKinds[i];
            DateTime now = MoexTime.Now;
            if (kind.NextPollAt == default)
                kind.NextPollAt = kind.DataKind == "mega_alerts"
                    ? now + kind.Options.RequestDelay
                    : NextPublicationPoll(now, kind.Options);
            bool initial = now >= kind.NextPollAt;
            if (initial)
            {
                // TradeStats строит свечу [sourceTime, sourceTime + 4:59].
                // У других периодических рядов доказан только строгий рост курсора.
                DateTime nextPoll = kind.DataKind == "mega_alerts"
                    ? kind.NextPollAt.AddTicks(((now - kind.NextPollAt).Ticks / kind.Interval.Ticks + 1) * kind.Interval.Ticks)
                    : NextPublicationPoll(now, kind.Options);
                kind.ExpectedSourceTime = kind.DataKind == "tradestats"
                    ? (nextPoll - kind.Interval - kind.Options.PublicationDelay - kind.Options.RequestDelay).AddMinutes(-5)
                    : null;
                kind.Attempts.Clear();
                kind.NextPollAt = nextPoll;
            }
            if (!initial && !HasDueAttempt(kind.Attempts, now))
                continue;
            try
            {
                await RunDataKindAsync(kind.DataKind, DateOnly.FromDateTime(now), kind.Options,
                    kind.Attempts, initial, kind.ExpectedSourceTime, ct);
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                throw;
            }
            catch (Exception ex)
            {
                kind.Attempts.Clear();
                AlgopackCurrentDayLogMessages.DataKindFailed(_logger, ex, kind.DataKind);
            }
        }

        try
        {
            DateTime now = MoexTime.Now;
            DateOnly today = DateOnly.FromDateTime(now);
            if (_hi2AttemptDate != today)
            {
                _hi2Attempts.Clear();
                _hi2ActiveInstruments.Clear();
                _hi2AttemptDate = today;
                _hi2SubscriptionsNextCheckAt = Hi2PublicationPoll(today);
            }
            if (now >= Hi2PublicationPoll(today)
                && (now >= _hi2SubscriptionsNextCheckAt || HasDueHi2Attempt(now)))
            {
                await RunDataKindAsync("hi2", today, _hi2Options, _hi2Attempts,
                    allowInitialRequests: true, expectedSourceTime: null, ct);
                _hi2SubscriptionsNextCheckAt = MoexTime.Now + TurnInterval;
            }
        }
        catch (OperationCanceledException) when (ct.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            CompleteAttempts(_hi2Attempts);
            _hi2SubscriptionsNextCheckAt = MoexTime.Now + TurnInterval;
            AlgopackCurrentDayLogMessages.DataKindFailed(_logger, ex, "hi2");
        }
    }

    private static DateTime NextPublicationPoll(DateTime now, MoexRealtimeSeriesOptions options)
    {
        TimeSpan interval = options.UpdateInterval!.Value;
        TimeSpan delay = options.PublicationDelay + options.RequestDelay;
        DateTime reference = now - delay;
        DateTime boundary = reference.Date.AddTicks(reference.TimeOfDay.Ticks / interval.Ticks * interval.Ticks);
        return boundary + interval + delay;
    }

    private DateTime Hi2PublicationPoll(DateOnly date)
        => date.ToDateTime(_hi2Options.PublicationTimeMsk!.Value)
            + _hi2Options.PublicationDelay + _hi2Options.RequestDelay;

    private static bool HasDueAttempt(
        Dictionary<InstrumentKey, (int Attempts, DateTime NextAttemptAt, bool Complete)> attempts, DateTime now)
    {
        foreach ((int _, DateTime due, bool complete) in attempts.Values)
            if (!complete && due <= now)
                return true;
        return false;
    }

    private bool HasDueHi2Attempt(DateTime now)
    {
        foreach ((InstrumentKey key, (int count, DateTime due, bool complete)) in _hi2Attempts)
            if (_hi2ActiveInstruments.Contains(key)
                && !complete && count <= _hi2Options.DataRetryCount && due <= now)
                return true;
        return false;
    }

    private TimeSpan GetDelayUntilNextPoll()
    {
        DateTime now = MoexTime.Now;
        DateTime next = now + TurnInterval; // Верхняя граница паузы для обновления подписок HI2.
        foreach (PeriodicKind kind in _periodicKinds)
        {
            if (kind.NextPollAt != default && kind.NextPollAt < next)
                next = kind.NextPollAt;
            foreach ((int _, DateTime due, bool complete) in kind.Attempts.Values)
                if (!complete && due < next)
                    next = due;
        }
        DateTime hi2Poll = Hi2PublicationPoll(DateOnly.FromDateTime(now));
        if (hi2Poll > now && hi2Poll < next)
            next = hi2Poll;
        if (_hi2SubscriptionsNextCheckAt > now && _hi2SubscriptionsNextCheckAt < next)
            next = _hi2SubscriptionsNextCheckAt;
        foreach ((InstrumentKey key, (int count, DateTime due, bool complete)) in _hi2Attempts)
            if (_hi2ActiveInstruments.Contains(key)
                && !complete && count <= _hi2Options.DataRetryCount && due < next)
                next = due;
        return next > now ? next - now : TimeSpan.Zero;
    }

    private void CompleteAttempts(
        Dictionary<InstrumentKey, (int Attempts, DateTime NextAttemptAt, bool Complete)> attempts)
    {
        _removedAttempts.Clear();
        foreach (InstrumentKey key in attempts.Keys)
            _removedAttempts.Add(key);
        foreach (InstrumentKey key in _removedAttempts)
        {
            (int count, DateTime due, bool _) = attempts[key];
            attempts[key] = (count, due, true);
        }
    }

    private async Task RunDataKindAsync(
        string dataKind, DateOnly today, MoexRealtimeSeriesOptions options,
        Dictionary<InstrumentKey, (int Attempts, DateTime NextAttemptAt, bool Complete)> attempts,
        bool allowInitialRequests, DateTime? expectedSourceTime, CancellationToken ct)
    {
        IReadOnlyList<ReceiverInstrument> instruments =
            await _instrumentReader.GetEnabledForDataKindAsync(dataKind, ct);
        if (dataKind == "futoi")
            instruments = await ResolveFutoiSubjectsAsync(instruments, ct);

        _desiredInstruments.Clear();
        if (dataKind == "hi2")
            _hi2ActiveInstruments.Clear();
        for (int i = 0; i < instruments.Count; i++)
        {
            InstrumentKey key = new(instruments[i].Secid, instruments[i].Market);
            _desiredInstruments.Add(key);
            if (dataKind == "hi2")
                _hi2ActiveInstruments.Add(key);
        }
        _removedAttempts.Clear();
        foreach (InstrumentKey key in attempts.Keys)
            if (!_desiredInstruments.Contains(key))
                _removedAttempts.Add(key);
        foreach (InstrumentKey key in _removedAttempts)
        {
            if (dataKind != "hi2")
                attempts.Remove(key);
        }

        for (int i = 0; i < instruments.Count; i++)
        {
            ct.ThrowIfCancellationRequested();
            ReceiverInstrument instrument = instruments[i];
            MoexSeriesSpec? spec = MoexSeriesRegistry.FindSpec(dataKind, instrument.Market);
            if (spec is null)
                continue;
            InstrumentKey key = new(instrument.Secid, instrument.Market);
            bool hasAttempt = attempts.TryGetValue(key, out (int Attempts, DateTime NextAttemptAt, bool Complete) attempt);
            if ((!hasAttempt && !allowInitialRequests)
                || (hasAttempt && (attempt.Complete || attempt.NextAttemptAt > MoexTime.Now)))
                continue;

            bool returned = false;
            bool complete = false;
            try
            {
                complete = await ProcessInstrumentAsync(
                    spec, instrument.Secid, instrument.Market, today,
                    skipIfWrittenToday: dataKind == "hi2", options, expectedSourceTime, ct);
                returned = true;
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
            int count = attempt.Attempts + 1;
            bool attemptsExhausted = returned && !complete && count > options.DataRetryCount;
            bool finished = !returned || complete || attemptsExhausted;
            attempts[key] = (count, MoexTime.Now + options.DataRetryInterval,
                finished);
            if (attemptsExhausted && dataKind != "mega_alerts")
                AlgopackCurrentDayLogMessages.ExpectedPublicationNotConfirmed(
                    _logger, dataKind, instrument.Secid, instrument.Market, today, count,
                    expectedSourceTime);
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

    private async Task<bool> ProcessInstrumentAsync(
        MoexSeriesSpec spec,
        string secid,
        string market,
        DateOnly today,
        bool skipIfWrittenToday,
        MoexRealtimeSeriesOptions options,
        DateTime? expectedSourceTime,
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
            return true;
        }
        if (expectedSourceTime is DateTime expected && lastSourceTime >= expected)
            return true;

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

        DateTime? confirmedSourceTime;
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
                confirmedSourceTime = await ProcessSeriesInstrumentAsync(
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
                confirmedSourceTime = await ProcessSeriesInstrumentAsync(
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
                    confirmedSourceTime = await ProcessSeriesInstrumentAsync<ObStatsStockRow>(spec, method, query, pagination,
                        secid, market, boardId, lastSourceTime, new(_executor, spec.Table, spec.Columns, insertContext),
                        candleWriter: null, operationTags, options.InstrumentFetchTimeout, ct);
                else if (spec.DataKind == "obstats" && market == MoexMarkets.Futures)
                    confirmedSourceTime = await ProcessSeriesInstrumentAsync<ObStatsFuturesRow>(spec, method, query, pagination,
                        secid, market, boardId, lastSourceTime, new(_executor, spec.Table, spec.Columns, insertContext),
                        candleWriter: null, operationTags, options.InstrumentFetchTimeout, ct);
                else if (spec.DataKind == "orderstats" && market == MoexMarkets.Stock)
                    confirmedSourceTime = await ProcessSeriesInstrumentAsync<OrderStatsStockRow>(spec, method, query, pagination,
                        secid, market, boardId, lastSourceTime, new(_executor, spec.Table, spec.Columns, insertContext),
                        candleWriter: null, operationTags, options.InstrumentFetchTimeout, ct);
                else if (spec.DataKind == "futoi" && market == MoexMarkets.Futures)
                    confirmedSourceTime = await ProcessSeriesInstrumentAsync<FutoiRow>(spec, method, query, pagination,
                        secid, market, boardId, lastSourceTime, new(_executor, spec.Table, spec.Columns, insertContext),
                        candleWriter: null, operationTags, options.InstrumentFetchTimeout, ct);
                else if (spec.DataKind == "hi2" && market == MoexMarkets.Stock)
                    confirmedSourceTime = await ProcessSeriesInstrumentAsync<Hi2StockRow>(spec, method, query, pagination,
                        secid, market, boardId, lastSourceTime, new(_executor, spec.Table, spec.Columns, insertContext),
                        candleWriter: null, operationTags, options.InstrumentFetchTimeout, ct);
                else if (spec.DataKind == "hi2" && market == MoexMarkets.Futures)
                    confirmedSourceTime = await ProcessSeriesInstrumentAsync<Hi2FuturesRow>(spec, method, query, pagination,
                        secid, market, boardId, lastSourceTime, new(_executor, spec.Table, spec.Columns, insertContext),
                        candleWriter: null, operationTags, options.InstrumentFetchTimeout, ct);
                else if (spec.DataKind == "mega_alerts" && market == MoexMarkets.Stock)
                    confirmedSourceTime = await ProcessSeriesInstrumentAsync<MegaAlertsStockRow>(spec, method, query, pagination,
                        secid, market, boardId, lastSourceTime, new(_executor, spec.Table, spec.Columns, insertContext),
                        candleWriter: null, operationTags, options.InstrumentFetchTimeout, ct);
                else if (spec.DataKind == "mega_alerts" && market == MoexMarkets.Futures)
                    confirmedSourceTime = await ProcessSeriesInstrumentAsync<MegaAlertsFuturesRow>(spec, method, query, pagination,
                        secid, market, boardId, lastSourceTime, new(_executor, spec.Table, spec.Columns, insertContext),
                        candleWriter: null, operationTags, options.InstrumentFetchTimeout, ct);
                else
                    throw new InvalidOperationException(
                        $"Нет типизированного обработчика текущего дня {spec.DataKind}/{market}.");
            }

            MoexMetrics.RecordRealtimePoll(in operationTags, MoexOutcomes.Success);
            pollActivity?.SetStatus(ActivityStatusCode.Ok);
            return confirmedSourceTime is DateTime time
                && (expectedSourceTime is DateTime expectedTime ? time >= expectedTime
                    : spec.DataKind != "hi2" || DateOnly.FromDateTime(time) == today);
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

    private async Task<DateTime?> ProcessSeriesInstrumentAsync<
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
        return state.MaxAcceptedSourceTime;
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
        public DateTime NextPollAt { get; set; }
        public DateTime? ExpectedSourceTime { get; set; }
        public Dictionary<InstrumentKey, (int Attempts, DateTime NextAttemptAt, bool Complete)> Attempts { get; } = new();
    }

    private readonly record struct InstrumentKey(string Secid, string Market);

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

    [LoggerMessage(
        EventId = 496,
        EventName = "MoexAlgopackCurrentDayExpectedPublicationNotConfirmed",
        Level = LogLevel.Warning,
        Message = "MOEX ALGOPACK expected data not confirmed after attempts exhausted: dataKind={DataKind}, secid={Secid}, market={Market}, date={Date}, attempts={Attempts}, expectedSourceTime={ExpectedSourceTime}.")]
    public static partial void ExpectedPublicationNotConfirmed(
        ILogger logger,
        string dataKind,
        string secid,
        string market,
        DateOnly date,
        int attempts,
        DateTime? expectedSourceTime);
}
