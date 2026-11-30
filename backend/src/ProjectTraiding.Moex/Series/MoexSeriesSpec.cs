using System.Collections.Generic;
using System.Collections.Immutable;

namespace ProjectTraiding.Moex.Series;

public enum PaginationKind
{
    Cursor,
    DaySplit,
    FixedPage,
    None,
}

public sealed class MoexSeriesSpec
{
    public required string DataKind { get; init; }
    public required string Market { get; init; }
    public required string MethodTemplate { get; init; }
    public required string RootKey { get; init; }
    public required ImmutableArray<string> InputColumns { get; init; }
    public required string Table { get; init; }
    public required IReadOnlyList<string> Columns { get; init; }
    public required PaginationKind Pagination { get; init; }

    // Код свечного интервала MOEX (1, 10, 60, 24); у остальных рядов пуст.
    public int? CandleInterval { get; init; }

    private string? _columnsParam;

    /// <summary>
    /// Cached HTTP columns parameter, built from the ordered input column names.
    /// </summary>
    public string ColumnsParam => _columnsParam ??= BuildColumnsParam();

    private string BuildColumnsParam()
    {
        return string.Join(',', InputColumns);
    }
}
