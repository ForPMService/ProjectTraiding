using ProjectTraiding.Moex.DataFormats;
using ProjectTraiding.Moex.Infrastructure.Telemetry;
using ProjectTraiding.Moex.Series;
using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Globalization;

namespace ProjectTraiding.Moex.Requests;

/// <summary>
/// Формирует относительные методы MOEX и принадлежащие конкретным сценариям параметры запроса.
/// </summary>
public static class MoexRequestBuilder
{
    private static readonly IReadOnlyDictionary<string, string> TradesStockDefaults =
        new ReadOnlyDictionary<string, string>(
            AddTradesDefaults(
                new Dictionary<string, string>(3),
                MoexColumnSets.TradesStockColumnsParam));

    private static readonly IReadOnlyDictionary<string, string> TradesFuturesDefaults =
        new ReadOnlyDictionary<string, string>(
            AddTradesDefaults(
                new Dictionary<string, string>(3),
                MoexColumnSets.TradesFuturesColumnsParam));

    /// <summary>Постоянные параметры штатного запроса стакана.</summary>
    /// <remarks>Набор создан один раз и защищён read-only обёрткой; изменять его нельзя.</remarks>
    public static IReadOnlyDictionary<string, string> OrderbookQueryParams { get; } =
        new ReadOnlyDictionary<string, string>(new Dictionary<string, string>(3)
        {
            ["iss.meta"] = "off",
            ["iss.only"] = "orderbook",
            ["orderbook.columns"] = MoexColumnSets.OrderbookColumnsParam,
        });

    /// <summary>Постоянные параметры диагностического снимка securities одного инструмента.</summary>
    /// <remarks>Диагностический ответ не ограничивается колонками.</remarks>
    public static IReadOnlyDictionary<string, string> SecuritiesQueryParams { get; } =
        new ReadOnlyDictionary<string, string>(new Dictionary<string, string>(2)
        {
            ["iss.only"] = "securities",
            ["iss.meta"] = "off",
        });

    /// <summary>Постоянные параметры диагностического снимка marketdata одного инструмента.</summary>
    /// <remarks>Диагностический ответ не ограничивается колонками.</remarks>
    public static IReadOnlyDictionary<string, string> MarketdataQueryParams { get; } =
        new ReadOnlyDictionary<string, string>(new Dictionary<string, string>(2)
        {
            ["iss.only"] = "marketdata",
            ["iss.meta"] = "off",
        });

    private static readonly IReadOnlyDictionary<string, string> CatalogStockQueryParams =
        new ReadOnlyDictionary<string, string>(new Dictionary<string, string>(2)
        {
            ["iss.meta"] = "off",
            ["securities.columns"] = MoexColumnSets.SecuritiesStockColumnsParam,
        });

    private static readonly IReadOnlyDictionary<string, string> CatalogFuturesQueryParams =
        new ReadOnlyDictionary<string, string>(new Dictionary<string, string>(2)
        {
            ["iss.meta"] = "off",
            ["securities.columns"] = MoexColumnSets.SecuritiesFuturesColumnsParam,
        });

    /// <summary>
    /// Формирует относительный метод по шаблону существующей декларации серии.
    /// Переданный регистр тикера и доски сохраняется без изменений.
    /// </summary>
    public static string CreateSeriesMethod(MoexSeriesSpec spec, string secId, string? boardId = null)
    {
        ArgumentNullException.ThrowIfNull(spec);

        if (boardId is null)
            return string.Format(CultureInfo.InvariantCulture, spec.MethodTemplate, secId);

        return string.Format(CultureInfo.InvariantCulture, spec.MethodTemplate, secId, boardId);
    }

    /// <summary>
    /// Создаёт отдельный изменяемый словарь исторического запроса с датами в формате yyyy-MM-dd.
    /// </summary>
    /// <remarks>Словарь принадлежит вызывающему коду и может дополняться курсором между страницами.</remarks>
    public static Dictionary<string, string> CreateHistoryQuery(
        MoexSeriesSpec spec,
        DateOnly from,
        DateOnly till)
    {
        ArgumentNullException.ThrowIfNull(spec);

        string fromText = FormatDate(from);
        string tillText = from == till || spec.Pagination == PaginationKind.DaySplit
            ? fromText
            : FormatDate(till);

        return CreateSeriesRangeQuery(spec, fromText, tillText);
    }

    /// <summary>
    /// Создаёт изменяемый словарь запроса диапазона, сохраняя переданные строки дат без преобразования.
    /// </summary>
    /// <remarks>Словарь принадлежит вызывающему коду, который управляет страницами и дневным диапазоном.</remarks>
    public static Dictionary<string, string> CreateSeriesRangeQuery(
        MoexSeriesSpec spec,
        string from,
        string till)
    {
        ArgumentNullException.ThrowIfNull(spec);

        switch (spec.Pagination)
        {
            case PaginationKind.Cursor:
                return new Dictionary<string, string>(5)
                {
                    ["from"] = from,
                    ["till"] = till,
                    ["iss.meta"] = "off",
                    ["iss.only"] = "data,data.cursor",
                    ["data.columns"] = spec.ColumnsParam,
                };
            case PaginationKind.FixedPage:
                if (spec.CandleInterval is not int interval)
                {
                    throw new InvalidOperationException(
                        $"Декларация {spec.DataKind}/{spec.Market} не содержит интервал свечей.");
                }

                return CreateCandlesQuery(from, till, interval, spec.ColumnsParam);
            case PaginationKind.DaySplit:
                return new Dictionary<string, string>(3)
                {
                    ["from"] = from,
                    ["till"] = till,
                    ["iss.meta"] = "off",
                };
            default:
                throw new NotSupportedException($"Неизвестный тип пагинации {spec.Pagination}.");
        }
    }

    /// <summary>
    /// Формирует read-only запрос последней публикации для TradeStats, OBStats, OrderStats или FUTOI.
    /// </summary>
    /// <remarks>
    /// Параметр latest=1 запрашивает последнюю опубликованную запись за дату. Для FUTOI одна публикация
    /// может содержать несколько строк, например по группам FIZ и YUR. Результат защищён read-only обёрткой.
    /// </remarks>
    public static IReadOnlyDictionary<string, string> CreateLatestQuery(MoexSeriesSpec spec, DateOnly date)
    {
        ArgumentNullException.ThrowIfNull(spec);

        if (spec.DataKind is not ("tradestats" or "obstats" or "orderstats" or "futoi"))
        {
            throw new ArgumentException(
                $"Запрос последней публикации не поддерживается для {spec.DataKind}.",
                nameof(spec));
        }

        Dictionary<string, string> query = CreateHistoryQuery(spec, date, date);
        query["latest"] = "1";
        if (spec.Pagination == PaginationKind.Cursor)
            query["iss.only"] = "data";
        return new ReadOnlyDictionary<string, string>(query);
    }

    /// <summary>
    /// Создаёт параметры запроса свечей с датами, подготовленными вызывающей стороной.
    /// </summary>
    /// <remarks>
    /// Если columnsParam равен null, фильтр свечных колонок не добавляется: диагностика сохраняет полный ответ.
    /// </remarks>
    public static Dictionary<string, string> CreateCandlesQuery(
        string from,
        string till,
        int interval,
        string? columnsParam)
    {
        Dictionary<string, string> query = new Dictionary<string, string>(columnsParam is null ? 5 : 6)
        {
            ["from"] = from,
            ["till"] = till,
            ["interval"] = interval.ToString(CultureInfo.InvariantCulture),
            ["iss.meta"] = "off",
            ["iss.only"] = "candles",
        };

        if (columnsParam is not null)
            query["candles.columns"] = columnsParam;

        return query;
    }

    /*
    /// <summary>
    /// Формирует параметры realtime-свечей с точностью до секунды и проверяет границы окна.
    /// </summary>
    public static Dictionary<string, string> CreateRealtimeCandlesQuery(
        DateTime from,
        DateTime till,
        int interval)
    {
        if (till < from)
        {
            string message = string.Format(
                CultureInfo.InvariantCulture,
                "Окно свечей пусто: till={0:yyyy-MM-dd HH:mm:ss} раньше from={1:yyyy-MM-dd HH:mm:ss}.",
                till,
                from);
            throw new ArgumentException(message, nameof(till));
        }

        return CreateCandlesQuery(
            from.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture),
            till.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture),
            interval,
            MoexColumnSets.CandlesColumnsParam);
    }
    */

    /// <summary>
    /// Формирует запрос realtime-свечей за текущую московскую дату с обратным порядком строк.
    /// </summary>
    public static Dictionary<string, string> CreateRealtimeLatestCandlesQuery(
        DateTime moscowNow,
        int interval)
    {
        string date = moscowNow.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
        Dictionary<string, string> query = CreateCandlesQuery(
            date,
            date,
            interval,
            MoexColumnSets.CandlesColumnsParam);
        query["iss.reverse"] = "1";
        return query;
    }

    /// <summary>
    /// Формирует метод снимка или секции инструмента на известном рынке MOEX.
    /// </summary>
    public static string CreateMarketMethod(string market, string secId, string? section)
    {
        string prefix = market switch
        {
            MoexMarkets.Stock => "/engines/stock/markets/shares/boards/TQBR/securities/",
            MoexMarkets.Futures => "/engines/futures/markets/forts/boards/RFUD/securities/",
            _ => throw new ArgumentOutOfRangeException(nameof(market), market, "Неизвестный рынок MOEX."),
        };

        string suffix = section switch
        {
            null => ".json",
            "trades" => "/trades.json",
            "orderbook" => "/orderbook.json",
            "candles" => "/candles.json",
            _ => throw new ArgumentOutOfRangeException(nameof(section), section, "Неизвестная секция MOEX."),
        };

        return prefix + secId + suffix;
    }

    /// <summary>
    /// Формирует параметры запроса сделок; при заданном словаре дополняет именно его, не создавая копию.
    /// </summary>
    /// <remarks>
    /// Без курсора и пользовательского словаря возвращается постоянный защищённый набор соответствующего рынка.
    /// </remarks>
    public static IReadOnlyDictionary<string, string> CreateTradesQuery(
        string market,
        long? afterTradeNo = null,
        Dictionary<string, string>? queryParams = null)
    {
        IReadOnlyDictionary<string, string> defaults = market switch
        {
            MoexMarkets.Stock => TradesStockDefaults,
            MoexMarkets.Futures => TradesFuturesDefaults,
            _ => throw new ArgumentOutOfRangeException(nameof(market), market, "Неизвестный рынок MOEX."),
        };

        if (afterTradeNo is null && queryParams is null)
            return defaults;

        queryParams ??= new Dictionary<string, string>(6);
        if (afterTradeNo is not null)
        {
            queryParams["tradeno"] = afterTradeNo.Value.ToString(CultureInfo.InvariantCulture);
            queryParams["next_trade"] = "1";
        }

        return AddTradesDefaults(
            queryParams,
            market == MoexMarkets.Stock
                ? MoexColumnSets.TradesStockColumnsParam
                : MoexColumnSets.TradesFuturesColumnsParam);
    }

    /// <summary>
    /// Возвращает метод каталога и защищённый набор колонок для карточек акций или фьючерсов.
    /// </summary>
    /// <remarks>Запрос намеренно не задаёт iss.only, чтобы источник мог вернуть блок marketdata.</remarks>
    public static (string Method, IReadOnlyDictionary<string, string> QueryParams) CreateCatalogRequest(string market)
    {
        return market switch
        {
            MoexMarkets.Stock => (
                "/engines/stock/markets/shares/boards/tqbr/securities.json",
                CatalogStockQueryParams),
            MoexMarkets.Futures => (
                "/engines/futures/markets/forts/boards/RFUD/securities.json",
                CatalogFuturesQueryParams),
            _ => throw new ArgumentOutOfRangeException(nameof(market), market, "Неизвестный рынок MOEX."),
        };
    }

    private static Dictionary<string, string> AddTradesDefaults(
        Dictionary<string, string> query,
        string columnsParam)
    {
        query.TryAdd("iss.meta", "off");
        query.TryAdd("iss.only", "trades");
        query.TryAdd("trades.columns", columnsParam);
        return query;
    }

    private static string FormatDate(DateOnly date)
    {
        return date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
    }
}
