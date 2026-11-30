using System.Text.Json;
using Microsoft.Extensions.Logging;
using ProjectTraiding.Moex.DataFormats;
using ProjectTraiding.Moex.Parsing;
using ProjectTraiding.Moex.Realtime.Receiver;
using ProjectTraiding.Moex.Series;
using ProjectTraiding.Moex.StorageBase.ClickHouse;

namespace ProjectTraiding.Moex.Realtime.Series;

/// <summary>Parses MOEX realtime response pages and applies their existing write rules.</summary>
public static class MoexRealtimeParser
{
    public static void ParseStockTrades(
        ReadOnlySpan<byte> body,
        string secid,
        ProtobufBatchWriter<RealtimeStockTradeRow>? writer,
        long? afterTradeNo,
        bool appendRows,
        ILogger logger,
        out int sourceRowsCount,
        out int acceptedRowsCount,
        out int rowFailuresCount,
        out DateTime lastTime,
        out long? lastTradeNo,
        out long? maxTradeNo,
        out DateTime? maxTradeNoTime,
        out Exception? maxTradeNoTimeFailure)
    {
        if (appendRows && writer is null)
            throw new ArgumentNullException(nameof(writer));

        DateOnly? sessionDate = ParseHelpersUtf8.ReadDataVersion(body, out Exception? sessionDateFailure);
        sourceRowsCount = 0;
        acceptedRowsCount = 0;
        rowFailuresCount = 0;
        lastTime = default;
        lastTradeNo = null;
        maxTradeNo = null;
        maxTradeNoTime = null;
        maxTradeNoTimeFailure = null;

        Utf8JsonReader reader = new(body);
        ParseHelpersUtf8.SkipToRootObject(ref reader, "trades");
        ParseHelpersUtf8.ReadTableDataArrayStart(
            ref reader, MoexColumnSets.TradesStock, "trades");
        ReadStockTradeRows(
            ref reader, writer, logger, secid, sessionDate, sessionDateFailure,
            afterTradeNo, appendRows, ref sourceRowsCount, ref acceptedRowsCount,
            ref rowFailuresCount, ref lastTime, ref lastTradeNo, ref maxTradeNo,
            ref maxTradeNoTime, ref maxTradeNoTimeFailure);
        ParseHelpersUtf8.ReadTableObjectEnd(ref reader, "trades");
        ReadResponseObjectEnd(ref reader);

        if (sessionDateFailure is not null && acceptedRowsCount > 0)
            acceptedRowsCount = 0;
    }

    public static void ParseFuturesTrades(
        ReadOnlySpan<byte> body,
        string secid,
        ProtobufBatchWriter<RealtimeFuturesTradeRow>? writer,
        long? afterTradeNo,
        bool appendRows,
        ILogger logger,
        out int sourceRowsCount,
        out int acceptedRowsCount,
        out int rowFailuresCount,
        out DateTime lastTime,
        out long? lastTradeNo,
        out long? maxTradeNo,
        out DateTime? maxTradeNoTime,
        out Exception? maxTradeNoTimeFailure)
    {
        if (appendRows && writer is null)
            throw new ArgumentNullException(nameof(writer));

        DateOnly? sessionDate = ParseHelpersUtf8.ReadDataVersion(body, out Exception? sessionDateFailure);
        sourceRowsCount = 0;
        acceptedRowsCount = 0;
        rowFailuresCount = 0;
        lastTime = default;
        lastTradeNo = null;
        maxTradeNo = null;
        maxTradeNoTime = null;
        maxTradeNoTimeFailure = null;

        Utf8JsonReader reader = new(body);
        ParseHelpersUtf8.SkipToRootObject(ref reader, "trades");
        ParseHelpersUtf8.ReadTableDataArrayStart(
            ref reader, MoexColumnSets.TradesFutures, "trades");
        ReadFuturesTradeRows(
            ref reader, writer, logger, secid, sessionDate, sessionDateFailure,
            afterTradeNo, appendRows, ref sourceRowsCount, ref acceptedRowsCount,
            ref rowFailuresCount, ref lastTime, ref lastTradeNo, ref maxTradeNo,
            ref maxTradeNoTime, ref maxTradeNoTimeFailure);
        ParseHelpersUtf8.ReadTableObjectEnd(ref reader, "trades");
        ReadResponseObjectEnd(ref reader);

        if (sessionDateFailure is not null && acceptedRowsCount > 0)
            acceptedRowsCount = 0;
    }

    public static void ParseOrderbook(
        ReadOnlySpan<byte> body,
        string secid,
        ProtobufBatchWriter<RealtimeOrderbookRow> writer,
        ILogger logger,
        out int sourceRowsCount,
        out int acceptedRowsCount,
        out int rowFailuresCount,
        out DateTime firstTime)
    {
        DateOnly? sessionDate = ParseHelpersUtf8.ReadDataVersion(body, out Exception? sessionDateFailure);
        sourceRowsCount = 0;
        acceptedRowsCount = 0;
        rowFailuresCount = 0;
        firstTime = default;

        Utf8JsonReader reader = new(body);
        ParseHelpersUtf8.SkipToRootObject(ref reader, "orderbook");
        ParseHelpersUtf8.ReadTableDataArrayStart(
            ref reader, MoexColumnSets.Orderbook, "orderbook");
        ReadOrderbookRows(
            ref reader, writer, logger, secid, sessionDate, sessionDateFailure,
            ref sourceRowsCount, ref acceptedRowsCount, ref rowFailuresCount, ref firstTime);
        ParseHelpersUtf8.ReadTableObjectEnd(ref reader, "orderbook");
        ReadResponseObjectEnd(ref reader);

        if (sessionDateFailure is not null && acceptedRowsCount > 0)
            acceptedRowsCount = 0;
    }

    public static void ParseCandles(
        ReadOnlySpan<byte> body,
        string secid,
        ProtobufBatchWriter<CandleRow> writer,
        DateTime now,
        DateTime? lastBegin,
        int interval,
        int start,
        ILogger logger,
        List<CandleRow>? acceptedCandles,
        out int sourceRowsCount,
        out int acceptedRowsCount,
        out int rowFailuresCount,
        out DateTime? maxAcceptedBegin)
    {
        sourceRowsCount = 0;
        acceptedRowsCount = 0;
        rowFailuresCount = 0;
        maxAcceptedBegin = null;

        Utf8JsonReader reader = new(body);
        ParseHelpersUtf8.SkipToRootObject(ref reader, "candles");
        ParseHelpersUtf8.ReadTableDataArrayStart(
            ref reader, MoexColumnSets.Candles, "candles");
        ReadCandleRows(
            ref reader, logger, writer, secid, interval, start, acceptedCandles,
            now, lastBegin, ref sourceRowsCount, ref acceptedRowsCount,
            ref rowFailuresCount, ref maxAcceptedBegin);
        ParseHelpersUtf8.ReadTableObjectEnd(ref reader, "candles");
        ReadResponseObjectEnd(ref reader);
    }

    private static void ReadResponseObjectEnd(ref Utf8JsonReader reader)
    {
        while (reader.Read())
        {
            if (reader.TokenType == JsonTokenType.EndObject)
                return;
            if (reader.TokenType == JsonTokenType.PropertyName)
                reader.Skip();
        }

        ParseHelpersUtf8.SchemaMismatch("Объект ответа MOEX не завершился EndObject.");
    }

    private static void ReadStockTradeRows(
        ref Utf8JsonReader reader,
        ProtobufBatchWriter<RealtimeStockTradeRow>? writer,
        ILogger logger,
        string secid,
        DateOnly? sessionDate,
        Exception? sessionDateFailure,
        long? afterTradeNo,
        bool appendRows,
        ref int sourceRowsCount,
        ref int acceptedRowsCount,
        ref int rowFailuresCount,
        ref DateTime lastTime,
        ref long? lastTradeNo,
        ref long? maxTradeNo,
        ref DateTime? maxTradeNoTime,
        ref Exception? maxTradeNoTimeFailure)
    {
        int rowIndex = 0;
        long? previousTradeNo = afterTradeNo;
        while (reader.Read() && reader.TokenType != JsonTokenType.EndArray)
        {
            int rowDepth = reader.CurrentDepth;
            sourceRowsCount++;
            if (reader.TokenType != JsonTokenType.StartArray)
            {
                MoexRealtimeReceiverLogMessages.RealtimeRowSkipped(
                    logger, secid, "trades", rowIndex,
                    $"Ожидалась строка-массив в data, получено {reader.TokenType}.");
                rowFailuresCount++;
                reader.Skip();
            }
            else if (!TradesParser.TryReadStockRow(
                ref reader, MoexColumnSets.TradesStock.Length, secid,
                out RealtimeStockTradeRow row, out DateTime? sourceTime,
                out int columnIndex, out string? error))
            {
                ParseHelpersUtf8.SkipRejectedRow(ref reader, rowDepth);
                MoexRealtimeReceiverLogMessages.RealtimeRowSkipped(
                    logger, secid, "trades", rowIndex,
                    error ?? $"Не удалось разобрать строку после колонки {columnIndex}.");
                rowFailuresCount++;
            }
            else
            {
                if (sessionDateFailure is not null && acceptedRowsCount == 0)
                {
                    MoexRealtimeReceiverLogMessages.RealtimeRowSkipped(
                        logger, secid, "trades", -1, sessionDateFailure.Message);
                    rowFailuresCount++;
                }
                if (appendRows && previousTradeNo is not null && row.TradeNo <= previousTradeNo.Value)
                {
                    throw new InvalidOperationException("Нарушен порядок номеров сделок.");
                }

                previousTradeNo = row.TradeNo;
                row.TradeSessionDate = sessionDate is DateOnly date
                    ? ToClickHouseDate(date)
                    : null;
                if (appendRows && sessionDateFailure is null)
                    writer!.Append(in row);
                acceptedRowsCount++;
                lastTime = sourceTime!.Value;
                lastTradeNo = row.TradeNo;
                if (maxTradeNo is null || row.TradeNo > maxTradeNo.Value)
                {
                    maxTradeNo = row.TradeNo;
                    maxTradeNoTime = sourceTime;
                    maxTradeNoTimeFailure = null;
                }
            }

            rowIndex++;
        }
    }

    private static void ReadFuturesTradeRows(
        ref Utf8JsonReader reader,
        ProtobufBatchWriter<RealtimeFuturesTradeRow>? writer,
        ILogger logger,
        string secid,
        DateOnly? sessionDate,
        Exception? sessionDateFailure,
        long? afterTradeNo,
        bool appendRows,
        ref int sourceRowsCount,
        ref int acceptedRowsCount,
        ref int rowFailuresCount,
        ref DateTime lastTime,
        ref long? lastTradeNo,
        ref long? maxTradeNo,
        ref DateTime? maxTradeNoTime,
        ref Exception? maxTradeNoTimeFailure)
    {
        int rowIndex = 0;
        long? previousTradeNo = afterTradeNo;
        while (reader.Read() && reader.TokenType != JsonTokenType.EndArray)
        {
            int rowDepth = reader.CurrentDepth;
            sourceRowsCount++;
            if (reader.TokenType != JsonTokenType.StartArray)
            {
                MoexRealtimeReceiverLogMessages.RealtimeRowSkipped(
                    logger, secid, "trades", rowIndex,
                    $"Ожидалась строка-массив в data, получено {reader.TokenType}.");
                rowFailuresCount++;
                reader.Skip();
            }
            else if (!TradesParser.TryReadFuturesRow(
                ref reader, MoexColumnSets.TradesFutures.Length, secid,
                out RealtimeFuturesTradeRow row, out DateTime? sourceTime,
                out int columnIndex, out string? error))
            {
                ParseHelpersUtf8.SkipRejectedRow(ref reader, rowDepth);
                MoexRealtimeReceiverLogMessages.RealtimeRowSkipped(
                    logger, secid, "trades", rowIndex,
                    error ?? $"Не удалось разобрать строку после колонки {columnIndex}.");
                rowFailuresCount++;
            }
            else
            {
                if (sessionDateFailure is not null && acceptedRowsCount == 0)
                {
                    MoexRealtimeReceiverLogMessages.RealtimeRowSkipped(
                        logger, secid, "trades", -1, sessionDateFailure.Message);
                    rowFailuresCount++;
                }
                if (appendRows && previousTradeNo is not null && row.TradeNo <= previousTradeNo.Value)
                {
                    throw new InvalidOperationException("Нарушен порядок номеров сделок.");
                }

                previousTradeNo = row.TradeNo;
                row.TradeSessionDate = sessionDate is DateOnly date
                    ? ToClickHouseDate(date)
                    : null;
                if (appendRows && sessionDateFailure is null)
                    writer!.Append(in row);
                acceptedRowsCount++;
                lastTime = sourceTime!.Value;
                lastTradeNo = row.TradeNo;
                if (maxTradeNo is null || row.TradeNo > maxTradeNo.Value)
                {
                    maxTradeNo = row.TradeNo;
                    maxTradeNoTime = sourceTime;
                    maxTradeNoTimeFailure = null;
                }
            }

            rowIndex++;
        }
    }

    private static void ReadOrderbookRows(
        ref Utf8JsonReader reader,
        ProtobufBatchWriter<RealtimeOrderbookRow> writer,
        ILogger logger,
        string secid,
        DateOnly? sessionDate,
        Exception? sessionDateFailure,
        ref int sourceRowsCount,
        ref int acceptedRowsCount,
        ref int rowFailuresCount,
        ref DateTime firstTime)
    {
        int rowIndex = 0;
        while (reader.Read() && reader.TokenType != JsonTokenType.EndArray)
        {
            int rowDepth = reader.CurrentDepth;
            sourceRowsCount++;
            if (reader.TokenType != JsonTokenType.StartArray)
            {
                MoexRealtimeReceiverLogMessages.RealtimeRowSkipped(
                    logger, secid, "orderbook", rowIndex,
                    $"Ожидалась строка-массив в data, получено {reader.TokenType}.");
                rowFailuresCount++;
                reader.Skip();
            }
            else if (!OrderbookParser.TryReadRow(
                ref reader, MoexColumnSets.Orderbook.Length, secid,
                out RealtimeOrderbookRow row, out DateTime? sourceTime,
                out int columnIndex, out string? error))
            {
                ParseHelpersUtf8.SkipRejectedRow(ref reader, rowDepth);
                MoexRealtimeReceiverLogMessages.RealtimeRowSkipped(
                    logger, secid, "orderbook", rowIndex,
                    error ?? $"Не удалось разобрать строку после колонки {columnIndex}.");
                rowFailuresCount++;
            }
            else
            {
                if (sessionDateFailure is not null && acceptedRowsCount == 0)
                {
                    MoexRealtimeReceiverLogMessages.RealtimeRowSkipped(
                        logger, secid, "orderbook", -1, sessionDateFailure.Message);
                    rowFailuresCount++;
                }

                row.TradeSessionDate = sessionDate is DateOnly date
                    ? ToClickHouseDate(date)
                    : null;
                if (acceptedRowsCount == 0)
                    firstTime = sourceTime!.Value;
                else if (firstTime != sourceTime!.Value)
                    throw new InvalidOperationException("Строки стакана относятся к разным снимкам.");
                if (sessionDateFailure is null)
                    writer.Append(in row);
                acceptedRowsCount++;
            }

            rowIndex++;
        }
    }

    private static void ReadCandleRows(
        ref Utf8JsonReader reader,
        ILogger logger,
        ProtobufBatchWriter<CandleRow> writer,
        string secid,
        int interval,
        int start,
        List<CandleRow>? acceptedCandles,
        DateTime now,
        DateTime? lastBegin,
        ref int sourceRowsCount,
        ref int acceptedRowsCount,
        ref int rowFailuresCount,
        ref DateTime? maxAcceptedBegin)
    {
        while (reader.Read() && reader.TokenType != JsonTokenType.EndArray)
        {
            int rowDepth = reader.CurrentDepth;
            if (reader.TokenType != JsonTokenType.StartArray)
            {
                MoexRealtimeReceiverLogMessages.CandleRowSkipped(
                    logger, secid, "candles", interval,
                    checked(start + sourceRowsCount),
                    $"Ожидалась строка-массив в data, получено {reader.TokenType}.");
                rowFailuresCount++;
                reader.Skip();
            }
            else if (!CandleHistoryParser.TryReadRow(
                ref reader, MoexColumnSets.Candles.Length, secid,
                out CandleRow row, out DateTime? sourceTime,
                out int columnIndex, out string? error))
            {
                ParseHelpersUtf8.SkipRejectedRow(ref reader, rowDepth);
                MoexRealtimeReceiverLogMessages.CandleRowSkipped(
                    logger, secid, "candles", interval,
                    checked(start + sourceRowsCount),
                    error ?? $"Не удалось разобрать строку после колонки {columnIndex}.");
                rowFailuresCount++;
            }
            else
            {
                row.IngestPriority = 0;
                DateTime begin = sourceTime!.Value;
                if (begin <= now && (lastBegin is null || begin >= lastBegin.Value))
                {
                    writer.Append(in row);
                    if (acceptedCandles is not null)
                        acceptedCandles.Add(row);
                    acceptedRowsCount++;
                    if (maxAcceptedBegin is null || begin > maxAcceptedBegin.Value)
                        maxAcceptedBegin = begin;
                }
            }

            sourceRowsCount++;
        }
    }

    private static uint? ToClickHouseDate(DateOnly date)
    {
        int epochDayNumber = DateOnly.FromDateTime(DateTime.UnixEpoch).DayNumber;
        return checked((uint)(date.DayNumber - epochDayNumber));
    }
}
