using System.Text.Json;
using ProjectTraiding.Moex.Parsing;
using ProjectTraiding.Moex.StorageBase.ClickHouse;

namespace ProjectTraiding.Moex.Series;

/// <summary>
/// Разбирает одну строку TradeStats. На входе reader стоит на StartArray строки;
/// проверка входных колонок и начала строки выполняется вызывающим кодом.
/// При успехе reader стоит на EndArray строки, при отказе из-за лишней ячейки — на лишнем токене.
/// Запись выполняет вызывающий код.
/// columnIndex — число предпринятых чтений (индекс ошибочной колонки: columnIndex - 1).
/// SourceTime структуры не заполняется: разобранное московское время возвращается отдельно.
/// </summary>
public static class TradeStatsHistoryParser
{
    private const string RootKey = "tradestats";

    internal static bool TryReadStockRow(
        ref Utf8JsonReader reader,
        int columnCount,
        out TradeStatsStockRow row,
        out CandleRow candle,
        out DateTime? sourceTime,
        out int columnIndex,
        out string? error)
    {
        row = default;
        candle = default;
        sourceTime = null;
        columnIndex = 0;
        error = null;
        DateOnly? date = null;
        TimeOnly? time = null;

        if (!(ParseHelpersUtf8.TryNextDate(ref reader, ref columnIndex, out date, out error)
            && ParseHelpersUtf8.TryNextTime(ref reader, ref columnIndex, out time, out error)
            && ParseHelpersUtf8.TryNextString(ref reader, ref columnIndex, out string? secid, out error)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prOpen, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prHigh, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prLow, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prClose, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prStd, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out int? vol, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? val, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out int? trades, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prVwap, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prChange, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out int? tradesB, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out int? tradesS, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? valB, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? valS, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out long? volB, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out long? volS, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? disb, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prVwapB, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prVwapS, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextSystime(ref reader, ref columnIndex, out ulong? systime, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out int? secPrOpen, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out int? secPrHigh, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out int? secPrLow, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out int? secPrClose, out error, allowNull: true)))
        {
            if (date.HasValue && time.HasValue)
                sourceTime = date.Value.ToDateTime(time.Value, DateTimeKind.Unspecified);
            return false;
        }

        sourceTime = date!.Value.ToDateTime(time!.Value, DateTimeKind.Unspecified);
        if (!ParseHelpersUtf8.TryRowEnd(ref reader, ref columnIndex, columnCount, out error))
            return false;
        if (!CandleDateTime64.TryToUnixWholeSeconds(sourceTime.Value, out ulong sourceUnixTime))
        {
            error = $"[{RootKey}] Не удалось преобразовать время начала строки Stock в Unix-время.";
            return false;
        }

        if (sourceTime.Value > DateTime.MaxValue.AddMinutes(-4).AddSeconds(-59))
        {
            error = $"[{RootKey}] Время окончания свечи Stock выходит за диапазон DateTime.";
            return false;
        }

        DateTime endTime = sourceTime.Value.AddMinutes(4).AddSeconds(59);
        if (!CandleDateTime64.TryToUnixWholeSeconds(endTime, out ulong endUnixTime))
        {
            error = $"[{RootKey}] Не удалось преобразовать время окончания свечи Stock в Unix-время.";
            return false;
        }

        row = new TradeStatsStockRow
        {
            Secid = secid!,
            SourceTime = sourceUnixTime,
            PrStd = prStd,
            Trades = trades,
            PrVwap = prVwap,
            PrChange = prChange,
            TradesB = tradesB,
            TradesS = tradesS,
            ValB = valB,
            ValS = valS,
            VolB = volB,
            VolS = volS,
            Disb = disb,
            PrVwapB = prVwapB,
            PrVwapS = prVwapS,
            Systime = systime,
            SecPrOpen = secPrOpen,
            SecPrHigh = secPrHigh,
            SecPrLow = secPrLow,
            SecPrClose = secPrClose,
        };
        candle = new CandleRow
        {
            Secid = secid!,
            Begin = sourceUnixTime,
            Open = prOpen,
            Close = prClose,
            High = prHigh,
            Low = prLow,
            Value = val,
            Volume = vol,
            End = endUnixTime,
        };
        return true;
    }

    internal static bool TryReadFuturesRow(
        ref Utf8JsonReader reader,
        int columnCount,
        out TradeStatsFuturesRow row,
        out CandleRow candle,
        out DateTime? sourceTime,
        out int columnIndex,
        out string? error)
    {
        row = default;
        candle = default;
        sourceTime = null;
        columnIndex = 0;
        error = null;
        DateOnly? date = null;
        TimeOnly? time = null;

        if (!(ParseHelpersUtf8.TryNextDate(ref reader, ref columnIndex, out date, out error)
            && ParseHelpersUtf8.TryNextTime(ref reader, ref columnIndex, out time, out error)
            && ParseHelpersUtf8.TryNextString(ref reader, ref columnIndex, out string? secid, out error)
            && ParseHelpersUtf8.TryNextString(ref reader, ref columnIndex, out string? assetCode, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prOpen, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prHigh, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prLow, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prClose, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prStd, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out long? vol, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out long? val, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out int? trades, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prVwap, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prChange, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out int? tradesB, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out int? tradesS, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? valB, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? valS, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out long? volB, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out long? volS, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? disb, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prVwapB, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? prVwapS, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out double? im, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out long? oiOpen, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out long? oiHigh, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out long? oiLow, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out long? oiClose, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out int? secPrOpen, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out int? secPrHigh, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out int? secPrLow, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextInt(ref reader, ref columnIndex, out int? secPrClose, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextSystime(ref reader, ref columnIndex, out ulong? systime, out error, allowNull: true)))
        {
            if (date.HasValue && time.HasValue)
                sourceTime = date.Value.ToDateTime(time.Value, DateTimeKind.Unspecified);
            return false;
        }

        sourceTime = date!.Value.ToDateTime(time!.Value, DateTimeKind.Unspecified);
        if (!ParseHelpersUtf8.TryRowEnd(ref reader, ref columnIndex, columnCount, out error))
            return false;
        if (!CandleDateTime64.TryToUnixWholeSeconds(sourceTime.Value, out ulong sourceUnixTime))
        {
            error = $"[{RootKey}] Не удалось преобразовать время начала строки Futures в Unix-время.";
            return false;
        }

        if (sourceTime.Value > DateTime.MaxValue.AddMinutes(-4).AddSeconds(-59))
        {
            error = $"[{RootKey}] Время окончания свечи Futures выходит за диапазон DateTime.";
            return false;
        }

        DateTime endTime = sourceTime.Value.AddMinutes(4).AddSeconds(59);
        if (!CandleDateTime64.TryToUnixWholeSeconds(endTime, out ulong endUnixTime))
        {
            error = $"[{RootKey}] Не удалось преобразовать время окончания свечи Futures в Unix-время.";
            return false;
        }

        row = new TradeStatsFuturesRow
        {
            Secid = secid!,
            SourceTime = sourceUnixTime,
            AssetCode = assetCode,
            PrStd = prStd,
            Trades = trades,
            PrVwap = prVwap,
            PrChange = prChange,
            TradesB = tradesB,
            TradesS = tradesS,
            ValB = valB,
            ValS = valS,
            VolB = volB,
            VolS = volS,
            Disb = disb,
            PrVwapB = prVwapB,
            PrVwapS = prVwapS,
            Im = im,
            OiOpen = oiOpen,
            OiHigh = oiHigh,
            OiLow = oiLow,
            OiClose = oiClose,
            SecPrOpen = secPrOpen,
            SecPrHigh = secPrHigh,
            SecPrLow = secPrLow,
            SecPrClose = secPrClose,
            Systime = systime,
        };
        candle = new CandleRow
        {
            Secid = secid!,
            Begin = sourceUnixTime,
            Open = prOpen,
            Close = prClose,
            High = prHigh,
            Low = prLow,
            Value = val,
            Volume = vol,
            End = endUnixTime,
        };
        return true;
    }
}
