using System;
using System.Buffers;
using System.Collections.Generic;
using System.Diagnostics.CodeAnalysis;
using System.Threading;
using System.Threading.Tasks;
using ProtoBuf;

namespace ProjectTraiding.Moex.StorageBase.ClickHouse;

/// <summary>
/// Собирает типизированные строки в одну length-delimited Protobuf-пачку для ClickHouse.
/// Экземпляр принадлежит одной операции; вызовы Append и FlushAsync не выполняются параллельно.
/// </summary>
// Аннотация нужна по trimming-контракту TypeModel.Measure<T>; сериализует сгенерированная модель.
public sealed class ProtobufBatchWriter<[DynamicallyAccessedMembers(DynamicallyAccessedMemberTypes.All)] TRow>
    where TRow : struct
{
    private readonly ClickHouseInsertExecutor _executor;
    private readonly string _table;
    private readonly IReadOnlyList<string> _columns;
    private readonly StorageInsertContext _insertContext;
    private readonly ArrayBufferWriter<byte> _buffer = new ArrayBufferWriter<byte>();
    private int _rowCount;
    private bool _isFaulted;

    public ProtobufBatchWriter(
        ClickHouseInsertExecutor executor,
        string table,
        IReadOnlyList<string> columns,
        StorageInsertContext insertContext)
    {
        ArgumentNullException.ThrowIfNull(executor);
        ArgumentException.ThrowIfNullOrWhiteSpace(table);
        ArgumentNullException.ThrowIfNull(columns);

        if (columns.Count == 0)
            throw new ArgumentException("At least one target column is required.", nameof(columns));

        _executor = executor;
        _table = table;
        _columns = columns;
        _insertContext = insertContext;
    }

    public int RowCount => _rowCount;

    public long TotalInsertedRows { get; private set; }

    public int WrittenBytes => _buffer.WrittenCount;

    public void Append(in TRow row)
    {
        if (_isFaulted)
            throw new InvalidOperationException("This Protobuf batch is unusable after a failed append or flush.");

        int nextRowCount = checked(_rowCount + 1);

        try
        {
            using (MeasureState<TRow> measured = MarketProtobufModel.Instance.Measure(row))
            {
                WriteVarint(checked((ulong)measured.Length));
                measured.Serialize(_buffer);
            }

            _rowCount = nextRowCount;
        }
        catch
        {
            // При ошибке Serialize могла записать часть сообщения; такую пачку нельзя отправлять.
            _isFaulted = true;
            throw;
        }
    }

    public async Task<long> FlushAsync(CancellationToken cancellationToken)
    {
        if (_isFaulted)
            throw new InvalidOperationException("This Protobuf batch is unusable after a failed append or flush.");

        if (_rowCount == 0)
            return 0;

        long insertedRows;
        try
        {
            insertedRows = await _executor.InsertProtobufAsync(
                _table,
                _columns,
                _buffer.WrittenMemory,
                _rowCount,
                _insertContext,
                cancellationToken).ConfigureAwait(false);
        }
        catch
        {
            _isFaulted = true;
            throw;
        }

        TotalInsertedRows += insertedRows;
        _buffer.ResetWrittenCount();
        _rowCount = 0;
        return insertedRows;
    }

    internal async Task<long> FlushWithAsync<
        [DynamicallyAccessedMembers(DynamicallyAccessedMemberTypes.All)] TOther>(
        ProtobufBatchWriter<TOther> other, bool flushThis, bool flushOther,
        CancellationToken cancellationToken)
        where TOther : struct
    {
        long statsInserted = 0;
        List<Exception>? failures = null;
        if (flushThis && RowCount > 0)
        {
            try { statsInserted = await FlushAsync(cancellationToken); }
            catch (Exception ex) { (failures ??= []).Add(ex); }
        }
        if (flushOther && other.RowCount > 0)
        {
            try { _ = await other.FlushAsync(cancellationToken); }
            catch (Exception ex) { (failures ??= []).Add(ex); }
        }
        if (cancellationToken.IsCancellationRequested && failures is { Count: > 0 }
            && failures[0] is OperationCanceledException)
            System.Runtime.ExceptionServices.ExceptionDispatchInfo.Capture(failures[0]).Throw();
        if (failures is { Count: 1 }) System.Runtime.ExceptionServices.ExceptionDispatchInfo.Capture(failures[0]).Throw();
        if (failures is { Count: > 1 }) throw new AggregateException("Обе вставки TradeStats завершились с ошибкой.", failures);
        return statsInserted;
    }

    private void WriteVarint(ulong value)
    {
        Span<byte> span = _buffer.GetSpan(10);
        int length = 0;

        while (value >= 0x80)
        {
            span[length++] = (byte)((value & 0x7F) | 0x80);
            value >>= 7;
        }

        span[length++] = (byte)value;
        _buffer.Advance(length);
    }
}
