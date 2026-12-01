using ProjectTraiding.Moex.HttpNew.Options;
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

        private readonly ILogger<OrderbookReceiverService> _logger;
        private readonly TimeSpan _instrumentFetchTimeout;
        private readonly TimeSpan _stalePollThreshold;

        public OrderbookReceiverService(
            IServiceScopeFactory scopeFactory,
            ILogger<OrderbookReceiverService> logger,
            MoexRealtimeSeriesOptions options,
            int stalePollIntervals)
            : base(scopeFactory, options.UpdateInterval!.Value)
        {
            _logger = logger;
            _instrumentFetchTimeout = options.InstrumentFetchTimeout;
            _stalePollThreshold = options.UpdateInterval.Value * stalePollIntervals;
        }

        protected override void LogStarted(TimeSpan pollInterval)
            => MoexRealtimeReceiverLogMessages.OrderbookStarted(_logger, pollInterval);

        protected override void LogTurnFailed(Exception exception)
            => MoexRealtimeReceiverLogMessages.OrderbookTurnFailed(_logger, exception);

        protected override void LogStopped()
            => MoexRealtimeReceiverLogMessages.OrderbookStopped(_logger);

        protected override void LogSubscriptionsEmpty()
            => MoexRealtimeReceiverLogMessages.OrderbookSubscriptionsEmpty(_logger);

        protected override void LogInstrumentPollFailed(Exception exception, string secid, string market)
            => MoexRealtimeReceiverLogMessages.OrderbookInstrumentPollFailed(_logger, exception, secid, market);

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

        protected override async Task PollInstrumentAsync(
            string secid,
            ReceiverInstrumentState state,
            MoexPageReader pageReader,
            ClickHouseInsertExecutor executor,
            StreamCursorWriter cursorWriter,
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
                    readState, afterPage: null, commitCt, _instrumentFetchTimeout);
                if (readState.RowsSkipped > 0)
                    throw new InvalidOperationException("Снимок стакана обработан частично.");
                if (writer.RowCount > 0)
                {
                    long insertedRows = await writer.FlushAsync(commitCt);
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
