using ProjectTraiding.Moex.Contracts.Dto.Iss;
using ProjectTraiding.Moex.DataFormats;
using System.Text.Json;

namespace ProjectTraiding.Moex.Parsing
{
    /// <summary>
    /// Разбор карточек инструментов — паспортный блок securities из списочного ответа.
    /// </summary>
    public static class ParsingInstrumentCardUtf8
    {
        private const string RootKey = "securities";

        private static void ReadNextCardValue(
            ref Utf8JsonReader reader,
            int rowIndex,
            int columnIndex)
        {
            if (!reader.Read() || reader.TokenType == JsonTokenType.EndArray)
            {
                ParseHelpersUtf8.SchemaMismatch(
                    $"[{RootKey}] Строка {rowIndex}, колонка {columnIndex}: " +
                    "строка завершилась до ожидаемого значения.");
            }

            if (reader.TokenType is JsonTokenType.StartArray or JsonTokenType.StartObject)
            {
                ParseHelpersUtf8.SchemaMismatch(
                    $"[{RootKey}] Строка {rowIndex}, колонка {columnIndex}: " +
                    $"ожидалось скалярное значение, получено <{reader.TokenType}>.");
            }
        }

        private static string? ReadNextNullableString(
            ref Utf8JsonReader reader,
            int rowIndex,
            int columnIndex)
        {
            ReadNextCardValue(ref reader, rowIndex, columnIndex);
            string? value = ParseHelpersUtf8.ReadString(ref reader, out string? error);
            if (error is not null)
            {
                throw new InvalidOperationException(
                    $"[{RootKey}] Строка {rowIndex}, колонка {columnIndex}: {error}");
            }

            return value;
        }

        private static int? ReadNextNullableInt(
            ref Utf8JsonReader reader,
            int rowIndex,
            int columnIndex)
        {
            ReadNextCardValue(ref reader, rowIndex, columnIndex);
            int? value = ParseHelpersUtf8.ReadInt(ref reader, out string? error);
            if (error is not null)
            {
                throw new InvalidOperationException(
                    $"[{RootKey}] Строка {rowIndex}, колонка {columnIndex}: {error}");
            }

            return value;
        }

        private static long? ReadNextNullableLong(
            ref Utf8JsonReader reader,
            int rowIndex,
            int columnIndex)
        {
            ReadNextCardValue(ref reader, rowIndex, columnIndex);
            long? value = ParseHelpersUtf8.ReadLong(ref reader, out string? error);
            if (error is not null)
            {
                throw new InvalidOperationException(
                    $"[{RootKey}] Строка {rowIndex}, колонка {columnIndex}: {error}");
            }

            return value;
        }

        private static double? ReadNextNullableDouble(
            ref Utf8JsonReader reader,
            int rowIndex,
            int columnIndex)
        {
            ReadNextCardValue(ref reader, rowIndex, columnIndex);
            double? value = ParseHelpersUtf8.ReadDouble(ref reader, out string? error);
            if (error is not null)
            {
                throw new InvalidOperationException(
                    $"[{RootKey}] Строка {rowIndex}, колонка {columnIndex}: {error}");
            }

            return value;
        }

        private static void ExpectRowEnd(
            ref Utf8JsonReader reader,
            int rowIndex,
            int expectedColumnCount)
        {
            if (!reader.Read() || reader.TokenType != JsonTokenType.EndArray)
            {
                ParseHelpersUtf8.SchemaMismatch(
                    $"[{RootKey}] Строка {rowIndex}, колонка {expectedColumnCount}: " +
                    $"ожидался EndArray после {expectedColumnCount} значений, " +
                    $"получено {reader.TokenType}.");
            }
        }

        public static List<StockInstrumentCardDTO> ParseStockCards(ReadOnlySpan<byte> jsonBytes)
        {
            List<StockInstrumentCardDTO> list = new();
            Utf8JsonReader reader = new(jsonBytes);
            ParseHelpersUtf8.SkipToRootObject(ref reader, RootKey);

            bool foundColumns = false;
            bool foundData = false;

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
                        ref reader, MoexColumnSets.SecuritiesStock, RootKey);
                }
                else if (reader.ValueTextEquals("data"u8))
                {
                    if (!foundColumns)
                    {
                        ParseHelpersUtf8.SchemaMismatch(
                            $"[{RootKey}] Секция 'data' встретилась до 'columns'. " +
                            "Порядок columns → data обязателен.");
                    }

                    foundData = true;
                    ReadStockSecuritiesData(ref reader, list);
                }
                else
                {
                    reader.Skip();
                }
            }

            ParseHelpersUtf8.ValidateStructure(foundColumns, foundData, RootKey);
            return list;
        }

        private static void ReadStockSecuritiesData(
            ref Utf8JsonReader reader,
            List<StockInstrumentCardDTO> list)
        {
            ParseHelpersUtf8.ReadAndExpect(ref reader, JsonTokenType.StartArray, "data", RootKey);

            int rowIndex = 0;
            bool foundDataEnd = false;
            while (reader.Read())
            {
                if (reader.TokenType == JsonTokenType.EndArray)
                {
                    foundDataEnd = true;
                    break;
                }

                if (reader.TokenType != JsonTokenType.StartArray)
                {
                    ParseHelpersUtf8.SchemaMismatch(
                        $"[{RootKey}] Ожидалась строка-массив в data, получено {reader.TokenType}.");
                }

                string? secId = ReadNextNullableString(ref reader, rowIndex, 0);
                string? boardId = ReadNextNullableString(ref reader, rowIndex, 1);
                string? shortName = ReadNextNullableString(ref reader, rowIndex, 2);
                int? lotSize = ReadNextNullableInt(ref reader, rowIndex, 3);
                string? status = ReadNextNullableString(ref reader, rowIndex, 4);
                int? decimals = ReadNextNullableInt(ref reader, rowIndex, 5);
                string? secName = ReadNextNullableString(ref reader, rowIndex, 6);
                double? minStep = ReadNextNullableDouble(ref reader, rowIndex, 7);
                long? issueSize = ReadNextNullableLong(ref reader, rowIndex, 8);
                string? isin = ReadNextNullableString(ref reader, rowIndex, 9);
                string? currency = ReadNextNullableString(ref reader, rowIndex, 10);
                string? secType = ReadNextNullableString(ref reader, rowIndex, 11);
                int? listLevel = ReadNextNullableInt(ref reader, rowIndex, 12);

                ExpectRowEnd(ref reader, rowIndex, MoexColumnSets.SecuritiesStock.Length);

                list.Add(new StockInstrumentCardDTO
                {
                    SecId = secId,
                    BoardId = boardId,
                    ShortName = shortName,
                    LotSize = lotSize,
                    Status = status,
                    Decimals = decimals,
                    SecName = secName,
                    MinStep = minStep,
                    IssueSize = issueSize,
                    Isin = isin,
                    Currency = currency,
                    SecType = secType,
                    ListLevel = listLevel,
                });

                rowIndex++;
            }

            if (!foundDataEnd)
            {
                ParseHelpersUtf8.SchemaMismatch($"[{RootKey}] Ожидался EndArray у секции data.");
            }
        }

        public static List<FuturesInstrumentCardDTO> ParseFuturesCards(ReadOnlySpan<byte> jsonBytes)
        {
            List<FuturesInstrumentCardDTO> list = new();
            Utf8JsonReader reader = new(jsonBytes);
            ParseHelpersUtf8.SkipToRootObject(ref reader, RootKey);

            bool foundColumns = false;
            bool foundData = false;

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
                        ref reader, MoexColumnSets.SecuritiesFutures, RootKey);
                }
                else if (reader.ValueTextEquals("data"u8))
                {
                    if (!foundColumns)
                    {
                        ParseHelpersUtf8.SchemaMismatch(
                            $"[{RootKey}] Секция 'data' встретилась до 'columns'. " +
                            "Порядок columns → data обязателен.");
                    }

                    foundData = true;
                    ReadFuturesSecuritiesData(ref reader, list);
                }
                else
                {
                    reader.Skip();
                }
            }

            ParseHelpersUtf8.ValidateStructure(foundColumns, foundData, RootKey);
            return list;
        }

        private static void ReadFuturesSecuritiesData(
            ref Utf8JsonReader reader,
            List<FuturesInstrumentCardDTO> list)
        {
            ParseHelpersUtf8.ReadAndExpect(ref reader, JsonTokenType.StartArray, "data", RootKey);

            int rowIndex = 0;
            bool foundDataEnd = false;
            while (reader.Read())
            {
                if (reader.TokenType == JsonTokenType.EndArray)
                {
                    foundDataEnd = true;
                    break;
                }

                if (reader.TokenType != JsonTokenType.StartArray)
                {
                    ParseHelpersUtf8.SchemaMismatch(
                        $"[{RootKey}] Ожидалась строка-массив в data, получено {reader.TokenType}.");
                }

                string? secId = ReadNextNullableString(ref reader, rowIndex, 0);
                string? boardId = ReadNextNullableString(ref reader, rowIndex, 1);
                string? shortName = ReadNextNullableString(ref reader, rowIndex, 2);
                string? secName = ReadNextNullableString(ref reader, rowIndex, 3);
                int? decimals = ReadNextNullableInt(ref reader, rowIndex, 4);
                double? minStep = ReadNextNullableDouble(ref reader, rowIndex, 5);
                string? lastTradeDate = ReadNextNullableString(ref reader, rowIndex, 6);
                string? lastDelDate = ReadNextNullableString(ref reader, rowIndex, 7);
                string? secType = ReadNextNullableString(ref reader, rowIndex, 8);
                string? assetCode = ReadNextNullableString(ref reader, rowIndex, 9);
                int? lotVolume = ReadNextNullableInt(ref reader, rowIndex, 10);
                double? initialMargin = ReadNextNullableDouble(ref reader, rowIndex, 11);
                double? highLimit = ReadNextNullableDouble(ref reader, rowIndex, 12);
                double? lowLimit = ReadNextNullableDouble(ref reader, rowIndex, 13);
                double? stepPrice = ReadNextNullableDouble(ref reader, rowIndex, 14);
                double? buySellFee = ReadNextNullableDouble(ref reader, rowIndex, 15);

                ExpectRowEnd(ref reader, rowIndex, MoexColumnSets.SecuritiesFutures.Length);

                list.Add(new FuturesInstrumentCardDTO
                {
                    SecId = secId,
                    BoardId = boardId,
                    ShortName = shortName,
                    SecName = secName,
                    Decimals = decimals,
                    MinStep = minStep,
                    LastTradeDate = lastTradeDate,
                    LastDelDate = lastDelDate,
                    SecType = secType,
                    AssetCode = assetCode,
                    LotVolume = lotVolume,
                    InitialMargin = initialMargin,
                    HighLimit = highLimit,
                    LowLimit = lowLimit,
                    StepPrice = stepPrice,
                    BuySellFee = buySellFee,
                });

                rowIndex++;
            }

            if (!foundDataEnd)
            {
                ParseHelpersUtf8.SchemaMismatch($"[{RootKey}] Ожидался EndArray у секции data.");
            }
        }
    }
}
