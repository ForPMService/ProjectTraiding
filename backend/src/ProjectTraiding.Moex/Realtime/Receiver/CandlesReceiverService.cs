using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using ProjectTraiding.Moex.Clients;
using ProjectTraiding.Moex.Infrastructure.Telemetry;
using ProjectTraiding.Moex.Infrastructure;
using ProjectTraiding.Moex.HttpNew.Requests;
using ProjectTraiding.Moex.DataFormats;
using ProjectTraiding.Moex.Clients.Errors;
using ProjectTraiding.Moex.Options;
using ProjectTraiding.Moex.Parsing.Errors;
using ProjectTraiding.Moex.Series;
using ProjectTraiding.Moex.StorageBase.ClickHouse;
using ProjectTraiding.Moex.StorageBase.Postgres;
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;

namespace ProjectTraiding.Moex.Realtime.Receiver
{
    /// <summary>
    /// Периодический приём свечей четырёх интервалов по всем подписанным инструментам.
    /// Свечи пишутся с приоритетом приёма 0 (историческая загрузка перекрывает их при слиянии);
    /// Формирующиеся периоды записываются повторно по мере обновления источника. Курсора у свечей
    /// в базе нет, поэтому более старые строки отсекает отдельная граница для каждого интервала.
    /// Желаемый список подписок сверяется на каждом обороте: снятые инструменты исключаются
    /// из опроса немедленно, без перезапуска процесса —
    /// так же, как у сделок и стакана.
    /// </summary>
    public sealed class CandlesReceiverService : RealtimeReceiverServiceBase<CandleInstrumentState>
    {
        protected override string DataKind => "candles";

        protected override TimeSpan StalePollThreshold => _stalePollThreshold;

        private static readonly int[] CandleIntervals = [1, 10, 60, 24];

        // Формат строки приёма задан CandleRow и проверенной схемой moex_candles_*.
        private readonly IServiceScopeFactory _scopeFactory;
        private readonly ILogger<CandlesReceiverService> _logger;
        private readonly TimeSpan _instrumentFetchTimeout;
        private readonly TimeSpan _stalePollThreshold;
        private readonly int _batchSize;
        private bool _initialized;

        public CandlesReceiverService(
            IServiceScopeFactory scopeFactory,
            ILogger<CandlesReceiverService> logger,
            TimeSpan pollInterval,
            TimeSpan instrumentFetchTimeout,
            TimeSpan stalePollThreshold,
            int batchSize)
            : base(pollInterval)
        {
            _scopeFactory = scopeFactory;
            _logger = logger;
            _instrumentFetchTimeout = instrumentFetchTimeout;
            _stalePollThreshold = stalePollThreshold;
            _batchSize = batchSize > 0
                ? batchSize
                : throw new ArgumentOutOfRangeException(nameof(batchSize));

        }

        protected override void LogStarted(TimeSpan pollInterval)
            => MoexRealtimeReceiverLogMessages.CandlesStarted(_logger, pollInterval);

        protected override void LogTurnFailed(Exception exception)
            => MoexRealtimeReceiverLogMessages.CandlesTurnFailed(_logger, exception);

        protected override void LogStopped()
            => MoexRealtimeReceiverLogMessages.CandlesStopped(_logger);

        protected override TimeSpan GetDelayAfterTurn(TimeSpan turnElapsed, TimeSpan pollInterval)
        {
            if (turnElapsed > pollInterval)
            {
                MoexRealtimeReceiverLogMessages.CandlesTurnOverrun(
                    _logger, turnElapsed, pollInterval);
                return TimeSpan.Zero;
            }

            return pollInterval - turnElapsed;
        }

        protected override async Task RunTurnAsync(CancellationToken ct)
        {
            try
            {
                await using AsyncServiceScope scope = _scopeFactory.CreateAsyncScope();

                MoexReceiverInstrumentReader reader =
                    scope.ServiceProvider.GetRequiredService<MoexReceiverInstrumentReader>();

                IReadOnlyList<ReceiverInstrument> instruments =
                    await reader.GetEnabledForDataKindAsync(DataKind, ct);

                if (!_initialized)
                {
                    if (instruments.Count == 0)
                        MoexRealtimeReceiverLogMessages.CandlesSubscriptionsEmpty(_logger);

                    await PrepareInitialInstrumentsAsync(
                        scope.ServiceProvider, instruments, ct);
                    _initialized = true;
                }
                else
                {
                    await ReconcileStatesAsync(
                        scope.ServiceProvider, instruments, ct);
                }

                MoexPageReader pageReader =
                    scope.ServiceProvider.GetRequiredService<MoexPageReader>();
                ClickHouseInsertExecutor executor =
                    scope.ServiceProvider.GetRequiredService<ClickHouseInsertExecutor>();
                foreach (KeyValuePair<string, CandleInstrumentState> pair in States)
                {
                    try
                    {
                        await PollInstrumentAsync(
                            pair.Key, pair.Value, pageReader, executor,
                            ct);
                    }
                    catch (OperationCanceledException) when (ct.IsCancellationRequested)
                    {
                        throw;
                    }
                    catch (Exception ex)
                    {
                        MoexRealtimeReceiverLogMessages.CandlesInstrumentPollFailed(
                            _logger, ex, pair.Key, pair.Value.Market);
                    }
                }
            }
            finally
            {
                // Агрегат публикуется после любого исхода оборота. Иначе при отказе
                // чтения подписок или согласования состояний числа активных и отставших
                // инструментов застынут на прежних значениях, а разрезы снятых подписок
                // не удалятся — до следующего полностью успешного оборота.
                try
                {
                    PublishTelemetrySnapshots();
                }
                catch
                {
                    // Сбой публикации телеметрии не меняет исход оборота.
                }
            }
        }

        protected override Task OpenStateAsync(
            IServiceProvider services,
            ReceiverInstrument instrument,
            string boardId,
            CancellationToken ct)
        {
            States.Add(
                instrument.Secid,
                new CandleInstrumentState(
                    instrument.Market, boardId));
            MoexRealtimeReceiverLogMessages.CandlesInstrumentPrepared(
                _logger, instrument.Secid, instrument.Market);
            return Task.CompletedTask;
        }

        private async Task PollInstrumentAsync(
            string secid,
            CandleInstrumentState state,
            MoexPageReader pageReader,
            ClickHouseInsertExecutor executor,
            CancellationToken commitCt)
        {
            foreach (int interval in CandleIntervals)
            {
                try
                {
                    await PollIntervalAsync(
                        secid, state, pageReader, executor, interval,
                        commitCt);
                }
                catch (OperationCanceledException) when (commitCt.IsCancellationRequested)
                {
                    throw;
                }
                catch (Exception ex)
                {
                    MoexRealtimeReceiverLogMessages.CandlesIntervalPollFailed(
                        _logger, ex, secid, state.Market, interval);
                }
            }

        }

        private async Task PollIntervalAsync(
            string secid,
            CandleInstrumentState state,
            MoexPageReader pageReader,
            ClickHouseInsertExecutor executor,
            int interval,
            CancellationToken commitCt)
        {
            DateTime now = MoexTime.Now;
            bool hasLastBegin = state.LastBeginByInterval.TryGetValue(
                interval, out DateTime lastBegin);
            DateTime? lastBeginForWindow = hasLastBegin ? lastBegin : null;
            DateTime from = RequestWindowStart(interval, now, lastBeginForWindow);
            Dictionary<string, string> queryParams =
                MoexRequestBuilder.CreateRealtimeCandlesQuery(from, now, interval);
            MoexOperationTags operationTags = new MoexOperationTags(
                MoexLogSources.RealtimeRest,
                MoexOperations.RealtimeCandlesPoll,
                MoexDataKinds.Candles,
                state.Market,
                MoexFlows.Realtime);
            StorageInsertContext insertContext = new StorageInsertContext(
                operationTags.DataKind,
                operationTags.Market,
                MoexFlows.Realtime,
                CandleInterval: interval);
            ProtobufBatchWriter<CandleRow> writer = new(
                executor,
                MoexSeriesRegistry.CandleTableFor(interval),
                CandleRow.InsertColumns,
                insertContext);

            MoexReadState readState = new(_logger, operationTags, secid, lastBeginForWindow, interval, now);
            long rowsInserted = 0;
            DateTime? pendingMaxBegin = null;

            async ValueTask FlushBatch(CancellationToken token)
            {
                int expectedRows = writer.RowCount;
                long insertedRows = await writer.FlushAsync(token);
                if (insertedRows != expectedRows)
                    throw new InvalidOperationException("Пачка свечей не записана полностью.");
                state.RowsTotal += insertedRows;
                rowsInserted += insertedRows;
                UpdateConfirmedTime(state, interval, pendingMaxBegin);
                pendingMaxBegin = null;
            }

            async ValueTask AfterPage(CancellationToken token)
            {
                pendingMaxBegin = readState.MaxAcceptedSourceTime;
                if (writer.RowCount >= _batchSize)
                    await FlushBatch(token);
            }

            using Activity? pollActivity =
                MoexTelemetry.ActivitySource.StartActivity("moex.realtime.instrument.poll");
            pollActivity?.SetTag(MoexTelemetryAttributes.DataKind, operationTags.DataKind);
            pollActivity?.SetTag(MoexTelemetryAttributes.Market, operationTags.Market);
            pollActivity?.SetTag(MoexTelemetryAttributes.Secid, secid);
            pollActivity?.SetTag(MoexTelemetryAttributes.CandleInterval, interval);
            try
            {
                string method = MoexRequestBuilder.CreateMarketMethod(state.Market, secid, "candles");
                await pageReader.ReadPagesAsync(
                    method, queryParams, "candles", MoexColumnSets.Candles, PaginationKind.FixedPage,
                    dayRange: null, secid, operationTags, writer, candleWriter: null,
                    lastBeginForWindow, ingestPriority: 0, readState,
                    beforeRequest: null, afterPage: AfterPage, commitCt, _instrumentFetchTimeout);
                if (writer.RowCount > 0)
                    await FlushBatch(commitCt);
                if (readState.RowsSkipped > 0)
                    throw new InvalidOperationException("Окно свечей обработано частично.");
                if (rowsInserted > 0 && readState.MaxAcceptedSourceTime is DateTime confirmedBegin)
                    state.LastBeginByInterval[interval] = confirmedBegin;
                DateTimeOffset pollSucceededAt = DateTimeOffset.UtcNow;
                state.LastSuccessfulPollByInterval[interval] = pollSucceededAt;
                state.LastSuccessfulPollTime = pollSucceededAt;
                MoexMetrics.RecordRealtimePoll(in operationTags, MoexOutcomes.Success, interval);
                pollActivity?.SetStatus(ActivityStatusCode.Ok);
            }
            catch (OperationCanceledException) when (commitCt.IsCancellationRequested)
            {
                pollActivity?.SetStatus(ActivityStatusCode.Ok);
                MoexMetrics.RecordRealtimePoll(in operationTags, MoexOutcomes.Cancelled, interval);
                throw;
            }
            catch (MoexTimeoutException exception) when (exception.TimeoutSource == "instrument_fetch")
            {
                MoexRealtimeReceiverLogMessages.CandlesInstrumentFetchTimedOut(
                    _logger, secid, state.Market, interval, _instrumentFetchTimeout);
                pollActivity?.SetStatus(ActivityStatusCode.Error);
                MoexMetrics.RecordRealtimePoll(in operationTags, MoexOutcomes.Error, interval);
            }
            catch (Exception exception)
            {
                pollActivity?.SetStatus(ActivityStatusCode.Error, exception.Message);
                MoexMetrics.RecordRealtimePoll(in operationTags, MoexOutcomes.Error, interval);
                throw;
            }
        }

        private static void UpdateConfirmedTime(
            CandleInstrumentState state,
            int interval,
            DateTime? confirmedBegin)
        {
            if (confirmedBegin is not DateTime begin)
                return;

            DateTimeOffset confirmedTime = MoexTime.ToDateTimeOffset(begin);
            state.LastConfirmedMarketTimeByInterval[interval] = confirmedTime;
            if (state.LastConfirmedMarketTime is null ||
                confirmedTime > state.LastConfirmedMarketTime.Value)
            {
                state.LastConfirmedMarketTime = confirmedTime;
            }
        }

        private static DateTime RequestWindowStart(int interval, DateTime now, DateTime? lastBegin)
        {
            return interval switch
            {
                1 => now.AddMinutes(-3),
                10 => now.AddMinutes(-30),
                60 => now.AddHours(-3),
                // Курсор уменьшает каждое последующее окно до актуального периода. Холодный старт
                // и длительные выходные сохраняют запас в 14 календарных дней.
                24 => lastBegin is not null && lastBegin.Value > now.Date.AddDays(-14)
                    ? lastBegin.Value
                    : now.Date.AddDays(-14),
                _ => throw new InvalidOperationException(
                    $"Неизвестный интервал свечей приёма: {interval}."),
            };
        }

        protected override void LogInstrumentPreparationFailed(Exception exception, string secid)
            => MoexRealtimeReceiverLogMessages.CandlesInstrumentPreparationFailed(
                _logger, exception, secid);

        protected override void LogInstrumentStopped(string secid, long rowsTotal)
            => MoexRealtimeReceiverLogMessages.CandlesInstrumentStopped(
                _logger, secid, rowsTotal);

        protected override void AddTelemetrySnapshotsForMarket(
            string market,
            DateTimeOffset now,
            List<KeyValuePair<RealtimeTelemetryKey, RealtimeTelemetrySnapshot>> snapshots)
        {
            base.AddTelemetrySnapshotsForMarket(market, now, snapshots);

            long activeInstruments = 0;
            foreach (KeyValuePair<string, CandleInstrumentState> pair in States)
            {
                if (pair.Value.Market == market)
                    activeInstruments++;
            }

            if (activeInstruments == 0)
                return;

            foreach (int interval in CandleIntervals)
            {
                DateTimeOffset? lastPoll = null;
                DateTimeOffset? lastConfirmed = null;
                foreach (KeyValuePair<string, CandleInstrumentState> pair in States)
                {
                    CandleInstrumentState state = pair.Value;
                    if (state.Market != market)
                        continue;

                    if (state.LastSuccessfulPollByInterval.TryGetValue(
                            interval, out DateTimeOffset successfulPoll) &&
                        (lastPoll is null || successfulPoll > lastPoll.Value))
                    {
                        lastPoll = successfulPoll;
                    }

                    if (state.LastConfirmedMarketTimeByInterval.TryGetValue(
                            interval, out DateTimeOffset confirmedMarketTime) &&
                        (lastConfirmed is null || confirmedMarketTime > lastConfirmed.Value))
                    {
                        lastConfirmed = confirmedMarketTime;
                    }
                }

                snapshots.Add(new KeyValuePair<RealtimeTelemetryKey, RealtimeTelemetrySnapshot>(
                    new RealtimeTelemetryKey(DataKind, market, interval),
                    new RealtimeTelemetrySnapshot(lastPoll, lastConfirmed, 0, 0)));
            }
        }

    }

    public sealed class CandleInstrumentState : ReceiverInstrumentState
    {
        public CandleInstrumentState(
            string market, string boardId)
            : base(market, boardId)
        {
        }

        /// <summary>
        /// Наибольшее начало свечи, успешно записанной по каждому интервалу.
        /// Границы не должны пересекаться между минутами, часами и торговыми днями.
        /// </summary>
        public Dictionary<int, DateTime> LastBeginByInterval { get; } = new();

        /// <summary>Последний успешный опрос каждого интервала; пустой ответ тоже обновляет отметку.</summary>
        public Dictionary<int, DateTimeOffset> LastSuccessfulPollByInterval { get; } = new();

        /// <summary>Время последней фактически записанной свечи отдельно для каждого интервала.</summary>
        public Dictionary<int, DateTimeOffset> LastConfirmedMarketTimeByInterval { get; } = new();
    }
}
