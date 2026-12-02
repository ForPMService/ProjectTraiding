using System.Globalization;
using System.Text.Json;
using ProjectTraiding.Moex.Parsing;
using ProjectTraiding.Moex.StorageBase.ClickHouse;

namespace ProjectTraiding.Moex.Series;

internal static class OrderbookParser
{
    internal static bool TryReadRow(
        ref Utf8JsonReader reader,
        int columnCount,
        string secId,
        out RealtimeOrderbookRow row,
        out DateTime? sourceTime,
        out int columnIndex,
        out string? error)
    {
        row = default;
        sourceTime = null;
        columnIndex = 0;
        error = null;

        string? boardId = null;
        string? buySell = null;
        double? price = null;
        long? quantity = null;
        long? seqNum = null;
        long? decimals = null;

        if (!(ParseHelpersUtf8.TryNextString(ref reader, ref columnIndex, out boardId, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextStringToken(ref reader, ref columnIndex, out error)
            && ParseHelpersUtf8.TryNextString(ref reader, ref columnIndex, out buySell, out error)
            && ParseHelpersUtf8.TryNextDouble(ref reader, ref columnIndex, out price, out error)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out quantity, out error)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out seqNum, out error)
            && ParseHelpersUtf8.TryNextStringToken(ref reader, ref columnIndex, out error, allowNull: true)
            && ParseHelpersUtf8.TryNextLong(ref reader, ref columnIndex, out decimals, out error, allowNull: true)))
        {
            return false;
        }

        if (!TryReadSnapshotTime(seqNum, out DateTime snapshotTime, out error))
            return false;
        sourceTime = snapshotTime;
        if (!CandleDateTime64.TryToUnixWholeSeconds(snapshotTime, out ulong sourceUnixTime))
        {
            error = "Строка стакана отвергнута: SEQNUM не является допустимым временем.";
            return false;
        }
        if (!ParseHelpersUtf8.TryRowEnd(ref reader, ref columnIndex, columnCount, out error))
            return false;
        if (string.IsNullOrWhiteSpace(secId))
        {
            error = "Запись стакана отвергнута: secid пуст.";
            return false;
        }
        if (string.IsNullOrWhiteSpace(buySell))
        {
            error = "Строка стакана отвергнута: BUYSELL пуст.";
            return false;
        }
        if (price is not double priceValue)
        {
            error = "Строка стакана отвергнута: PRICE пуст.";
            return false;
        }

        row = new RealtimeOrderbookRow
        {
            Secid = secId,
            SourceTime = sourceUnixTime,
            BuySell = buySell,
            Price = priceValue,
            BoardId = boardId,
            Quantity = quantity,
            Decimals = decimals,
        };
        return true;
    }

    private static bool TryReadSnapshotTime(
        long? sequenceNumber,
        out DateTime snapshotTime,
        out string? error)
    {
        snapshotTime = default;
        error = null;
        if (sequenceNumber is not long value || value <= 0)
        {
            error = "Строка стакана отвергнута: SEQNUM пуст.";
            return false;
        }
        if (value < 10_000_000_000_000L || value > 99_999_999_999_999L)
        {
            error = string.Format(
                CultureInfo.InvariantCulture,
                "Строка стакана отвергнута: SEQNUM='{0}' не в форме YYYYMMDDHHmmss.",
                value);
            return false;
        }

        long remaining = value;
        int second = (int)(remaining % 100);
        remaining /= 100;
        int minute = (int)(remaining % 100);
        remaining /= 100;
        int hour = (int)(remaining % 100);
        remaining /= 100;
        int day = (int)(remaining % 100);
        remaining /= 100;
        int month = (int)(remaining % 100);
        int year = (int)(remaining / 100);

        if (year < 1 || year > 9999 || month < 1 || month > 12)
        {
            error = "Строка стакана отвергнута: SEQNUM содержит недопустимый год или месяц.";
            return false;
        }
        if (day < 1 || day > DateTime.DaysInMonth(year, month))
        {
            error = "Строка стакана отвергнута: SEQNUM содержит недопустимый день месяца.";
            return false;
        }
        if (hour > 23 || minute > 59 || second > 59)
        {
            error = "Строка стакана отвергнута: SEQNUM содержит недопустимое время суток.";
            return false;
        }

        snapshotTime = new DateTime(
            year, month, day, hour, minute, second, DateTimeKind.Unspecified);
        return true;
    }
}
