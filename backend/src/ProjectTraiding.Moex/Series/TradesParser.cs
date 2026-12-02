using System.Text.Json;
using ProjectTraiding.Moex.Parsing;
using ProjectTraiding.Moex.StorageBase.ClickHouse;

namespace ProjectTraiding.Moex.Series;

internal static class TradesParser
{
    internal static bool TryReadStockRow(
        ref Utf8JsonReader reader,
        int columnCount,
        string secId,
        out RealtimeStockTradeRow row,
        out DateTime? sourceTime,
        out int columnIndex,
        out string? error)
    {
        row = default;
        sourceTime = null;
        columnIndex = 0;
        error = null;

        long? tradeNo = null;
        TimeOnly? tradeTime = null;
        double? price = null;
        long? quantity = null;
        string? period = null;
        double? value = null;
        string? boardId = null;
        ulong? systime = null;
        string? buySell = null;
        int? decimals = null;
        string? tradingSession = null;
        DateOnly? tradeDate = null;
        DateOnly? tradeSessionDate = null;

        if (!(ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out tradeNo, out error)
            && ParseHelpersUtf8.TryNextTime(ref reader, ref columnIndex, out tradeTime, out error)
            && ParseHelpersUtf8.TryNextStringToken(ref reader, ref columnIndex, out error)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out price, out error)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out quantity, out error)
            && ParseHelpersUtf8.TryNextString(ref reader, ref columnIndex, out period, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out value, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextString(ref reader, ref columnIndex, out boardId, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextSystime(ref reader, ref columnIndex, out systime, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextString(ref reader, ref columnIndex, out buySell, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out decimals, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextString(ref reader, ref columnIndex, out tradingSession, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDate(ref reader, ref columnIndex, out tradeDate, out error)
            && ParseHelpersUtf8.TryNextDate(ref reader, ref columnIndex, out tradeSessionDate, out error)))
        {
            if (tradeDate.HasValue && tradeTime.HasValue)
                sourceTime = tradeDate.Value.ToDateTime(tradeTime.Value, DateTimeKind.Unspecified);
            return false;
        }

        sourceTime = tradeDate!.Value.ToDateTime(tradeTime!.Value, DateTimeKind.Unspecified);
        if (!ParseHelpersUtf8.TryRowEnd(ref reader, ref columnIndex, columnCount, out error))
            return false;
        int tradeSessionDateDays = tradeSessionDate!.Value.DayNumber
            - DateOnly.FromDateTime(DateTime.UnixEpoch).DayNumber;
        if (tradeSessionDateDays < 0 || tradeSessionDateDays > 65535)
        {
            error = "TRADE_SESSION_DATE не представима типом ClickHouse Date.";
            return false;
        }
        if (string.IsNullOrWhiteSpace(secId))
        {
            error = "Запись сделок отвергнута: secid пуст.";
            return false;
        }
        if (tradeNo is not long tradeNoValue)
        {
            error = "Сделка отвергнута: TRADENO пуст.";
            return false;
        }
        if (!CandleDateTime64.TryToUnixWholeSeconds(sourceTime.Value, out ulong sourceUnixTime))
        {
            error = "[trades] Не удалось преобразовать время сделки в Unix-время.";
            return false;
        }

        row = new RealtimeStockTradeRow
        {
            Secid = secId,
            SourceTime = sourceUnixTime,
            TradeNo = tradeNoValue,
            BoardId = boardId,
            Price = price,
            Quantity = quantity,
            Value = value,
            Period = period,
            BuySell = buySell,
            Decimals = decimals,
            TradingSession = tradingSession,
            TradeSessionDate = (uint)tradeSessionDateDays,
            Systime = systime,
        };
        return true;
    }

    internal static bool TryReadFuturesRow(
        ref Utf8JsonReader reader,
        int columnCount,
        string secId,
        out RealtimeFuturesTradeRow row,
        out DateTime? sourceTime,
        out int columnIndex,
        out string? error)
    {
        row = default;
        sourceTime = null;
        columnIndex = 0;
        error = null;

        long? tradeNo = null;
        string? boardName = null;
        DateOnly? tradeDate = null;
        DateOnly? tradeSessionDate = null;
        TimeOnly? tradeTime = null;
        double? price = null;
        long? quantity = null;
        ulong? systime = null;
        long? recNo = null;
        long? openPosition = null;
        int? offMarketDeal = null;
        string? buySell = null;

        if (!(ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out tradeNo, out error)
            && ParseHelpersUtf8.TryNextString(ref reader, ref columnIndex, out boardName, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextStringToken(ref reader, ref columnIndex, out error)
            && ParseHelpersUtf8.TryNextDate(ref reader, ref columnIndex, out tradeDate, out error)
            && ParseHelpersUtf8.TryNextTime(ref reader, ref columnIndex, out tradeTime, out error)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out price, out error)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out quantity, out error)
            && ParseHelpersUtf8.TryNextSystime(ref reader, ref columnIndex, out systime, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out recNo, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out openPosition, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out offMarketDeal, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextString(ref reader, ref columnIndex, out buySell, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDate(ref reader, ref columnIndex, out tradeSessionDate, out error)))
        {
            if (tradeDate.HasValue && tradeTime.HasValue)
                sourceTime = tradeDate.Value.ToDateTime(tradeTime.Value, DateTimeKind.Unspecified);
            return false;
        }

        sourceTime = tradeDate!.Value.ToDateTime(tradeTime!.Value, DateTimeKind.Unspecified);
        if (!ParseHelpersUtf8.TryRowEnd(ref reader, ref columnIndex, columnCount, out error))
            return false;
        int tradeSessionDateDays = tradeSessionDate!.Value.DayNumber
            - DateOnly.FromDateTime(DateTime.UnixEpoch).DayNumber;
        if (tradeSessionDateDays < 0 || tradeSessionDateDays > 65535)
        {
            error = "TRADE_SESSION_DATE не представима типом ClickHouse Date.";
            return false;
        }
        if (string.IsNullOrWhiteSpace(secId))
        {
            error = "Запись сделок отвергнута: secid пуст.";
            return false;
        }
        if (tradeNo is not long tradeNoValue)
        {
            error = "Сделка отвергнута: TRADENO пуст.";
            return false;
        }
        if (!CandleDateTime64.TryToUnixWholeSeconds(sourceTime.Value, out ulong sourceUnixTime))
        {
            error = "[trades] Не удалось преобразовать время сделки в Unix-время.";
            return false;
        }

        row = new RealtimeFuturesTradeRow
        {
            Secid = secId,
            SourceTime = sourceUnixTime,
            TradeNo = tradeNoValue,
            BoardName = boardName,
            Price = price,
            Quantity = quantity,
            RecNo = recNo,
            OpenPosition = openPosition,
            OffMarketDeal = offMarketDeal,
            BuySell = buySell,
            TradeSessionDate = (uint)tradeSessionDateDays,
            Systime = systime,
        };
        return true;
    }
}
