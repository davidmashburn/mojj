"""Compare a bounded search/gather interpolation pipeline with numpy_interp.

Run with --fp-mode contract=off. See interpolation.md for the exact domain,
copy-only extension, and FMA/validation counterexamples.
"""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj


# Negating and reversing turns the existing lower-bound search into an upper
# bound. NaN queries are restored explicitly after the segment arithmetic.
comptime UPPER = "(tally of left) minus ((reverse of minus of left) numpy.searchsorted (minus of right))"
comptime LOWER_INDEX = "(maximum bind 0) of decrement"
comptime PAIRS = "append rank 0"
comptime SELECT = "gather rank 0 1"
comptime IS_NAN = "unequal reflex"

# Each left cell is [query, lower coordinate, upper coordinate]; each right
# cell is [lower sample, upper sample]. Both anchors share the same slope.
comptime SLOPE = "((tail of right) minus (head of right)) divide ((tail of left) minus (1 gather left))"
comptime LEFT_SEGMENT = "((head of right) plus ((" + SLOPE + ") times ((head of left) minus (1 gather left)))) rank 1"
comptime RIGHT_SEGMENT = "((tail of right) plus ((" + SLOPE + ") times ((head of left) minus (tail of left)))) rank 1"


def _select[optimize: Bool](mask: jj.Noun, yes: jj.Noun, no: jj.Noun) raises -> jj.Noun:
    var choices = jj.Expr[PAIRS, optimize=optimize].dyad(no, yes)
    return jj.Expr[SELECT, optimize=optimize].dyad(mask, choices)


def _phrase[optimize: Bool](
    x: jj.Noun, xp: jj.Noun, fp: jj.Noun,
    left_fill: jj.Noun, right_fill: jj.Noun,
) raises -> jj.Noun:
    var upper = jj.Expr[UPPER, optimize=optimize].dyad(xp, x)
    var lower_index = jj.Expr[LOWER_INDEX, optimize=optimize].monad(upper)
    var last_index = jj.Expr["decrement of tally", optimize=optimize].monad(xp)
    var upper_index = jj.Expr["minimum", optimize=optimize].dyad(last_index, upper)
    var xlo = jj.Expr["gather", optimize=optimize].dyad(lower_index, xp)
    var xhi = jj.Expr["gather", optimize=optimize].dyad(upper_index, xp)
    var flo = jj.Expr["gather", optimize=optimize].dyad(lower_index, fp)
    var fhi = jj.Expr["gather", optimize=optimize].dyad(upper_index, fp)

    var coordinates = jj.Expr[PAIRS, optimize=optimize].dyad(xlo, xhi)
    coordinates = jj.Expr["append rank 0 1", optimize=optimize].dyad(x, coordinates)
    var samples = jj.Expr[PAIRS, optimize=optimize].dyad(flo, fhi)
    var result = jj.Expr[LEFT_SEGMENT, optimize=optimize].dyad(coordinates, samples)
    var from_right = jj.Expr[RIGHT_SEGMENT, optimize=optimize].dyad(coordinates, samples)
    result = _select[optimize](jj.Expr[IS_NAN, optimize=optimize].monad(result), from_right, result)

    # Match the target's opposite-anchor retry and equal-endpoint fallback.
    var still_nan = jj.Expr[IS_NAN, optimize=optimize].monad(result)
    var same_value = jj.Expr["equal", optimize=optimize].dyad(flo, fhi)
    var use_equal = jj.Expr["and", optimize=optimize].dyad(still_nan, same_value)
    result = _select[optimize](use_equal, flo, result)

    # Selection copies atoms; arithmetic blending would lose payloads or -0.
    result = _select[optimize](jj.Expr[IS_NAN, optimize=optimize].monad(x), x, result)
    var exact_knot = jj.Expr["equal", optimize=optimize].dyad(x, xlo)
    var single_knot = jj.Expr["(equal bind 1) of tally", optimize=optimize].monad(xp)
    var use_sample = jj.Expr["or", optimize=optimize].dyad(exact_knot, single_knot)
    result = _select[optimize](use_sample, flo, result)
    var first = jj.Expr["head", optimize=optimize].monad(xp)
    var last = jj.Expr["tail", optimize=optimize].monad(xp)
    result = _select[optimize](
        jj.Expr["less", optimize=optimize].dyad(x, first), left_fill, result,
    )
    return _select[optimize](
        jj.Expr["greater", optimize=optimize].dyad(x, last), right_fill, result,
    )


def _derived[optimize: Bool](
    x: jj.Noun, xp: jj.Noun, fp: jj.Noun,
    left: Optional[Float64] = None, right: Optional[Float64] = None,
) raises -> jj.Noun:
    # Only optional-argument forwarding happens in the host adapter.
    var low = jj.Expr["head", optimize=optimize].monad(fp)
    var high = jj.Expr["tail", optimize=optimize].monad(fp)
    if left:
        low = jj.Noun(left.value())
    if right:
        high = jj.Noun(right.value())
    return _phrase[optimize](x, xp, fp, low, high)


def _exact(actual: jj.Noun, expected: jj.Noun, label: String) raises:
    assert_true(actual.is_float64() and expected.is_float64(), label)
    assert_equal(actual.dims(), expected.dims(), label)
    for i in range(expected.length()):
        assert_equal(
            bitcast[DType.uint64](actual.at(i).as_float()),
            bitcast[DType.uint64](expected.at(i).as_float()),
            label,
        )


def _case(
    label: String, x: jj.Noun, knots: List[Float64], samples: List[Float64],
    left: Optional[Float64] = None, right: Optional[Float64] = None,
) raises:
    var xp = jj.Noun(knots)
    var fp = jj.Noun(samples)
    var native = jj.numpy_interp(x, xp, fp, left, right)
    _exact(_derived[True](x, xp, fp, left, right), native, label + " optimized")
    _exact(_derived[False](x, xp, fp, left, right), native, label + " recursive")


def _dyadic_fixtures() raises:
    var queries = jj.Noun(List[Float64]([3.0, -0.5, 0.75, -4.0, 6.0, 1.0])).with_shape([1, 2, 3])
    _case("affine tensor", queries, [-1.0, 1.0, 5.0], [-5.0, 1.0, 13.0])
    _case("scalar", jj.Noun(0.5), [-1.0, 1.0, 5.0], [-5.0, 1.0, 13.0])
    _case(
        "unequal dyadic gaps",
        jj.Noun(List[Float64]([-1.0, 0.0, 0.25, 1.0, 2.5, 3.0, 6.75, 7.0, 14.5, 15.0, 31.0, 32.0])).with_shape([3, 4]),
        [0.0, 1.0, 3.0, 7.0, 15.0, 31.0], [-21.0, 100.0, -30.0, 17.0, -41.0, 50.0],
    )
    var bound = Float64(1 << 16)
    _case(
        "magnitude and fractional-grid boundaries",
        jj.Noun(List[Float64]([-bound, -bound + 1.0 / 256.0, -1.0 / 256.0, 0.0, bound - 1.0 / 256.0, bound])),
        [-bound, 0.0, bound], [-bound, bound, -bound],
    )
    for count in [1, 2, 7, 17]:
        for step in [1, 2, 4]:
            var knots = List[Float64](capacity=count)
            var samples = List[Float64](capacity=count)
            for i in range(count):
                knots.append(Float64(i * step - 32))
                samples.append(Float64((29 * i) % 101 - 50))
            var grid = List[Float64]()
            for q in range(-2, 4 * count * step + 3):
                grid.append(Float64(q) / 4.0 - 32.0)
            _case("grid " + String(count) + " step " + String(step), jj.Noun(grid), knots, samples)

    for shape in List[List[Int]]([List[Int]([0]), List[Int]([2, 0, 3]), List[Int]([2, 3, 0])]):
        var empty = jj.Noun(List[Float64]()).with_shape(shape)
        _case("empty queries", empty, [0.0, 1.0], [2.0, -3.0])
        _case("empty queries single knot", empty, [0.0], [-0.0], left=7.0, right=-5.0)


def _copy_and_fallback_fixtures() raises:
    var infinity = bitcast[DType.float64](UInt64(0x7ff0000000000000))
    var snan = bitcast[DType.float64](UInt64(0x7ff0123456789abc))
    var qnan = bitcast[DType.float64](UInt64(0xfff8abcdef123456))
    var queries = jj.Noun(List[Float64]([
        -infinity, -1.0, -0.0, 0.0, 0.5, 1.0, 1.5, 2.0, 3.0, infinity, snan, qnan,
    ])).with_shape([2, 2, 3])
    _case("duplicate knots", queries, [-0.0, 0.0, 1.0, 1.0, 2.0, 2.0], [-2.0, 4.0, 8.0, 0.0, 2.0, -0.0])
    _case(
        "custom payload fills", queries,
        [-0.0, 0.0, 1.0, 1.0, 2.0, 2.0], [-2.0, 4.0, 8.0, 0.0, 2.0, -0.0],
        left=snan, right=qnan,
    )
    _case("singleton sample payload", queries, [0.0], [snan], left=-0.0, right=infinity)
    _case("singleton scalar NaN", jj.Noun(qnan), [0.0], [-0.0], left=snan, right=infinity)
    _case("all coordinates equal", queries, [0.0, -0.0, 0.0], [snan, infinity, -0.0])
    _case(
        "exact infinite knots and payload samples",
        jj.Noun(List[Float64]([-infinity, -0.0, 0.0, infinity, snan, qnan])),
        [-infinity, -0.0, 0.0, infinity], [snan, qnan, -0.0, infinity],
    )

    _case("opposite-anchor retry", jj.Noun(1.0), [-infinity, 2.0], [1.0, 7.0])
    _case("equal-endpoint fallback", jj.Noun(0.0), [-infinity, infinity], [-0.0, 0.0])
    _case("equal infinite values", jj.Noun(1.0), [0.0, 2.0], [infinity, infinity])
    _case(
        "overflowing slope and exact endpoints", jj.Noun(List[Float64]([0.0, 0.5, 1.0])),
        [0.0, 1.0], [-1.6e308, 1.6e308],
    )


def _domain_witnesses() raises:
    # FMA keeps the residual of (1 + e) * (1 - e) - 1. Materializing
    # the product first rounds it to 1, leaving positive zero.
    var epsilon = Float64(1.0) / Float64(1 << 27)
    var x = jj.Noun(1.0 - epsilon)
    var xp = jj.Noun(List[Float64]([0.0, 1.0]))
    var fp = jj.Noun(List[Float64]([-1.0, epsilon]))
    _exact(jj.numpy_interp(x, xp, fp), jj.Noun(-epsilon * epsilon), "native FMA residual")
    _exact(_derived[True](x, xp, fp), jj.Noun(0.0), "rounded product witness")
    _exact(_derived[False](x, xp, fp), jj.Noun(0.0), "rounded product witness recursive")

    # Every selected index is zero here, so the unguarded pipeline succeeds
    # despite a missing sample. The public target rejects the input first.
    x = jj.Noun(-1.0)
    fp = jj.Noun(List[Float64]([10.0]))
    with assert_raises(contains="nonempty knot vectors of equal length"):
        _ = jj.numpy_interp(x, xp, fp)
    _exact(_derived[True](x, xp, fp), jj.Noun(10.0), "missing length guard")
    _exact(_derived[False](x, xp, fp), jj.Noun(10.0), "missing length guard recursive")


def main() raises:
    _dyadic_fixtures()
    _copy_and_fallback_fixtures()
    _domain_witnesses()
    print("Interpolation phrases: both modes match native shape, Float64 storage, and bits on the stated fixtures.")
    print("Checked duplicate/singleton knots, payload copies, empty queries, retries, and FMA/validation boundaries.")
