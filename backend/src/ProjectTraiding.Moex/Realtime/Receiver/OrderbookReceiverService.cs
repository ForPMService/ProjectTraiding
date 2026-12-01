using Microsoft.Extensions.Hosting;
using ProjectTraiding.Moex.Clients;
using ProjectTraiding.Moex.Infrastructure;
using ProjectTraiding.Moex.HttpNew.Requests;
using ProjectTraiding.Moex.DataFormats;
using ProjectTraiding.Moex.Clients.Errors;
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
    /// Периодический приём полных снимков стакана по всем инструментам. Стакан ведёт только
    /// покрытие: курсора у полного снимка нет и в moex_stream_cursors он не записывается.
    /// </summary>
    public sealed class OrderbookReceiverService : RealtimeReceiverServiceBase<ReceiverInstrumentState>
    {
        protected override string DataKind => "orderbook";

        protected override TimeSpan StalePollThreshold => _stalePollThreshold;

        private readonly IServiceScopeFactory _scopeFactory;
        private readonly ILogger<OrderbookReceiverService> _logger;
        private readonly TimeSpan _instrumentFetchTimeout;
        private readonly TimeSpan _stalePollThreshold;
        private bool _initialized;

        public OrderbookReceiverService(
            IServiceScopeFactory scopeFactory,
            ILogger<OrderbookReceiverService> logger,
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
            => MoexRealtimeReceiverLogMessages.OrderbookStarted(_logger, pollInterval);

        protected override void LogTurnFailed(Exception exception)
            => MoexRealtimeReceiverLogMessages.OrderbookTurnFailed(_logger, exception);

        protected override void LogStopped()
            => MoexRealtimeReceiverLogMessages.OrderbookStopped(_logger);

        protected override async Task RunTurnAsync(CancellationToken ct)
        {
            try
            {
                await using AsyncServiceScope scope = _scopeFactory.CreateAsyncScope();

                MoexReceiverInstrumentReader instrumentReader =
                    scope.ServiceProvider.GetRequiredService<MoexReceiverInstrumentReader>();

                IReadOnlyList<ReceiverInstrument> instruments =
                    await instrumentReader.GetEnabledForDataKindAsync(DataKind, ct);
                if (!_initialized)
                {
                    if (instruments.Count == 0)
                        MoexRealtimeReceiverLogMessages.OrderbookSubscriptionsEmpty(_logger);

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
                foreach (KeyValuePair<string, ReceiverInstrumentState> pair in States)
                {
                    try
                    {
                        await PollInstrumentAsync(
                            pair.Key,
                            pair.Value,
                            pageReader,
                            executor,
                            ct);
                    }
                    catch (OperationCanceledException) when (ct.IsCancellationRequested)
                    {
                        throw;
                    }
                    catch (Exception ex)
                    {
                        MoexRealtimeReceiverLogMessages.OrderbookInstrumentPollFailed(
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
                new ReceiverInstrumentState(
                    instrument.Market, boardId));
            MoexRealtimeReceiverLogMessages.OrderbookInstrumentPrepared(
                _logger, instrument.Secid, instrument.Market);
            return Task.CompletedTask;
        }

        private async Task PollInstrumentAsync(
            string secid,
            ReceiverInstrumentState state,
            MoexPageReader pageReader,
            ClickHouseInsertExecutor executor,
            CancellationToken commitCt)
        {
            MoexOperationTags operationTags = new MoexOperationTags(
                MoexLogSources.RealtimeRest,
                MoexOperations.RealtimeOrderbookPoll,
                MoexDataKinds.Orderbook,
                state.Market,
                MoexFlows.Realtime);

            StorageInsertContext insertContext = new StorageInsertContext(
                operationTags.DataKind,
                operationTags.Market,
                MoexFlows.Realtime);

            ProtobufBatchWriter<RealtimeOrderbookRow> writer = new(
                executor,
                MoexSeriesRegistry.RealtimeOrderbookTable,
                RealtimeOrderbookRow.InsertColumns,
                insertContext);
            MoexReadState readState = new(_logger, operationTags, secid);
            using Activity? pollActivity =
                MoexTelemetry.ActivitySource.StartActivity("moex.realtime.instrument.poll");
            pollActivity?.SetTag(MoexTelemetryAttributes.DataKind, operationTags.DataKind);
            pollActivity?.SetTag(MoexTelemetryAttributes.Market, operationTags.Market);
            pollActivity?.SetTag(MoexTelemetryAttributes.Secid, secid);
            try
            {
                string method = MoexRequestBuilder.CreateMarketMethod(state.Market, secid, "orderbook");
                await pageReader.ReadPagesAsync(
                    method, MoexRequestBuilder.OrderbookQueryParams, "orderbook", MoexColumnSets.Orderbook,
                    PaginationKind.None, dayRange: null, secid, operationTags,
                    writer, candleWriter: null, lastSourceTime: null, ingestPriority: 0,
                    readState, beforeRequest: null, afterPage: null, commitCt, _instrumentFetchTimeout);
                if (readState.RowsSkipped > 0)
                    throw new InvalidOperationException("Снимок стакана обработан частично.");
                if (writer.RowCount > 0)
                {
                    int expectedRows = writer.RowCount;
                    long insertedRows = await writer.FlushAsync(commitCt);
                    if (insertedRows != expectedRows)
                        throw new InvalidOperationException("Снимок стакана не записан полностью.");
                    state.RowsTotal += insertedRows;
                    state.LastConfirmedMarketTime = MoexTime.ToDateTimeOffset(readState.MaxAcceptedSourceTime!.Value);
                }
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
                MoexRealtimeReceiverLogMessages.OrderbookInstrumentFetchTimedOut(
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

        protected override void LogInstrumentPreparationFailed(Exception exception, string secid)
            => MoexRealtimeReceiverLogMessages.OrderbookInstrumentPreparationFailed(
                _logger, exception, secid);

        protected override void LogInstrumentStopped(string secid, long rowsTotal)
            => MoexRealtimeReceiverLogMessages.OrderbookInstrumentStopped(
                _logger, secid, rowsTotal);

    }

}
