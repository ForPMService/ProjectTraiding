using System.Diagnostics;
using System.Diagnostics.CodeAnalysis;
using System.Globalization;
using System.Net;
using System.Collections.Immutable;
using Microsoft.Extensions.Options;
using ProjectTraiding.Moex.Clients;
using ProjectTraiding.Moex.Clients.Errors;
using ProjectTraiding.Moex.Contracts.Dto;
using ProjectTraiding.Moex.DataFormats;
using ProjectTraiding.Moex.Infrastructure.Buffers;
using ProjectTraiding.Moex.Infrastructure.Telemetry;
using ProjectTraiding.Moex.HttpNew.Clients;
using ProjectTraiding.Moex.HttpNew.Options;
using ProjectTraiding.Moex.Pagination;
using ProjectTraiding.Moex.Parsing.Errors;
using System.Text.Json;
using ProjectTraiding.Moex.Parsing;
using ProjectTraiding.Moex.StorageBase.ClickHouse;

namespace ProjectTraiding.Moex.Series;

public sealed class MoexPageReader
{
    private const int FixedPageSize = 500;

    private readonly MoexHttpClient _httpClient;
    private readonly MoexLoadingOptions _options;
    private readonly ILogger<MoexPageReader> _logger;

    internal delegate ValueTask BetweenPages(CancellationToken cancellationToken);

    public MoexPageReader(
        MoexHttpClient httpClient,
        IOptions<MoexLoadingOptions> options,
        ILogger<MoexPageReader> logger)
    {
        _httpClient = httpClient;
        _options = options.Value;
        _logger = logger;
    }

    private static ImmutableArray<string> ColumnsFor<
        [DynamicallyAccessedMembers(DynamicallyAccessedMemberTypes.All)] TRow>()
        where TRow : struct
    {
        if (typeof(TRow) == typeof(TradeStatsStockRow)) return MoexColumnSets.TradeStatsStock;
        if (typeof(TRow) == typeof(TradeStatsFuturesRow)) return MoexColumnSets.TradeStatsFutures;
        if (typeof(TRow) == typeof(ObStatsStockRow)) return MoexColumnSets.ObStatsStock;
        if (typeof(TRow) == typeof(ObStatsFuturesRow)) return MoexColumnSets.ObStatsFutures;
        if (typeof(TRow) == typeof(OrderStatsStockRow)) return MoexColumnSets.OrderStatsStock;
        if (typeof(TRow) == typeof(Hi2StockRow)) return MoexColumnSets.Hi2Stock;
        if (typeof(TRow) == typeof(Hi2FuturesRow)) return MoexColumnSets.Hi2Futures;
        if (typeof(TRow) == typeof(MegaAlertsStockRow)) return MoexColumnSets.MegaAlertsStock;
        if (typeof(TRow) == typeof(MegaAlertsFuturesRow)) return MoexColumnSets.MegaAlertsFutures;
        if (typeof(TRow) == typeof(FutoiRow)) return MoexColumnSets.Futoi;
        if (typeof(TRow) == typeof(CandleRow)) return MoexColumnSets.Candles;
        if (typeof(TRow) == typeof(RealtimeOrderbookRow)) return MoexColumnSets.Orderbook;
        if (typeof(TRow) == typeof(RealtimeStockTradeRow)) return MoexColumnSets.TradesStock;
        if (typeof(TRow) == typeof(RealtimeFuturesTradeRow)) return MoexColumnSets.TradesFutures;
        throw new NotSupportedException($"Тип строки {typeof(TRow).Name} ещё не переведён.");
    }

    internal async Task ReadPagesAsync<
        [DynamicallyAccessedMembers(DynamicallyAccessedMemberTypes.All)] TRow>(
        string method,
        IReadOnlyDictionary<string, string> query,
        string rootKey,
        ImmutableArray<string> inputColumns,
        PaginationKind pagination,
        (DateOnly From, DateOnly Till)? dayRange,
        string secId,
        MoexOperationTags operationTags,
        ProtobufBatchWriter<TRow>? writer, ProtobufBatchWriter<CandleRow>? candleWriter,
        DateTime? lastSourceTime, uint ingestPriority,
        MoexReadState state, BetweenPages? afterPage,
        CancellationToken cancellationToken, TimeSpan? fetchBudget = null)
        where TRow : struct
    {
        if (writer is null && typeof(TRow) != typeof(RealtimeStockTradeRow)
            && typeof(TRow) != typeof(RealtimeFuturesTradeRow))
            throw new ArgumentNullException(nameof(writer));
        if (inputColumns != ColumnsFor<TRow>())
            throw new ArgumentException(
                "Схема ответа не соответствует типу строки.", nameof(inputColumns));

        bool isHistoryPagination = operationTags.Flow == MoexFlows.History
            && pagination != PaginationKind.None;

        Dictionary<string, string>? writableQuery =
            pagination == PaginationKind.None
                ? null
                : query as Dictionary<string, string>
                    ?? throw new ArgumentException(
                        "Пагинация требует изменяемых параметров запроса.",
                        nameof(query));

        bool daySplit = pagination == PaginationKind.DaySplit;
        DateOnly day = default;
        DateOnly till = default;
        if (daySplit)
        {
            if (dayRange is null)
                throw new ArgumentException(
                    "Для дневной пагинации требуется диапазон дат.", nameof(dayRange));

            day = dayRange.Value.From;
            till = dayRange.Value.Till;
            if (day > till)
                throw new ArgumentOutOfRangeException(nameof(dayRange));
        }
        else if (dayRange is not null)
        {
            throw new ArgumentException(
                "Для этого режима пагинации диапазон дат должен отсутствовать.", nameof(dayRange));
        }

        string clientName = operationTags.Flow switch
        {
            MoexFlows.History => MoexHttpClientNames.History,
            MoexFlows.Realtime => MoexHttpClientNames.Realtime,
            _ => throw new ArgumentOutOfRangeException(
                nameof(operationTags),
                operationTags.Flow,
                "Неизвестный поток MOEX."),
        };

        int start = 0;
        int pages = 0;
        int totalRows = 0;
        bool readCursor = pagination == PaginationKind.Cursor;

        using CancellationTokenSource? fetchCts = fetchBudget.HasValue
            ? CancellationTokenSource.CreateLinkedTokenSource(cancellationToken)
            : null;
        TimeSpan remaining = fetchBudget.GetValueOrDefault();
        bool candlePageBoundary = state.IsRealtimeCandles && pagination == PaginationKind.FixedPage;

        while (true)
        {
            cancellationToken.ThrowIfCancellationRequested();
            if (fetchCts is not null)
            {
                if (remaining <= TimeSpan.Zero || fetchCts.IsCancellationRequested)
                    throw new MoexTimeoutException("Истёк бюджет получения инструмента.", method, "instrument_fetch");
                fetchCts.CancelAfter(remaining);
            }
            query.TryGetValue("from", out string? pageFrom);
            query.TryGetValue("till", out string? pageTill);
            string pagePosition = pagination switch
            {
                PaginationKind.Cursor or PaginationKind.FixedPage =>
                    "start=" + start.ToString(CultureInfo.InvariantCulture),
                PaginationKind.DaySplit => "date=" + FormatDate(day),
                PaginationKind.None => "none",
                _ => throw new NotSupportedException(
                    $"Неизвестный тип пагинации {pagination}."),
            };
            state.BeginPage(method, pageFrom, pageTill, pagePosition);

            int sourceRows = 0;
            PaginationCursorDTO cursor = default;
            try
            {
                (int SourceRows, PaginationCursorDTO Cursor) page = await ReadPageAsync(
                    clientName, method, query, rootKey, inputColumns, secId, operationTags,
                    state, readCursor, writer, candleWriter, lastSourceTime, ingestPriority,
                    isHistoryPagination, fetchCts?.Token ?? cancellationToken, cancellationToken,
                    fetchCts is null ? null : remaining);
                sourceRows = page.SourceRows;
                cursor = page.Cursor;
            }
            catch (Exception exception) when (
                daySplit && IsRecoverableReadFailure(exception))
            {
                state.RecordReadFailure(day, day, exception.Message);
            }
            finally
            {
                if (fetchCts is not null)
                {
                    remaining -= state.LastPageElapsed;
                    if (!fetchCts.IsCancellationRequested)
                        fetchCts.CancelAfter(Timeout.InfiniteTimeSpan);
                }
            }

            pages++;
            totalRows = checked(totalRows + state.PageAcceptedRows);
            MoexLogMessages.PageReceived(
                _logger, method, pages, state.PageAcceptedRows, state.LastPageElapsed);

            // Свечи подтверждают достигшую порога пачку до проверки предела страниц.
            // История и ALGOPACK сохраняют прежнюю границу afterPage.
            if (candlePageBoundary && afterPage is not null)
                await afterPage(cancellationToken);
            cancellationToken.ThrowIfCancellationRequested();
            if (fetchCts is not null && (remaining <= TimeSpan.Zero || fetchCts.IsCancellationRequested))
                throw new MoexTimeoutException("Истёк бюджет получения инструмента.", method, "instrument_fetch");

            bool hasNext = MoexPagination.TryNextPage(
                pagination,
                cursor,
                sourceRows,
                FixedPageSize,
                pages,
                _options.MaxPagesPerLoad,
                ref start,
                ref day,
                till,
                _logger,
                method);
            if (hasNext)
            {
                Dictionary<string, string> mutableQuery = writableQuery!;
                if (daySplit)
                {
                    string date = FormatDate(day);
                    mutableQuery["from"] = date;
                    mutableQuery["till"] = date;
                }
                else
                {
                    mutableQuery["start"] = start.ToString(CultureInfo.InvariantCulture);
                }
            }

            state.RecordSkippedDiagnostics();
            if (!candlePageBoundary && afterPage is not null)
                await afterPage(cancellationToken);
            if (!hasNext)
            {
                if (isHistoryPagination)
                    MoexLogMessages.PaginationStopped(
                        _logger, method, "range_exhausted", pages, totalRows);
                break;
            }
        }
    }

    private async Task<(int SourceRows, PaginationCursorDTO Cursor)> ReadPageAsync<
        [DynamicallyAccessedMembers(DynamicallyAccessedMemberTypes.All)] TRow>(
        string clientName, string method, IReadOnlyDictionary<string, string> query,
        string rootKey, ImmutableArray<string> inputColumns, string secId,
        MoexOperationTags operationTags, MoexReadState state, bool readCursor,
        ProtobufBatchWriter<TRow>? writer,
        ProtobufBatchWriter<CandleRow>? candleWriter, DateTime? lastSourceTime, uint ingestPriority,
        bool isHistoryPagination, CancellationToken cancellationToken,
        CancellationToken hostToken, TimeSpan? pageBudget)
        where TRow : struct
    {
        long pageStart = Stopwatch.GetTimestamp();
        bool parserStarted = false;
        bool parseSucceeded = false;
        string activityName = operationTags.Flow == MoexFlows.History
            ? "moex.history.fetch"
            : "moex.realtime.fetch";
        using Activity? pageActivity = MoexTelemetry.ActivitySource.StartActivity(activityName);
        pageActivity?.SetTag(MoexTelemetryAttributes.Source, operationTags.Source);
        pageActivity?.SetTag(MoexTelemetryAttributes.DataKind, operationTags.DataKind);
        pageActivity?.SetTag(MoexTelemetryAttributes.Market, operationTags.Market);
        pageActivity?.SetTag(MoexTelemetryAttributes.Secid, secId);
        if (state.CandleInterval is int interval)
            pageActivity?.SetTag(MoexTelemetryAttributes.CandleInterval, interval);
        try
        {
            using RentedBuffer body = await _httpClient.GetAsync(
                clientName, method, query, cancellationToken);
            parserStarted = true;
            (int SourceRows, PaginationCursorDTO Cursor) result = ParsePage(
                body.Span, rootKey, inputColumns, readCursor, secId, writer, candleWriter,
                lastSourceTime, ingestPriority, state, cancellationToken);
            parseSucceeded = true;
            state.LastPageElapsed = Stopwatch.GetElapsedTime(pageStart);
            pageActivity?.SetStatus(ActivityStatusCode.Ok);
            return result;
        }
        catch (OperationCanceledException exception) when (!hostToken.IsCancellationRequested && pageBudget.HasValue && cancellationToken.IsCancellationRequested)
        {
            pageActivity?.SetStatus(ActivityStatusCode.Error);
            MoexMetrics.RecordOperationTimeout(in operationTags, Stopwatch.GetElapsedTime(pageStart).TotalSeconds);
            throw new MoexTimeoutException("Истёк бюджет получения инструмента.", method, "instrument_fetch", exception);
        }
        catch (OperationCanceledException)
        {
            pageActivity?.SetStatus(ActivityStatusCode.Ok);
            MoexMetrics.RecordOperationCancelled(in operationTags, Stopwatch.GetElapsedTime(pageStart).TotalSeconds);
            throw;
        }
        catch (MoexSchemaMismatchException exception)
        {
            MoexLogMessages.ParseFailed(
                _logger, exception, method, MoexErrorTypes.SchemaMismatch, exception.Message);
            MoexLogMessages.HistoryOperationFailed(
                _logger, exception, secId, operationTags.DataKind, operationTags.Operation,
                operationTags.Flow,
                method, state.PageFrom, state.PageTill, state.PagePosition,
                MoexErrorTypes.SchemaMismatch, exception.Message);
            pageActivity?.SetStatus(ActivityStatusCode.Error, exception.Message);
            MoexMetrics.RecordOperationError(
                in operationTags, exception, Stopwatch.GetElapsedTime(pageStart).TotalSeconds);
            throw;
        }
        catch (Exception exception)
        {
            MoexLogMessages.HistoryOperationFailed(
                _logger, exception, secId, operationTags.DataKind, operationTags.Operation,
                operationTags.Flow,
                method, state.PageFrom, state.PageTill, state.PagePosition,
                MoexMetrics.ClassifyError(exception), exception.Message);
            pageActivity?.SetStatus(ActivityStatusCode.Error, exception.Message);
            MoexMetrics.RecordOperationError(
                in operationTags, exception, Stopwatch.GetElapsedTime(pageStart).TotalSeconds);
            throw;
        }
        finally
        {
            if (parserStarted && parseSucceeded)
            {
                bool cancelled = hostToken.IsCancellationRequested;
                bool expired = !cancelled && pageBudget is TimeSpan budget
                    && (state.LastPageElapsed >= budget || cancellationToken.IsCancellationRequested);
                RecordPageMetrics(operationTags, state, isHistoryPagination, !expired && !cancelled);
                if (cancelled)
                    MoexMetrics.RecordOperationCancelled(in operationTags, state.LastPageElapsed.TotalSeconds);
                if (expired)
                {
                    pageActivity?.SetStatus(ActivityStatusCode.Error);
                    MoexMetrics.RecordOperationTimeout(in operationTags, state.LastPageElapsed.TotalSeconds);
                }
            }
            else if (parserStarted)
                state.RecordSkippedDiagnostics();
        }
    }

    private static (int SourceRows, PaginationCursorDTO Cursor) ParsePage<
        [DynamicallyAccessedMembers(DynamicallyAccessedMemberTypes.All)] TRow>(
        ReadOnlySpan<byte> body, string rootKey, ImmutableArray<string> inputColumns,
        bool readCursor, string secId, ProtobufBatchWriter<TRow>? writer,
        ProtobufBatchWriter<CandleRow>? candleWriter, DateTime? lastSourceTime, uint ingestPriority,
        MoexReadState state, CancellationToken cancellationToken)
        where TRow : struct
    {
        Utf8JsonReader reader = new(body);
        ParseHelpersUtf8.ReadAndExpect(ref reader, JsonTokenType.StartObject, "объект ответа", rootKey);
        bool foundColumns = false;
        bool foundData = false;
        int sourceRows = 0;
        PaginationCursorDTO cursor = default;

        while (reader.Read())
        {
            if (reader.TokenType == JsonTokenType.EndObject)
                break;
            if (reader.TokenType != JsonTokenType.PropertyName)
                continue;

            if (reader.ValueTextEquals(rootKey))
            {
                ParseHelpersUtf8.ReadAndExpect(
                    ref reader, JsonTokenType.StartObject, rootKey, rootKey);
                while (reader.Read())
                {
                    if (reader.TokenType == JsonTokenType.EndObject)
                        break;
                    if (reader.TokenType != JsonTokenType.PropertyName)
                        continue;

                    if (reader.ValueTextEquals("columns"u8))
                    {
                        foundColumns = true;
                        ParseHelpersUtf8.ValidateInputColumnsUtf8(
                            ref reader, inputColumns, rootKey);
                    }
                    else if (reader.ValueTextEquals("data"u8) && foundColumns)
                    {
                        foundData = true;
                        sourceRows = ReadDataRows(
                            ref reader, rootKey, inputColumns, secId, writer, candleWriter, lastSourceTime,
                            ingestPriority, state, cancellationToken);
                    }
                    else
                    {
                        reader.Skip();
                    }
                }
            }
            else if (readCursor && reader.ValueTextEquals("data.cursor"u8))
            {
                cursor = ParseHelpersUtf8.ReadCursorRootObject(ref reader);
            }
            else
            {
                reader.Skip();
            }
        }

        ParseHelpersUtf8.ValidateStructure(foundColumns, foundData, rootKey);
        return (sourceRows, cursor);
    }

    private static int ReadDataRows<
        [DynamicallyAccessedMembers(DynamicallyAccessedMemberTypes.All)] TRow>(
        ref Utf8JsonReader reader, string rootKey, ImmutableArray<string> inputColumns,
        string secId, ProtobufBatchWriter<TRow>? writer,
        ProtobufBatchWriter<CandleRow>? candleWriter, DateTime? lastSourceTime, uint ingestPriority,
        MoexReadState state, CancellationToken cancellationToken)
        where TRow : struct
    {
        ImmutableArray<string> columns = inputColumns;
        ParseHelpersUtf8.ReadAndExpect(ref reader, JsonTokenType.StartArray, "data", rootKey);

        int rowIndex = 0;
        for (; reader.Read() && reader.TokenType != JsonTokenType.EndArray; rowIndex++)
        {
            cancellationToken.ThrowIfCancellationRequested();
            state.RecordPhysicalRow();
            if (reader.TokenType != JsonTokenType.StartArray)
            {
                state.RecordSkipped(rowIndex, null, "Строка data не является массивом.");
                reader.Skip();
                continue;
            }

            int rowDepth = reader.CurrentDepth;
            bool ok;
            bool appended = false;
            DateTime? sourceTime;
            int columnIndex;
            string? error;

            if (typeof(TRow) == typeof(RealtimeStockTradeRow))
            {
                ok = TradesParser.TryReadStockRow(ref reader, columns.Length, secId,
                    out RealtimeStockTradeRow tradeRow, out sourceTime, out columnIndex, out error);
                if (ok)
                {
                    state.RecordTrade(tradeRow.TradeNo, sourceTime, tail: writer is null);
                    if (writer is not null)
                        ParseHelpersUtf8.AppendRow(writer,
                            in System.Runtime.CompilerServices.Unsafe.As<RealtimeStockTradeRow, TRow>(ref tradeRow));
                    appended = true;
                }
            }
            else if (typeof(TRow) == typeof(RealtimeFuturesTradeRow))
            {
                ok = TradesParser.TryReadFuturesRow(ref reader, columns.Length, secId,
                    out RealtimeFuturesTradeRow tradeRow, out sourceTime, out columnIndex, out error);
                if (ok)
                {
                    state.RecordTrade(tradeRow.TradeNo, sourceTime, tail: writer is null);
                    if (writer is not null)
                        ParseHelpersUtf8.AppendRow(writer,
                            in System.Runtime.CompilerServices.Unsafe.As<RealtimeFuturesTradeRow, TRow>(ref tradeRow));
                    appended = true;
                }
            }
            else switch (writer)
            {
                case ProtobufBatchWriter<TradeStatsStockRow> stockWriter:
                    ok = TradeStatsHistoryParser.TryReadStockRow(
                        ref reader, columns.Length, out TradeStatsStockRow stockRow,
                        out CandleRow stockCandle, out sourceTime, out columnIndex, out error);
                    appended = ok && AppendIfNew(stockWriter, in stockRow, sourceTime, lastSourceTime);
                    if (appended)
                        AppendCandle(candleWriter!, ref stockCandle, ingestPriority);
                    break;
                case ProtobufBatchWriter<TradeStatsFuturesRow> futuresWriter:
                    ok = TradeStatsHistoryParser.TryReadFuturesRow(
                        ref reader, columns.Length, out TradeStatsFuturesRow futuresRow,
                        out CandleRow futuresCandle, out sourceTime, out columnIndex, out error);
                    appended = ok && AppendIfNew(futuresWriter, in futuresRow, sourceTime, lastSourceTime);
                    if (appended)
                        AppendCandle(candleWriter!, ref futuresCandle, ingestPriority);
                    break;
                case ProtobufBatchWriter<ObStatsStockRow> obStatsStockWriter:
                    ok = ObStatsHistoryParser.TryReadStockRow(ref reader, columns.Length, secId,
                        out ObStatsStockRow obStatsStockRow, out sourceTime, out columnIndex, out error);
                    appended = ok && AppendIfNew(obStatsStockWriter, in obStatsStockRow, sourceTime, lastSourceTime);
                    break;
                case ProtobufBatchWriter<ObStatsFuturesRow> obStatsFuturesWriter:
                    ok = ObStatsHistoryParser.TryReadFuturesRow(ref reader, columns.Length, secId,
                        out ObStatsFuturesRow obStatsFuturesRow, out sourceTime, out columnIndex, out error);
                    appended = ok && AppendIfNew(obStatsFuturesWriter, in obStatsFuturesRow, sourceTime, lastSourceTime);
                    break;
                case ProtobufBatchWriter<OrderStatsStockRow> orderStatsWriter:
                    ok = OrderStatsHistoryParser.TryReadRow(ref reader, columns.Length, secId,
                        out OrderStatsStockRow orderStatsRow, out sourceTime, out columnIndex, out error);
                    appended = ok && AppendIfNew(orderStatsWriter, in orderStatsRow, sourceTime, lastSourceTime);
                    break;
                case ProtobufBatchWriter<Hi2StockRow> hi2StockWriter:
                    ok = Hi2HistoryParser.TryReadStockRow(ref reader, columns.Length, secId,
                        out Hi2StockRow hi2StockRow, out sourceTime, out columnIndex, out error);
                    appended = ok && AppendIfNew(hi2StockWriter, in hi2StockRow, sourceTime, lastSourceTime);
                    break;
                case ProtobufBatchWriter<Hi2FuturesRow> hi2FuturesWriter:
                    ok = Hi2HistoryParser.TryReadFuturesRow(ref reader, columns.Length, secId,
                        out Hi2FuturesRow hi2FuturesRow, out sourceTime, out columnIndex, out error);
                    appended = ok && AppendIfNew(hi2FuturesWriter, in hi2FuturesRow, sourceTime, lastSourceTime);
                    break;
                case ProtobufBatchWriter<MegaAlertsStockRow> megaAlertsStockWriter:
                    ok = MegaAlertsHistoryParser.TryReadStockRow(ref reader, columns.Length, secId,
                        out MegaAlertsStockRow megaAlertsStockRow, out sourceTime, out columnIndex, out error);
                    appended = ok && AppendIfNew(megaAlertsStockWriter, in megaAlertsStockRow, sourceTime, lastSourceTime);
                    break;
                case ProtobufBatchWriter<MegaAlertsFuturesRow> megaAlertsFuturesWriter:
                    ok = MegaAlertsHistoryParser.TryReadFuturesRow(ref reader, columns.Length, secId,
                        out MegaAlertsFuturesRow megaAlertsFuturesRow, out sourceTime, out columnIndex, out error);
                    appended = ok && AppendIfNew(megaAlertsFuturesWriter, in megaAlertsFuturesRow, sourceTime, lastSourceTime);
                    break;
                case ProtobufBatchWriter<FutoiRow> futoiWriter:
                    ok = FutoiHistoryParser.TryReadRow(ref reader, columns.Length,
                        out FutoiRow futoiRow, out sourceTime, out columnIndex, out error);
                    appended = ok && AppendIfNew(futoiWriter, in futoiRow, sourceTime, lastSourceTime);
                    break;
                case ProtobufBatchWriter<RealtimeOrderbookRow> orderbookWriter:
                    ok = OrderbookParser.TryReadRow(ref reader, columns.Length, secId,
                        out RealtimeOrderbookRow orderbookRow, out sourceTime, out columnIndex, out error);
                    if (ok)
                    {
                        if (state.MaxAcceptedSourceTime is DateTime snapshot && sourceTime != snapshot)
                            throw new InvalidOperationException("Строки стакана относятся к разным снимкам.");
                        ParseHelpersUtf8.AppendRow(orderbookWriter, in orderbookRow);
                        appended = true;
                    }
                    break;
                case ProtobufBatchWriter<CandleRow> candlesWriter:
                    ok = CandleHistoryParser.TryReadRow(ref reader, columns.Length, secId,
                        out CandleRow candleRow, out sourceTime, out columnIndex, out error);
                    appended = ok && (state.IsRealtimeCandles
                        ? sourceTime is DateTime begin && begin <= state.SourceTimeUpperBound
                            && (lastSourceTime is null || begin >= lastSourceTime.Value)
                        : IsNew(sourceTime, lastSourceTime));
                    if (appended)
                        AppendCandle(candlesWriter, ref candleRow, ingestPriority);
                    break;
                default:
                    throw new NotSupportedException($"Тип строки {typeof(TRow).Name} ещё не переведён.");
            }

            state.SetPageLastSourceTime(sourceTime);
            if (!ok)
            {
                int? failed = columnIndex > 0 ? columnIndex - 1 : null;
                string? name = failed is int index && index < columns.Length ? columns[index] : null;
                ParseHelpersUtf8.RejectRow(
                    ref reader, rowDepth, state, rowIndex, sourceTime,
                    error ?? "Ошибка разбора строки.", failed, name);
                continue;
            }

            state.RecordParsedValidRow();
            if (appended)
                state.RecordAccepted(sourceTime);
        }
        return rowIndex;
    }

    private static bool IsNew(DateTime? sourceTime, DateTime? lastSourceTime)
        => lastSourceTime is not DateTime last || sourceTime is not DateTime time || time > last;

    private static bool AppendIfNew<
        [DynamicallyAccessedMembers(DynamicallyAccessedMemberTypes.All)] TRow>(
        ProtobufBatchWriter<TRow> writer, in TRow row, DateTime? sourceTime, DateTime? lastSourceTime)
        where TRow : struct
    {
        if (!IsNew(sourceTime, lastSourceTime))
            return false;
        ParseHelpersUtf8.AppendRow(writer, in row);
        return true;
    }

    private static void AppendCandle(
        ProtobufBatchWriter<CandleRow> candleWriter, ref CandleRow candle,
        uint ingestPriority)
    {
        candle.IngestPriority = ingestPriority;
        ParseHelpersUtf8.AppendRow(candleWriter, in candle);
    }

    private void RecordPageMetrics(
        MoexOperationTags operationTags, MoexReadState state,
        bool isHistoryPagination, bool succeeded)
    {
        if (isHistoryPagination)
            MoexMetrics.PagesReceived.Add(
                1,
                new KeyValuePair<string, object?>(MoexTelemetryAttributes.Source, operationTags.Source),
                new KeyValuePair<string, object?>(MoexTelemetryAttributes.DataKind, operationTags.DataKind),
                new KeyValuePair<string, object?>(MoexTelemetryAttributes.Market, operationTags.Market));
        state.RecordReceivedMetrics();
        state.RecordSkippedDiagnostics();
        if (succeeded)
            MoexMetrics.RecordOperationSuccess(in operationTags, state.LastPageElapsed.TotalSeconds);
    }

    private static string FormatDate(DateOnly date) => date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);

    internal static bool IsRecoverableReadFailure(Exception exception)
    {
        if (exception is OperationCanceledException) return false;
        if (exception is MoexTimeoutException) return true;
        if (exception is HttpRequestException requestException)
            return requestException.HttpRequestError is HttpRequestError.ConnectionError
                or HttpRequestError.NameResolutionError or HttpRequestError.ResponseEnded;
        return exception is MoexHttpStatusException statusException
            && statusException.ErrorCategory is MoexErrorTypes.ServerError or MoexErrorTypes.RateLimit;
    }
}
