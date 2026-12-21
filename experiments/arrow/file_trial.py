"""Opt-in paired measurements of decoded Arrow chunks, with no concatenation."""

import sys
from contextlib import ExitStack, contextmanager
from dataclasses import dataclass
from pathlib import Path
from statistics import median, quantiles
from time import perf_counter_ns

import pyarrow as pa
import pyarrow.ipc as ipc
from pyarrow_trial import WIDTH, address, checked_span, ffi, read_span

try:
    import pyarrow.parquet as pq
except ImportError:
    pq = None

ROWS = 1 << 17
WARMUP = 5
PAIRS = 50
IPC = "ipc"
PARQUET = "parquet"


@dataclass
class Counts:
    released_pairs: int = 0
    allocated: int = 0
    copied_bytes: int = 0


def fixture(path, kind, *, with_null):
    chunks, expected = [], []
    for i, pattern in enumerate(([-4, -1, 0, 2, 5], [1, 3, -2], [-5, 2])):
        data = (pattern * (ROWS // len(pattern) + 1))[:ROWS]
        visible = data[2 if i == 0 else 0 : -3 if i == 2 else None]
        # Both readers start at the beginning of each logical chunk.
        expected.append((
            sum(v * v for v in visible) / len(visible),
            sum(j * (v + 8) * 10 for j, v in enumerate(visible, 1)),
        ))
        if with_null and i == 1:
            data[ROWS // 2] = None
        chunks.append(pa.array(data, type=pa.float64()))
    table = pa.table({"v": pa.chunked_array(chunks)})
    if kind == IPC:
        with ipc.new_file(str(path), table.schema, options=ipc.IpcWriteOptions(compression=None)) as out:
            out.write_table(table)
    else:
        pq.write_table(table, path, row_group_size=ROWS, compression="snappy", use_dictionary=False)
    return expected


def load(path, kind):
    if kind == IPC:
        with pa.memory_map(str(path), "r") as source:
            mapped = source.read_buffer(source.size())
            column = ipc.open_file(mapped).read_all().column(0)
            for chunk in column.chunks:
                buf = chunk.buffers()[1]
                assert mapped.address <= buf.address
                assert buf.address + buf.size <= mapped.address + mapped.size
    else:
        with pq.ParquetFile(path) as source:
            # Read separate row groups so the decoder cannot coalesce them.
            column = pa.chunked_array([
                chunk for i in range(source.num_row_groups)
                for chunk in source.read_row_group(i, use_threads=False).column(0).chunks
            ])
    return column.slice(2, len(column) - 5)


@contextmanager
def export(chunk, counts):
    buf = chunk.buffers()[1]
    array = ffi.new("struct ArrowArray *")
    schema = ffi.new("struct ArrowSchema *")
    try:
        chunk._export_to_c(address(array), address(schema))
        assert array.release and schema.release
        yield checked_span(schema, array, buf.address, buf.size)
    finally:
        if array.release:
            array.release(array)
        if schema.release:
            schema.release(schema)
        assert not array.release and not schema.release
        counts.released_pairs += 1


def copied_read(lib, counts, values, length):
    owned = pa.allocate_buffer(length * WIDTH)
    assert owned.address != address(values)
    ptr = ffi.from_buffer("double[]", owned, require_writable=True)
    ffi.memmove(ptr, values, owned.size)
    counts.allocated += 1
    counts.copied_bytes += owned.size
    return read_span(lib, ptr, length, owned.address)


def consume(lib, column, copy, counts):
    with ExitStack() as stack:
        spans = [stack.enter_context(export(chunk, counts)) for chunk in column.chunks]
        # Reject the whole slice before computing even its valid prefix.
        if any(span is None for span in spans):
            return None
        if copy:
            return [copied_read(lib, counts, p, n) for p, n, _ in spans]
        return [read_span(lib, *span) for span in spans]


def summary(samples):
    deciles = quantiles(samples, n=10, method="inclusive")
    return f"{median(samples)/1000:.1f} [{deciles[0]/1000:.1f}, {deciles[-1]/1000:.1f}]"


def measure(lib, directory, kind):
    counts = Counts()
    invalid = directory / ("nulls." + kind)
    fixture(invalid, kind, with_null=True)
    rejected = load(invalid, kind)
    assert [c.null_count for c in rejected.chunks] == [0, 1, 0]
    for copy in (False, True):
        # No reader handle is supplied. Any premature native call fails.
        assert consume(None, rejected, copy, counts) is None
    assert counts == Counts(released_pairs=6)
    del rejected
    path = directory / ("chunks." + kind)
    expected = fixture(path, kind, with_null=False)
    loading, borrow, owned, differences = [], [], [], []
    for i in range(WARMUP + PAIRS):
        start = perf_counter_ns()
        column = load(path, kind)
        elapsed = perf_counter_ns() - start
        assert [(len(c), c.offset) for c in column.chunks] == [
            (ROWS - 2, 2), (ROWS, 0), (ROWS - 3, 0)
        ]
        pair = {}
        for copy in (False, True) if i % 2 == 0 else (True, False):
            before = counts.allocated
            start = perf_counter_ns()
            result = consume(lib, column, copy, counts)
            pair[copy] = perf_counter_ns() - start
            assert counts.allocated - before == (3 if copy else 0)
            assert result == expected, (kind, copy, result, expected)
        del column
        if i >= WARMUP:
            loading.append(elapsed)
            borrow.append(pair[False])
            owned.append(pair[True])
            differences.append(pair[True] - pair[False])
    runs = WARMUP + PAIRS
    assert counts == Counts(6 + 6 * runs, 3 * runs, (3 * ROWS - 5) * WIDTH * runs)
    print(f"{kind} file_bytes={path.stat().st_size} null_chunk=rejected "
          f"released_pairs={counts.released_pairs}")
    print(f"  load {summary(loading)} borrow {summary(borrow)} copy {summary(owned)}")
    print(f"  paired copy-borrow {summary(differences)} "
          f"borrow_faster={sum(d > 0 for d in differences)}/{PAIRS}")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Run this test with Python assertions enabled")
    readers = ffi.dlopen(sys.argv[1])
    work = Path(sys.argv[2])
    print(f"rows={3 * ROWS - 5} extra_value_buffers=0/3 extra_bytes=0/{(3 * ROWS - 5) * WIDTH}")
    print(f"microseconds median [p10, p90] warmups={WARMUP} pairs={PAIRS}")
    measure(readers, work, IPC)
    if pq is None or not pa.Codec.is_available("snappy"):
        print("Skipping Parquet, PyArrow Parquet or Snappy unavailable")
    else:
        measure(readers, work, PARQUET)
