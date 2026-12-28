"""Time repeated row selection versus its copy recipe on Float64 matrices.

The timing includes both mutations, the public expression and consumption.
Construction and bitwise checks are untimed. The matrix height is bounded
because the written phrase forms a table of inputs by output rows.
"""

from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj import Expr, Noun


comptime COPY_ITEMS = "((plus insert of ((plus insert prefix) (less_equal table) (iota of (plus insert)))) of left) gather right"
comptime COLS = 8
comptime MUTATION_VALUES = 5
comptime MUTATIONS = 2 * MUTATION_VALUES
comptime BLOCKS = 10


@no_inline
def invoke[optimize: Bool](counts: Noun, source: Noun) raises -> Noun:
    return Expr[COPY_ITEMS, optimize=optimize].dyad(counts, source)


def vary(mut counts: Noun, mut source: Noun, i: Int):
    # Row zero is always copied: its value witnesses the source mutation and
    # the output length witnesses the count mutation on every adjacent call.
    counts.int_values[0] = 1 + i % 2
    source.float_values[0] = Float64(i % MUTATION_VALUES + 1) / 7.0


def check(actual: Noun, counts: Noun, source: Noun) raises:
    var total = 0
    for count in counts.int_values:
        assert_true(count >= 0)
        total += count
    assert_true(actual.is_float64())
    assert_equal(actual.dims(), List[Int]([total, COLS]))
    assert_equal(actual.length(), total * COLS)
    var offset = 0
    for row in range(counts.length()):
        for _ in range(counts.int_values[row]):
            for column in range(COLS):
                assert_equal(
                    bitcast[DType.uint64](actual.float_values[offset]),
                    bitcast[DType.uint64](source.float_values[row * COLS + column]),
                )
                offset += 1
    assert_equal(offset, actual.length())


def check_paths(counts: Noun, source: Noun) raises:
    check(invoke[False](counts, source), counts, source)
    check(Expr["copy", optimize=False].dyad(counts, source), counts, source)
    check(invoke[True](counts, source), counts, source)


def sample[optimize: Bool](mut counts: Noun, mut source: Noun, reps: Int) raises -> Float64:
    var start = perf_counter_ns()
    for i in range(reps):
        vary(counts, source, i)
        keep(counts.int_values.unsafe_ptr())
        keep(source.float_values.unsafe_ptr())
        var result = invoke[optimize](counts, source)
        keep(result.float_values.unsafe_ptr())
        keep(bitcast[DType.uint64](result.float_values[0]))
        keep(result.length())
    return Float64(perf_counter_ns() - start) / Float64(reps)


def run[sparse: Bool](rows: Int) raises:
    var values = List[Float64](capacity=rows * COLS)
    for i in range(rows * COLS):
        values.append(Float64(i % 53 - 26) / 11.0)
    # Every timed state copies this first row, retaining both zero signs and
    # quiet/signaling NaN payloads, checked by bits rather than float equality.
    values[1] = -0.0
    values[2] = 0.0
    values[3] = bitcast[DType.float64](UInt64(0x7ff8000000000011))
    values[4] = bitcast[DType.float64](UInt64(0xfff0000000000042))
    var source = Noun.from_owned_float64(values^).with_shape([rows, COLS])
    var counts = Noun(List[Int](length=rows, fill=0))
    assert_true(counts.is_int())  # Noun's Int64 VECTOR storage.
    assert_equal(counts.dims(), List[Int]([rows]))
    check_paths(counts, source)  # Also cover an empty output.
    comptime if sparse:
        counts.int_values[rows - 1] = 2
    else:
        for row in range(1, rows):
            counts.int_values[row] = row % 4
    var max_output_rows = 2
    for row in range(1, rows):
        max_output_rows += counts.int_values[row]
    var previous_bits = UInt64(0)
    var previous_length = -1
    # Both paths receive complete cycles of exactly these ten states.
    for i in range(MUTATIONS):
        vary(counts, source, i)
        check_paths(counts, source)
        var written = invoke[False](counts, source)
        var bits = bitcast[DType.uint64](written.float_values[0])
        assert_true(bits != previous_bits)
        assert_true(written.length() != previous_length)
        previous_bits = bits
        previous_length = written.length()
    # At most four cycles; dense cases get fewer as the quadratic table grows.
    var reps = MUTATIONS * min(4, max(1, 16384 // (rows * max_output_rows * MUTATIONS)))
    for block in range(BLOCKS):
        var written: Float64
        var compiled: Float64
        if block % 2 == 0:
            written = sample[False](counts, source, reps)
            compiled = sample[True](counts, source, reps)
        else:
            compiled = sample[True](counts, source, reps)
            written = sample[False](counts, source, reps)
        print("sparse" if sparse else "dense", rows, COLS,
              max_output_rows - 1, max_output_rows, rows * max_output_rows,
              block, reps, written, compiled, sep=",")


def main() raises:
    print("case,rows,cols,min_output_rows,max_output_rows,max_table_cells,block,reps,written_ns,compiled_ns")
    for rows in [4, 16, 64]:
        run[True](rows)
        run[False](rows)
