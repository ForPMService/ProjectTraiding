using ProjectTraiding.Moex.Clients;
using ProjectTraiding.Moex.HttpNew.Clients;
using ProjectTraiding.Moex.HttpNew.Requests;
using ProjectTraiding.Moex.Infrastructure.Buffers;
using ProjectTraiding.Moex.Infrastructure.Telemetry;
using ProjectTraiding.Moex.Parsing;
using System.Diagnostics;
using ProjectTraiding.Moex.Contracts.Dto.Iss;
using ProjectTraiding.Moex.StorageBase.Postgres;

namespace ProjectTraiding.Moex.Loading
{
    /// <summary>
    /// Синхронизация справочника инструментов с биржей: обращение к источнику и запись
    /// карточек. Команду подаёт оператор через контур управления, последовательность
    /// принадлежит владельцу данных. Операция быстрая и выполняется в рамках запроса.
    /// </summary>
    public sealed class MoexInstrumentSyncLoader
    {
        public const string StockTarget = "moex_instruments/moex_stock_details";
        public const string FuturesTarget = "moex_instruments/moex_futures_details";

        private readonly MoexHttpClient _client;
        private readonly MoexInstrumentWriter _writer;

        public MoexInstrumentSyncLoader(
            MoexHttpClient client,
            MoexInstrumentWriter writer)
        {
            _client = client;
            _writer = writer;
        }

        public async Task<DbWriteResult> LoadStockAsync(CancellationToken ct)
        {
            MoexOperationTags tags = new(
                MoexLogSources.Iss, MoexOperations.ReferenceInstrumentsFetch,
                MoexDataKinds.Instruments, MoexMarkets.Stock, MoexFlows.History);
            long started = Stopwatch.GetTimestamp();
            List<StockInstrumentCardDTO> cards;
            try
            {
                (string method, IReadOnlyDictionary<string, string> query) =
                    MoexRequestBuilder.CreateCatalogRequest(MoexMarkets.Stock);
                using (RentedBuffer body = await _client.GetAsync(MoexHttpClientNames.CatalogIss, method, query, ct))
                    cards = ParsingInstrumentCardUtf8.ParseStockCards(body.Span);
                MoexMetrics.RecordOperationSuccess(in tags, Stopwatch.GetElapsedTime(started).TotalSeconds);
            }
            catch (OperationCanceledException)
            {
                MoexMetrics.RecordOperationCancelled(in tags, Stopwatch.GetElapsedTime(started).TotalSeconds);
                throw;
            }
            catch (Exception exception)
            {
                MoexMetrics.RecordOperationError(in tags, exception, Stopwatch.GetElapsedTime(started).TotalSeconds);
                throw;
            }
            return await _writer.UpsertStocksAsync(cards, ct);
        }

        public async Task<DbWriteResult> LoadFuturesAsync(CancellationToken ct)
        {
            MoexOperationTags tags = new(
                MoexLogSources.Algopack, MoexOperations.ReferenceInstrumentsFetch,
                MoexDataKinds.Instruments, MoexMarkets.Futures, MoexFlows.History);
            long started = Stopwatch.GetTimestamp();
            List<FuturesInstrumentCardDTO> cards;
            try
            {
                (string method, IReadOnlyDictionary<string, string> query) =
                    MoexRequestBuilder.CreateCatalogRequest(MoexMarkets.Futures);
                using (RentedBuffer body = await _client.GetAsync(MoexHttpClientNames.CatalogApim, method, query, ct))
                    cards = ParsingInstrumentCardUtf8.ParseFuturesCards(body.Span);
                MoexMetrics.RecordOperationSuccess(in tags, Stopwatch.GetElapsedTime(started).TotalSeconds);
            }
            catch (OperationCanceledException)
            {
                MoexMetrics.RecordOperationCancelled(in tags, Stopwatch.GetElapsedTime(started).TotalSeconds);
                throw;
            }
            catch (Exception exception)
            {
                MoexMetrics.RecordOperationError(in tags, exception, Stopwatch.GetElapsedTime(started).TotalSeconds);
                throw;
            }
            return await _writer.UpsertFuturesAsync(cards, ct);
        }
    }
}
