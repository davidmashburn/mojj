"""Treat Arrow chunks as one column, with a separately concatenated control."""

from contextlib import ExitStack
from pathlib import Path
import sys

import pyarrow as pa
from file_trial import Counts, IPC, PARQUET, export, fixture, load, pq
from pyarrow_trial import WIDTH, ffi, read_span


ffi.cdef("""
    int32_t read_column(const double *const *, const intptr_t *, const uintptr_t *,
                        intptr_t, intptr_t, double *);
""")


def borrowed(lib, spans, count):
    pointers, lengths, addresses = map(list, zip(*spans))
    result = ffi.new("double[2]", [-1, -1])
    if not lib.read_column(pointers, lengths, addresses, len(spans), count, result):
        assert list(result) == [-1, -1]
        raise ValueError("column read failed")
    return tuple(result)


def consume(lib, column, copy, counts):
    if column.type != pa.float64() or not len(column):
        return None
    with ExitStack() as stack:
        spans = [stack.enter_context(export(c, counts)) for c in column.chunks if len(c)]
        if any(span is None for span in spans):
            return None
        if not copy:
            return borrowed(lib, spans, len(column))

        owned = pa.allocate_buffer(len(column) * WIDTH)
        ptr = ffi.from_buffer("double[]", owned, require_writable=True)
        counts.allocated += 1
        offset = 0
        for values, length, _ in spans:
            ffi.memmove(ptr + offset, values, length * WIDTH)
            offset += length
            counts.copied_bytes += length * WIDTH
        assert offset == len(column)
    # The original exports are released before either contiguous reader runs.
    return read_span(lib, ptr, len(column), owned.address)


def reference(data):
    # Fixtures contain only exactly representable inputs to the pixel map.
    total = 0.0
    for value in reversed(data):
        total = value * value + total
    pixels = sum(i * (min(8, max(-8, v)) + 8) * 10 for i, v in enumerate(data, 1))
    return total / len(data), pixels


def check(lib, column, expected):
    counts = Counts()
    chunks = sum(bool(len(c)) for c in column.chunks)
    for copy in (False, True):
        observed = consume(lib, column, copy, counts)
        assert observed == expected, (copy, observed, expected)
    assert counts == Counts(2 * chunks, 1, len(column) * WIDTH)


def sliced(values):
    return pa.array([None, *values, None], type=pa.float64()).slice(1, len(values))


def partitions(lib):
    cases = 0
    for data in (
        [-4., -1., 0., 2., 5.],
        [134217728., 1., 1., 1.],
        [1., 1., 1., 134217728.],
        [-0., -1., 134217727.],
        [-0., 134217727., -1.],
        [134217729., 1.25],
        [5e-324],
    ):
        expected = reference(data)
        for mask in range(1 << (len(data) - 1)):
            cuts = [0, *(i for i in range(1, len(data)) if mask & (1 << (i - 1))), len(data)]
            chunks = [sliced([])]
            for lo, hi in zip(cuts, cuts[1:]):
                chunks.extend((sliced(data[lo:hi]), sliced([])))
            check(lib, pa.chunked_array(chunks), expected)
            cases += 1
    assert cases == 43
    print(f"column partitions={cases} offset=1 null_padding=both empty_chunks=skipped")


def negatives(lib):
    for column in (pa.chunked_array([sliced([])]), pa.chunked_array([[1, 2]])):
        counts = Counts()
        assert consume(None, column, False, counts) is None and counts == Counts()
    for i in range(3):
        chunks = [sliced([None if i == k else 1.]) for k in range(3)]
        reject_null(pa.chunked_array(chunks))
    counts = Counts()
    try:
        consume(lib, pa.chunked_array([sliced([1.]), sliced([float("nan")])]), False, counts)
    except ValueError as error:
        assert str(error) == "column read failed"
    else:
        raise AssertionError("nonfinite point accepted")
    assert counts == Counts(released_pairs=2)
    with export(sliced([3.]), counts) as (ptr, length, address):
        for size, expected, count in (
            (length, address + WIDTH, 1), (0, address, 1), (length, address, 2),
            (length, address, 0), (sys.maxsize, address, 1),
        ):
            try:
                borrowed(lib, [(ptr, size, expected)], count)
            except ValueError as error:
                assert str(error) == "column read failed"
            else:
                raise AssertionError("invalid descriptor accepted")
    assert counts == Counts(released_pairs=3)
    print("column rejected empty, dtype, nulls at three positions, NaN, address, lengths, count")


def reject_null(column):
    counts = Counts()
    for copy in (False, True):
        assert consume(None, column, copy, counts) is None
    assert counts == Counts(released_pairs=6)


def files(lib, directory, kind):
    path = directory / ("whole." + kind)
    fixture(path, kind, with_null=True)
    reject_null(load(path, kind))
    fixture(path, kind, with_null=False)
    column = load(path, kind)
    assert column.num_chunks == 3
    expected = reference(column.to_pylist())
    check(lib, column, expected)
    print(f"{kind} whole rows={len(column)} mean={expected[0]} weighted_pixels={expected[1]:.0f} "
          f"value_buffers=0/1 copied_bytes=0/{len(column) * WIDTH}")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Run this test with Python assertions enabled")
    readers = ffi.dlopen(sys.argv[1])
    partitions(readers)
    negatives(readers)
    files(readers, Path(sys.argv[2]), IPC)
    if pq is not None and pa.Codec.is_available("snappy"):
        files(readers, Path(sys.argv[2]), PARQUET)
