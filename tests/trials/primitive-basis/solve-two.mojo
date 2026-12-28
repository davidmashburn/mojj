"""A staged point-free solve for one finite Float64 2-by-2 system.

Run with --fp-mode contract=off. See solve-two.md for the exact domain.
"""

from std.collections import List
from std.math import isfinite
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj


comptime AUGMENT = "append rank 1 0"
# Compare the sign of the difference: ordinary greater tolerates nearby values.
comptime PIVOT = "(greater bind 0) of ((abs of head of tail) minus (abs of head of head))"
comptime FACTOR = "(head of right) divide (head of left)"
comptime PRODUCTS = "left times (behead of right)"
comptime RESIDUALS = "(behead of left) minus right"
comptime LAST_SOLUTION = "tail divide head"
comptime FIRST_SOLUTION = "((tail of left) minus (((1 bind gather) of left) times right)) divide (head of left)"
comptime NONFINITE = "solve produced a nonfinite solution or factorization"


def _finite(value: jj.Noun, message: String) raises:
    for index in range(value.length()):
        if not isfinite(value.at(index).as_float()):
            raise Error(message)


def derived[optimize: Bool](a: jj.Noun, b: jj.Noun) raises -> jj.Noun:
    # The adapter owns guards; every numerical stage is an existing Expr.
    if not a.is_float64() or not b.is_float64():
        raise Error("solve-two requires Float64 nouns")
    if a.rank != 2 or b.rank != 1:
        raise Error("solve-two requires a 2-by-2 A and vector RHS")
    if a.dims() != List[Int]([2, 2]) or b.length() != 2:
        raise Error("solve-two requires a 2-by-2 A and vector RHS")
    _finite(a, "solve requires finite inputs")
    _finite(b, "solve requires finite inputs")

    # Rows are [first coefficient, second coefficient, RHS]. A true pivot
    # rotates two rows once; a tie leaves their original order intact.
    var augmented = jj.Expr[AUGMENT, optimize=optimize].dyad(a, b)
    var exchange = jj.Expr[PIVOT, optimize=optimize].monad(augmented)
    var ordered = jj.Expr["rotate", optimize=optimize].dyad(exchange, augmented)
    var top = jj.Expr["head", optimize=optimize].monad(ordered)
    var bottom = jj.Expr["tail", optimize=optimize].monad(ordered)
    if top.float_values[0] == 0.0:
        raise Error("solve singular matrix: zero pivot 1")

    var factor = jj.Expr[FACTOR, optimize=optimize].dyad(top, bottom)
    var products = jj.Expr[PRODUCTS, optimize=optimize].dyad(factor, top)
    # Both entries share the elimination: [Schur pivot, reduced RHS].
    var residuals = jj.Expr[RESIDUALS, optimize=optimize].dyad(bottom, products)
    _finite(factor, NONFINITE)
    _finite(residuals, NONFINITE)
    if residuals.float_values[0] == 0.0:
        raise Error("solve singular matrix: zero pivot 2")

    var last = jj.Expr[LAST_SOLUTION, optimize=optimize].monad(residuals)
    var first = jj.Expr[FIRST_SOLUTION, optimize=optimize].dyad(top, last)
    var result = jj.Expr["append", optimize=optimize].dyad(first, last)
    _finite(result, NONFINITE)
    return result^


def _same(actual: jj.Noun, expected: jj.Noun, label: String) raises:
    assert_true(actual.is_float64() and expected.is_float64(), label)
    assert_equal(actual.rank, expected.rank, label)
    assert_equal(actual.dims(), expected.dims(), label)
    assert_equal(actual.length(), expected.length(), label)
    for index in range(expected.length()):
        assert_equal(
            bitcast[DType.uint64](actual.float_values[index]),
            bitcast[DType.uint64](expected.float_values[index]),
            label,
        )


def _case(
    label: String, av: List[Float64], bv: List[Float64], answer: List[Float64],
) raises:
    var a = jj.Noun(av).with_shape([2, 2])
    var b = jj.Noun(bv)
    var before_a = a.copy()
    var before_b = b.copy()
    var native = jj.solve(a, b)
    _same(native, jj.Noun(answer), label + " independent answer")
    _same(derived[True](a, b), native, label + " optimized")
    _same(derived[False](a, b), native, label + " recursive")
    _same(a, before_a, label + " A unchanged")
    _same(b, before_b, label + " b unchanged")


def _answers() raises:
    _case("no swap", [4.0, 2.0, 2.0, 3.0], [6.0, 5.0], [1.0, 1.0])
    _case("zero leading pivot", [0.0, 2.0, 1.0, 3.0], [4.0, 8.0], [2.0, 2.0])
    _case("negative larger pivot", [1.0, 2.0, -4.0, 1.0], [5.0, -2.0], [1.0, 2.0])
    # Swapping this magnitude tie would give a different rounded first answer.
    _case("tie keeps first", [1.0, 1.0, -1.0, 1.0], [1.0, 0.1],
          [bitcast[DType.float64](UInt64(0x3fdccccccccccccc)), 0.55])
    var next_one = bitcast[DType.float64](UInt64(0x3ff0000000000001))
    _case("adjacent larger pivot", [1.0, 1.0, next_one, 0.0], [2.0, next_one], [1.0, 1.0])
    var tiny = bitcast[DType.float64](UInt64(1))
    _case("direct tiny division", [tiny, 0.0, 0.0, tiny], [tiny, -tiny], [1.0, -1.0])
    _case("signed zeros", [1.0, 0.0, 0.0, 1.0], [-0.0, 0.0], [-0.0, 0.0])
    # Round 1 - 0.3 before dividing by 3; dividing terms first differs by a bit.
    _case("back-substitution grouping", [3.0, 1.0, 0.0, 1.0], [1.0, 0.3],
          [bitcast[DType.float64](UInt64(0x3fcddddddddddddd)), 0.3])


def _rejected[optimize: Bool](a: jj.Noun, b: jj.Noun, message: String) raises:
    with assert_raises(contains=message):
        _ = jj.solve(a, b)
    with assert_raises(contains=message):
        _ = derived[optimize](a, b)


def _controls[optimize: Bool]() raises:
    var b = jj.Noun(List[Float64]([1.0, 1.0]))
    _rejected[optimize](
        jj.Noun(List[Float64]([0.0, 1.0, -0.0, 2.0])).with_shape([2, 2]), b,
        "zero pivot 1",
    )
    _rejected[optimize](
        jj.Noun(List[Float64]([1.0, 2.0, 2.0, 4.0])).with_shape([2, 2]), b,
        "zero pivot 2",
    )
    # (1 - e) * (1 + e) rounds to 1 before subtraction. Its mathematical
    # determinant is nonzero, but the native uncontracted second pivot is zero.
    var e = Float64(1.0) / Float64(1 << 27)
    _rejected[optimize](
        jj.Noun(List[Float64]([1.0, 1.0 + e, 1.0 - e, 1.0])).with_shape([2, 2]),
        b, "zero pivot 2",
    )
    _rejected[optimize](
        jj.Noun(List[Float64]([1.0, -1.0e308, 1.0, 1.0e308])).with_shape([2, 2]),
        b, "nonfinite solution or factorization",
    )
    var tiny = bitcast[DType.float64](UInt64(1))
    _rejected[optimize](
        jj.Noun(List[Float64]([tiny, 0.0, 0.0, 1.0])).with_shape([2, 2]),
        b, "nonfinite solution or factorization",
    )
    var identity = jj.Noun(List[Float64]([1.0, 0.0, 0.0, 1.0])).with_shape([2, 2])
    var nan = bitcast[DType.float64](UInt64(0x7ff8000000000042))
    _rejected[optimize](identity, jj.Noun(List[Float64]([nan, 1.0])), "finite inputs")
    _rejected[optimize](
        jj.Noun(List[Int]([1, 0, 0, 1])).with_shape([2, 2]), b, "Float64",
    )

    # The public operation accepts these; this two-row, vector-only trial does not.
    var single = jj.Noun(List[Float64]([2.0])).with_shape([1, 1])
    var one = jj.Noun(List[Float64]([4.0]))
    _same(jj.solve(single, one), jj.Noun(List[Float64]([2.0])), "outside size")
    with assert_raises(contains="2-by-2"):
        _ = derived[optimize](single, one)
    var column = b.with_shape([2, 1])
    _same(jj.solve(identity, column), column, "outside RHS rank")
    with assert_raises(contains="vector RHS"):
        _ = derived[optimize](identity, column)


def main() raises:
    _answers()
    _controls[True]()
    _controls[False]()
    print("Solve-two: 8 independent answers match solve and both Expr modes bit for bit.")
    print("Checked pivot ties, direct divides, residual grouping, rejection and size/RHS boundaries.")
