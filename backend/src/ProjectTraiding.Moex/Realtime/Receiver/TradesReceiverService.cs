using Microsoft.Extensions.Hosting;
using ProjectTraiding.Moex.Clients;
using ProjectTraiding.Moex.Infrastructure;
using ProjectTraiding.Moex.HttpNew.Requests;
using ProjectTraiding.Moex.DataFormats;
using ProjectTraiding.Moex.Clients.Errors;
using System.Collections.Immutable;
using System.Diagnostics.CodeAnalysis;
using ProjectTraiding.Moex.Infrastructure.Telemetry;
using ProjectTraiding.Moex.Parsing.Errors;
using ProjectTraiding.Moex.Series;
using ProjectTraiding.Moex.StorageBase.ClickHouse;
using ProjectTraiding.Moex.StorageBase.Postgres;
using System;
using System.Collections.Generic;
using System.Diagnostics;

namespace ProjectTraiding.Moex.Realtime.Receiver
{
    /// <summary>
    /// Периодический приём ленты сделок по всем инструментам. Курсор TRADENO и покрытие
    /// ведутся отдельно по каждому инструменту; сбой одного инструмента не отменяет оборот.
    /// </summary>
    public sealed class TradesReceiverService : RealtimeReceiverServiceBase<TradesInstrumentState>
    {
        protected override string DataKind => "trades";

        protected override TimeSpan StalePollThreshold => _stalePollThreshold;

        private readonly IServiceScopeFactory _scopeFactory;
        private readonly ILogger<TradesReceiverService> _logger;
        private readonly TimeSpan _instrumentFetchTimeout;
        private readonly TimeSpan _stalePollThreshold;
        private bool _initialized;

        public TradesReceiverService(
            IServiceScopeFactory scopeFactory,
            ILogger<TradesReceiverService> logger,
            TimeSpan pollInterval,
            TimeSpan instrumentFetchTimeout,
            TimeSpan stalePollThreshold)
            : base(pollInterval)
        {
            _scopeFactory = scopeFactory;
            _logger = logger;
            _instrumentFetchTimeout = instrumentFetchTimeout;
            _stalePollThreshold = stalePollThreshold;
        }

        protected override void LogStarted(TimeSpan pollInterval)
            => MoexRealtimeReceiverLogMessages.TradesStarted(_logger, pollInterval);

        protected override void LogTurnFailed(Exception exception)
            => MoexRealtimeReceiverLogMessages.TradesTurnFailed(_logger, exception);

        protected override void LogStopped()
            => MoexRealtimeReceiverLogMessages.TradesStopped(_logger);

        protected override async Task RunTurnAsync(CancellationToken ct)
        {
            try
            {
                await using AsyncServiceScope scope = _scopeFactory.CreateAsyncScope();

                MoexReceiverInstrumentReader instrumentReader =
                    scope.ServiceProvider.GetRequiredService<MoexReceiverInstrumentReader>();
                StreamCursorWriter cursorWriter =
                    scope.ServiceProvider.GetRequiredService<StreamCursorWriter>();

                MoexPageReader pageReader =
                    scope.ServiceProvider.GetRequiredService<MoexPageReader>();

                IReadOnlyList<ReceiverInstrument> instruments =
                    await instrumentReader.GetEnabledForDataKindAsync(DataKind, ct);
                if (!_initialized)
                {
                    if (instruments.Count == 0)
                        MoexRealtimeReceiverLogMessages.TradesSubscriptionsEmpty(_logger);

                    await PrepareInitialInstrumentsAsync(
                        scope.ServiceProvider, instruments, ct);
                    _initialized = true;
                }
                else
                {
                    await ReconcileStatesAsync(
                        scope.ServiceProvider, instruments, ct);
                }

                ClickHouseInsertExecutor executor =
                    scope.ServiceProvider.GetRequiredService<ClickHouseInsertExecutor>();
                foreach (KeyValuePair<string, TradesInstrumentState> pair in States)
                {
                    try
                    {
                        await PollAsync(
                            pair.Key,
                            pair.Value,
                            pageReader,
                            executor,
                            cursorWriter,
                            ct);
                    }
                    catch (OperationCanceledException) when (ct.IsCancellationRequested)
                    {
                        throw;
                    }
                    catch (Exception ex)
                    {
                        MoexRealtimeReceiverLogMessages.TradesInstrumentPollFailed(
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

        protected override async Task OpenStateAsync(
            IServiceProvider services,
            ReceiverInstrument instrument,
            string boardId,
            CancellationToken ct)
        {
            StreamCursorWriter cursorWriter =
                services.GetRequiredService<StreamCursorWriter>();
            MoexPageReader pageReader =
                services.GetRequiredService<MoexPageReader>();
            StreamCursorState? cursor = await cursorWriter.TryGetAsync(
                instrument.Secid,
                instrument.Market,
                boardId,
                DataKind,
                null,
                ct);

            long? initialAfterTradeNo = cursor?.LastTradeNo;

            // Холодный старт (курсора в PostgreSQL нет): встаём на текущий хвост одним обратным
            // запросом (reversed=1) и фиксируем курсор, чтобы не переигрывать весь торговый день.
            // Пропущенную историю догружает исторический загрузчик — это его зона ответственности.
            if (initialAfterTradeNo is null)
            {
                (long TradeNo, DateTime SourceTime)? tail =
                    await TrySeedTailAsync(instrument, pageReader, ct);
                if (tail is not null)
                {
                    await UpdateCursorAsync(
                        cursorWriter,
                        instrument.Secid,
                        instrument.Market,
                        boardId,
                        DataKind,
                        null,
                        tail.Value.SourceTime,
                        tail.Value.TradeNo,
                        ct);
                    initialAfterTradeNo = tail.Value.TradeNo;
                    MoexRealtimeReceiverLogMessages.TradesInstrumentSeeded(
                        _logger, instrument.Secid, instrument.Market, tail.Value.TradeNo);
                }
            }


            States.Add(
                instrument.Secid,
                new TradesInstrumentState(
                    initialAfterTradeNo,
                    instrument.Market,
                    boardId));
            MoexRealtimeReceiverLogMessages.TradesInstrumentPrepared(
                _logger, instrument.Secid, instrument.Market);
        }

        private Task PollAsync(
            string secid, TradesInstrumentState state, MoexPageReader pageReader,
            ClickHouseInsertExecutor executor, StreamCursorWriter cursorWriter,
            CancellationToken commitCt)
        {
            return state.Market switch
            {
                MoexMarkets.Stock => PollTradesAsync<RealtimeStockTradeRow>(
                    secid, state, pageReader, executor, cursorWriter,
                    MoexColumnSets.TradesStock, MoexSeriesRegistry.RealtimeStockTradesTable,
                    RealtimeStockTradeRow.InsertColumns, commitCt),
                MoexMarkets.Futures => PollTradesAsync<RealtimeFuturesTradeRow>(
                    secid, state, pageReader, executor, cursorWriter,
                    MoexColumnSets.TradesFutures, MoexSeriesRegistry.RealtimeFuturesTradesTable,
                    RealtimeFuturesTradeRow.InsertColumns, commitCt),
                _ => throw new InvalidOperationException($"Неизвестный рынок инструмента приёмника: '{state.Market}'."),
            };
        }

        private async Task PollTradesAsync<
            [DynamicallyAccessedMembers(DynamicallyAccessedMemberTypes.All)] TRow>(
            string secid, TradesInstrumentState state, MoexPageReader pageReader,
            ClickHouseInsertExecutor executor, StreamCursorWriter cursorWriter,
            ImmutableArray<string> columns, string table, IReadOnlyList<string> insertColumns,
            CancellationToken commitCt)
            where TRow : struct
        {
            MoexOperationTags operationTags = new(
                MoexLogSources.RealtimeRest, MoexOperations.RealtimeTradesPoll,
                MoexDataKinds.Trades, state.Market, MoexFlows.Realtime);
            StorageInsertContext insertContext = new(
                operationTags.DataKind, operationTags.Market, MoexFlows.Realtime);
            ProtobufBatchWriter<TRow> writer = new(executor, table, insertColumns, insertContext);
            MoexReadState readState = new(_logger, operationTags, secid, afterTradeNo: state.AfterTradeNo);
            using Activity? pollActivity =
                MoexTelemetry.ActivitySource.StartActivity("moex.realtime.instrument.poll");
            pollActivity?.SetTag(MoexTelemetryAttributes.DataKind, operationTags.DataKind);
            pollActivity?.SetTag(MoexTelemetryAttributes.Market, operationTags.Market);
            pollActivity?.SetTag(MoexTelemetryAttributes.Secid, secid);
            try
            {
                string method = MoexRequestBuilder.CreateMarketMethod(state.Market, secid, "trades");
                await pageReader.ReadPagesAsync(
                    method, MoexRequestBuilder.CreateTradesQuery(state.Market, state.AfterTradeNo),
                    "trades", columns, PaginationKind.None, dayRange: null, secid, operationTags,
                    writer, candleWriter: null, lastSourceTime: null, ingestPriority: 0,
                    readState, beforeRequest: null, afterPage: null, commitCt, _instrumentFetchTimeout);
                if (writer.RowCount > 0)
                {
                    int expectedRows = writer.RowCount;
                    long insertedRows = await writer.FlushAsync(commitCt);
                    if (insertedRows != expectedRows)
                        throw new InvalidOperationException("Пачка сделок не записана полностью.");
                    state.RowsTotal += insertedRows;
                    DateTime lastTime = readState.TradeSourceTime!.Value;
                    state.LastConfirmedMarketTime = MoexTime.ToDateTimeOffset(lastTime);
                    if (readState.RowsSkipped == 0)
                    {
                        long confirmedTradeNo = readState.LastTradeNo!.Value;
                        await UpdateCursorAsync(cursorWriter, secid, state.Market, state.BoardId,
                            DataKind, null, lastTime, confirmedTradeNo, commitCt);
                        state.AfterTradeNo = confirmedTradeNo;
                    }
                }
                if (readState.RowsSkipped > 0)
                    throw new InvalidOperationException("Страница сделок обработана частично.");
                MoexMetrics.RecordRealtimePoll(in operationTags, MoexOutcomes.Success);
                state.LastSuccessfulPollTime = DateTimeOffset.UtcNow;
                pollActivity?.SetStatus(ActivityStatusCode.Ok);
            }
            catch (OperationCanceledException) when (commitCt.IsCancellationRequested)
            {
                pollActivity?.SetStatus(ActivityStatusCode.Ok);
                MoexMetrics.RecordRealtimePoll(in operationTags, MoexOutcomes.Cancelled);
                throw;
            }
            catch (MoexTimeoutException exception) when (exception.TimeoutSource == "instrument_fetch")
            {
                MoexRealtimeReceiverLogMessages.TradesInstrumentFetchTimedOut(
                    _logger, secid, state.Market, _instrumentFetchTimeout);
                pollActivity?.SetStatus(ActivityStatusCode.Error);
                MoexMetrics.RecordRealtimePoll(in operationTags, MoexOutcomes.Error);
            }
            catch (Exception exception)
            {
                pollActivity?.SetStatus(ActivityStatusCode.Error, exception.Message);
                MoexMetrics.RecordRealtimePoll(in operationTags, MoexOutcomes.Error);
                throw;
            }
        }

        private static async Task UpdateCursorAsync(
            StreamCursorWriter cursorWriter,
            string secid,
            string market,
            string boardId,
            string dataKind,
            int? candleInterval,
            DateTime lastSourceTime,
            long lastTradeNo,
            CancellationToken ct)
        {
            using Activity? cursorActivity =
                MoexTelemetry.ActivitySource.StartActivity("storage.cursor.update");
            cursorActivity?.SetTag(MoexTelemetryAttributes.DataKind, dataKind);
            cursorActivity?.SetTag(MoexTelemetryAttributes.Market, market);
            cursorActivity?.SetTag(MoexTelemetryAttributes.Secid, secid);

            try
            {
                await cursorWriter.UpsertAsync(
                    secid,
                    market,
                    boardId,
                    dataKind,
                    candleInterval,
                    lastSourceTime,
                    lastTradeNo,
                    ct);
                cursorActivity?.SetStatus(ActivityStatusCode.Ok);
            }
            catch (OperationCanceledException)
            {
                cursorActivity?.SetStatus(ActivityStatusCode.Ok);
                throw;
            }
            catch (Exception ex)
            {
                cursorActivity?.SetStatus(ActivityStatusCode.Error, ex.Message);
                throw;
            }
        }

        private async Task<(long TradeNo, DateTime SourceTime)?> TrySeedTailAsync(
            ReceiverInstrument instrument, MoexPageReader pageReader, CancellationToken ct)
        {
            Dictionary<string, string> reversedParams = new() { ["reversed"] = "1" };
            MoexOperationTags operationTags = new(
                MoexLogSources.RealtimeRest, MoexOperations.RealtimeTradesPoll,
                MoexDataKinds.Trades, instrument.Market, MoexFlows.Realtime);
            MoexReadState readState = new(_logger, operationTags, instrument.Secid);
            string method = MoexRequestBuilder.CreateMarketMethod(instrument.Market, instrument.Secid, "trades");
            IReadOnlyDictionary<string, string> query = MoexRequestBuilder.CreateTradesQuery(
                instrument.Market, afterTradeNo: null, reversedParams);
            if (instrument.Market == MoexMarkets.Stock)
                await pageReader.ReadPagesAsync<RealtimeStockTradeRow>(
                    method, query, "trades", MoexColumnSets.TradesStock, PaginationKind.None,
                    dayRange: null, instrument.Secid, operationTags, writer: null, candleWriter: null,
                    lastSourceTime: null, ingestPriority: 0, readState,
                    beforeRequest: null, afterPage: null, ct, _instrumentFetchTimeout);
            else if (instrument.Market == MoexMarkets.Futures)
                await pageReader.ReadPagesAsync<RealtimeFuturesTradeRow>(
                    method, query, "trades", MoexColumnSets.TradesFutures, PaginationKind.None,
                    dayRange: null, instrument.Secid, operationTags, writer: null, candleWriter: null,
                    lastSourceTime: null, ingestPriority: 0, readState,
                    beforeRequest: null, afterPage: null, ct, _instrumentFetchTimeout);
            if (readState.RowsSkipped > 0)
                throw new InvalidOperationException("Хвост сделок обработан частично.");
            if (readState.LastTradeNo is not long tradeNo)
                return null;
            if (readState.TradeSourceTime is not DateTime sourceTime)
                throw new InvalidOperationException("Не определено время выбранной сделки.");
            return (tradeNo, sourceTime);
        }

        protected override void LogInstrumentPreparationFailed(Exception exception, string secid)
            => MoexRealtimeReceiverLogMessages.TradesInstrumentPreparationFailed(
                _logger, exception, secid);

        protected override void LogInstrumentStopped(string secid, long rowsTotal)
            => MoexRealtimeReceiverLogMessages.TradesInstrumentStopped(
                _logger, secid, rowsTotal);

    }

    public sealed class TradesInstrumentState : ReceiverInstrumentState
    {
        public TradesInstrumentState(
            long? afterTradeNo,
            string market,
            string boardId)
            : base(market, boardId)
        {
            AfterTradeNo = afterTradeNo;
        }

        /// <summary>
        /// Номер сделки, после которого выполняется следующий запрос. Оперативная копия
        /// внутри процесса: двигается сразу за постоянным курсором и только после
        /// успешной записи страницы, чтобы не разойтись с ним при сбое.
        /// </summary>
        public long? AfterTradeNo { get; set; }
    }
}
