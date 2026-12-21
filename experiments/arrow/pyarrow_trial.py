"""Optional trusted PyArrow producer for the two synchronous Mojo readers."""

import sys
import weakref

import pyarrow as pa
from pyarrow.cffi import ffi

ffi.cdef("""
    int32_t mojj_read(const double *, intptr_t, uintptr_t, double *);
    int32_t moxi_read(const double *, intptr_t, uintptr_t, double *);
""")
WIDTH = ffi.sizeof("double")


def address(pointer):
    return int(ffi.cast("uintptr_t", pointer))


def checked_span(schema, array, base, capacity):
    # PyArrow owns the backing allocation and reports its extent separately.
    # A bitmap may contain nulls outside the slice. Trust the exact null count
    # for this logical array and never read or modify the bitmap.
    if not (
        schema.release and array.release and schema.format
        and ffi.string(schema.format) == b"g" and not schema.metadata
        and not schema.dictionary and not array.dictionary
        and schema.n_children == array.n_children == 0
        and array.n_buffers == 2 and array.buffers and array.buffers[1]
        and address(array.buffers[1]) == base and base % WIDTH == 0
        and array.null_count == 0 and array.length > 0
        and 0 <= array.offset <= capacity // WIDTH - array.length
    ):
        return None
    values = ffi.cast("const double *", array.buffers[1]) + array.offset
    return values, array.length, base + WIDTH * array.offset


def read_span(lib, values, length, expected):
    mean, pixels = ffi.new("double *"), ffi.new("double *")
    if not lib.mojj_read(values, length, expected, mean):
        raise RuntimeError("Mojj read failed")
    if not lib.moxi_read(values, length, expected, pixels):
        raise RuntimeError("Moxi read failed")
    return mean[0], pixels[0]


def trial(lib, data, offset):
    source = pa.array(data, type=pa.float64()).slice(offset, 5)
    original = weakref.ref(source)
    base = source.buffers()[1].address
    capacity = source.buffers()[1].size
    array = ffi.new("struct ArrowArray *")
    schema = ffi.new("struct ArrowSchema *")
    try:
        source._export_to_c(address(array), address(schema))
        del source
        assert original() is None and array.release and schema.release
        assert array.offset == offset and array.length == 5
        if offset:
            assert array.buffers[0]  # Exercise a real validity bitmap.
        span = checked_span(schema, array, base, capacity)
        return None if span is None else read_span(lib, *span)
    finally:
        if array.release:
            array.release(array)
        if schema.release:
            schema.release(schema)
        assert not array.release and not schema.release


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Run this test with Python assertions enabled")
    readers = ffi.dlopen(sys.argv[1])
    seed = [-4, -1, 0, 2, 5]
    full = trial(readers, seed, 0)
    sliced = trial(readers, [None, 100, *seed, None], 2)
    with_null = trial(readers, [100, *seed, None], 2)
    assert full == sliced == (46 / 5, 1470) and with_null is None
    print(f"PyArrow {pa.__version__} offsets=0,2 mean={full[0]} "
          f"weighted_pixels={full[1]:g} null_slice=rejected releases=3/3")
