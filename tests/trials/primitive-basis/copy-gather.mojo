"""Compare the count-vector gather with native copy and direct row repetition."""
from std.collections import List
from std.memory import bitcast
from std.sys import size_of
from std.testing import assert_equal, assert_true
from mojj import Expr, Noun
from mojj.strings import _copy_input


comptime COPY_ITEMS = "((plus insert of ((plus insert prefix) (less_equal table) (iota of (plus insert)))) of left) gather right"


def check(counts: List[Int], source: Noun) raises:
    var reference = Expr[COPY_ITEMS, optimize=False].dyad(Noun(counts.copy()), source)
    var actual = Expr[COPY_ITEMS].dyad(Noun(counts.copy()), source)
    var native = Expr["copy"].dyad(Noun(counts.copy()), source)
    var dims = source.dims()
    var total = 0
    for n in counts:
        total += n
    dims[0] = total
    var width = 1
    for axis in range(1, len(dims)):
        width *= dims[axis]
    for output in [reference^, actual^, native^]:
        assert_true(output.dtype == source.dtype)
        assert_equal(output.dims(), dims)
        assert_equal(output.length(), total * width)
        var offset = 0
        for row in range(len(counts)):
            for _ in range(counts[row]):
                for column in range(width):
                    var i = row * width + column
                    if source.is_float64():
                        assert_equal(bitcast[DType.uint64](output.float_values[offset]),
                                     bitcast[DType.uint64](source.float_values[i]))
                    elif source.is_int():
                        assert_equal(output.int_values[offset], source.int_values[i])
                    else:
                        assert_equal(output.bool_values[offset], source.bool_values[i])
                    offset += 1


def check_outside_domain(counts: List[Int], rows: List[Int], expected: Int, diagnostic: String) raises:
    var source = Noun(rows.copy())
    var reference = Expr[COPY_ITEMS, optimize=False].dyad(Noun(counts.copy()), source)
    var actual = Expr[COPY_ITEMS].dyad(Noun(counts.copy()), source)
    assert_equal(reference.dims(), List[Int]([1]))
    assert_equal(reference.int_values, List[Int]([expected]))
    assert_equal(actual.dims(), List[Int]([1]))
    assert_equal(actual.int_values, List[Int]([expected]))
    try:
        _ = Expr["copy"].dyad(Noun(counts.copy()), source)
    except e:
        assert_true(diagnostic in String(e))
        return
    raise Error("native copy unexpectedly accepted invalid counts")


def check_capacity() raises:
    # Exercise only the guard. Zero-width rows need no backing atoms even
    # when the hypothetical vector of sites would exhaust the address space.
    comptime capacity = Int.MAX // size_of[Int]()
    for rows in range(1, 65):
        var source = Noun(List[Int]()).with_shape([rows, 0])
        var counts = List[Int]()
        for _ in range(rows):
            counts.append(0)
        assert_true(_copy_input(Noun(counts.copy()), source))
        var limit = capacity // rows
        for delta in range(-1, 2):
            var total = limit + delta
            counts[0] = total // 2
            counts[rows - 1] = total - counts[0] if rows > 1 else total
            assert_equal(_copy_input(Noun(counts.copy()), source), delta <= 0)
        counts[0] = Int.MIN
        assert_equal(_copy_input(Noun(counts.copy()), source), False)
    var pair = Noun(List[Int]()).with_shape([2, 0])
    assert_equal(_copy_input(Noun(List[Int]([capacity, Int.MAX])), pair), False)


def main() raises:
    check_capacity()
    var checks = 0
    for n in range(5):
        var patterns = 1
        for _ in range(n):
            patterns *= 3
        for encoded in range(patterns):
            var counts = List[Int]()
            var rest = encoded
            for _ in range(n):
                counts.append(rest % 3)
                rest //= 3
            for width in range(3):
                var ints = List[Int]()
                var floats = List[Float64]()
                var bools = List[Bool]()
                for i in range(n * width):
                    ints.append(i - 3)
                    bools.append(i % 3 == 1)
                    floats.append(-0.0 if i == 0 else bitcast[DType.float64](UInt64(0x7ff8000000000000) + UInt64(i)))
                var dims = List[Int]([n, width])
                check(counts, Noun(ints).with_shape(dims))
                check(counts, Noun(floats).with_shape(dims))
                check(counts, Noun(bools).with_shape(dims))
                checks += 3
    check_outside_domain([1, 0], [10, 20, 30], 10, "lengths disagree")
    check_outside_domain([-1, 2], [10, 20], 20, "nonnegative")
    assert_equal(checks, 1089)
    print(checks, "count-vector copies match native copy and direct row repetition")
