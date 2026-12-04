"""The flood conjunction derives a dyad from two scalar policy verbs."""
from std.testing import assert_equal, assert_raises, assert_true
from mojj import Expr, Noun
from mojj._syntax import parse


from mojj._footprint_flood import footprint_flood, footprint_neighbors


def test_flood() raises:
    var right = Noun(List[Bool]([False, False, True])).with_shape([1, 3])
    var line = Noun(List[Int]([5, 5, 5, 5])).with_shape([1, 4])
    var marker = Noun(List[Int]([0, 3, 0, 0])).with_shape([1, 4])
    assert_equal(footprint_flood(line, marker, right).int_values, [0, 3, 3, 3])
    assert_equal(footprint_neighbors(Noun(3), marker, right).int_values, List[Int]())
    assert_equal(marker.int_values, [0, 3, 0, 0])
    with assert_raises():
        _ = footprint_flood(line, marker, Noun(List[Int]([1, 1])).with_shape([1, 2]))
    with assert_raises():
        _ = footprint_flood(line, marker, Noun(List[Int]([2])).with_shape([1, 1]))

    comptime Low = Expr["identity flood identity"]
    comptime High = Expr["(255 bind minus) flood identity"]
    comptime Distance = Expr["(0 bind times) flood increment"]
    var heights = Noun(List[Int]([0, 7, 255, 0, 7, 255])).with_shape([2, 3])
    var seeds = Noun(List[Int]([4, 0, 9, 0, 0, 0])).with_shape([2, 3])

    # Each priority order can reach the far side of the other marker.
    var labels = Low.dyad(heights, seeds)
    assert_true(labels.is_int())
    assert_equal(labels.dims(), [2, 3])
    assert_equal(labels.int_values, [4, 4, 9, 4, 4, 4])
    assert_equal(High.dyad(heights, seeds).int_values, [4, 9, 9, 9, 9, 9])
    labels.int_values[0] = 17
    assert_equal(seeds.int_values, [4, 0, 9, 0, 0, 0])
    assert_equal(heights.int_values, [0, 7, 255, 0, 7, 255])

    # On a plateau, the left seed wins the equal-distance middle column.
    var flat = Noun(List[Int]([7, 7, 7, 7, 7, 7])).with_shape([2, 3])
    assert_equal(Low.dyad(flat, seeds).int_values, [4, 4, 9, 4, 4, 9])
    var origin = Noun(List[Int]([1, 0, 0, 0, 0, 0])).with_shape([2, 3])
    assert_equal(Distance.dyad(heights, origin).int_values, [1, 2, 3, 2, 3, 4])
    # Mojj gives all-zero/one strands Bool storage, on either side of the dyad.
    var binary_heights = Expr["2 3 reshape 1 1 0 1 1 0"].value()
    var binary_origin = Expr["2 3 reshape 1 0 0 0 0 0"].value()
    assert_true(binary_heights.is_bool())
    assert_true(binary_origin.is_bool())
    assert_equal(Low.dyad(binary_heights, seeds).int_values, [4, 9, 9, 4, 9, 9])
    assert_equal(Distance.dyad(heights, binary_origin).int_values, [1, 2, 3, 2, 3, 4])
    var binary_result = Distance.dyad(binary_heights, binary_origin)
    assert_true(binary_result.is_int())
    assert_equal(binary_result.int_values, [1, 2, 3, 2, 3, 4])
    assert_equal(
        Distance.describe(), "flood(" + Expr["0 bind times"].describe()
        + ", " + Expr["increment"].describe() + ")",
    )

    assert_true(parse("1 flood identity").error != "")
    assert_true(parse("identity flood 2").error != "")
    with assert_raises():
        _ = Low.monad(heights)
    with assert_raises():
        _ = Low.dyad(heights, seeds.with_shape([3, 2]))
    with assert_raises():
        _ = Low.dyad(heights.with_shape([6]), seeds.with_shape([6]))
    with assert_raises():
        var empty = Noun(List[Int]()).with_shape([0, 3])
        _ = Low.dyad(empty, empty)

    var pair = Noun(List[Int]([1, 0])).with_shape([1, 2])
    with assert_raises():
        _ = Low.dyad(Noun(List[Float64]([2., 3.])).with_shape([1, 2]), pair)
    with assert_raises():
        _ = Low.dyad(pair, Noun(List[Float64]([1., 0.])).with_shape([1, 2]))
    var broken_bool = binary_origin.copy()
    _ = broken_bool.bool_values.pop()
    with assert_raises():
        _ = Low.dyad(heights, broken_bool)
    with assert_raises():
        _ = Low.dyad(broken_bool, seeds)
    with assert_raises():
        var broken = pair.copy()
        _ = broken.int_values.pop()
        _ = Low.dyad(pair, broken)
    with assert_raises():
        _ = Low.dyad(pair, Noun(List[Int]([0, 0])).with_shape([1, 2]))
    with assert_raises():
        _ = Low.dyad(pair, Noun(List[Int]([1, -1])).with_shape([1, 2]))
    with assert_raises():
        _ = Low.dyad(Noun(List[Int]([1, 256])).with_shape([1, 2]), pair)
    with assert_raises():
        _ = Expr["(256 bind plus) flood identity"].dyad(pair, pair)
    with assert_raises():
        _ = Expr["identity flood negate"].dyad(pair, pair)
    with assert_raises():
        _ = Expr["identity flood sqrt"].dyad(pair, pair)


def main() raises:
    test_flood()
    print("PASS flood phrase")
