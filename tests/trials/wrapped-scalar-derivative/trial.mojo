"""An opaque log1p wrapper inside a smooth scalar residual penalty."""

import mojj as jj
from std.collections import List
from std.ffi import external_call
from std.math import inf, isfinite, nan
from std.testing import assert_equal, assert_raises, assert_true

comptime INPUT_MIN: Float64 = -4.0
comptime INPUT_MAX: Float64 = 4.0
comptime LEAF_MIN: Float64 = -0.5
comptime LEAF_MAX: Float64 = 16.0


struct Log1pSlope(jj.ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return 1.0 / (1.0 + x)

    @staticmethod
    def describe() -> String:
        return "log1p_slope"


comptime Log1pRule = jj.Rule[jj.Log1p, Log1pSlope]
comptime SquareRule = jj.Rule[jj.Square, jj.Scale[2]]
comptime Penalty = jj.Chain[Log1pRule, SquareRule]
comptime SquaredPenalty = jj.Chain[SquareRule, Penalty]
comptime FourthPowerPenalty = jj.Chain[Penalty, SquareRule]
# Deliberately false author assertion; it still satisfies the type contract.
comptime WrongPenalty = jj.Chain[jj.Rule[jj.Log1p, jj.Identity], SquareRule]
# Deliberately omit g'(x), as if composing ordinary value operations sufficed.
comptime MissingFactor = jj.Compose[Log1pSlope, jj.Square]


def checked[Op: jj.ScalarOp](
    x: Float64, lower: Float64 = INPUT_MIN, upper: Float64 = INPUT_MAX
) raises -> Float64:
    """Trial entry guard. ScalarOp.apply itself has no raising/domain contract."""
    if not isfinite(x) or x < lower or x > upper:
        raise Error("trial requires a finite input in the allowed interval")
    return Op.apply(x)


def close(actual: Float64, expected: Float64, tolerance: Float64 = 2e-14) raises:
    assert_true(isfinite(actual))
    assert_true(
        abs(actual - expected) <= tolerance,
        "actual=" + String(actual) + ", expected=" + String(expected)
        + ", tolerance=" + String(tolerance),
    )


def reference_log(x: Float64) -> Float64:
    # A separate libm entry point, not the wrapper or a supplied slope.
    return external_call["log", Float64](x)


def test_leaf[Leaf: jj.ScalarRule]() raises:
    # Exact rational slopes, independent of the implementation's division.
    var inputs: List[Float64] = [-0.5, 0.0, 1.0, 3.0, 7.0, 15.0]
    var slopes: List[Float64] = [2.0, 1.0, 0.5, 0.25, 0.125, 0.0625]
    for i in range(len(inputs)):
        var u = inputs[i]
        close(checked[Leaf.Slope](u, LEAF_MIN, LEAF_MAX), slopes[i], 0.0)
        close(checked[Leaf.Value](u, LEAF_MIN, LEAF_MAX), reference_log(1.0 + u))
    close(checked[Leaf.Value](LEAF_MAX, LEAF_MIN, LEAF_MAX), reference_log(17.0))
    print("PASS leaf: 6 exact slopes and 7 value references")


def test_caller() raises:
    var max_value_error: Float64 = 0.0
    var max_slope_error: Float64 = 0.0
    var max_numeric_error: Float64 = 0.0
    var max_nested_error: Float64 = 0.0
    var max_nested_numeric_error: Float64 = 0.0
    for i in range(257):
        var x = INPUT_MIN + Float64(i) / 32.0
        # Independent closed forms; neither calls a rule or Log1pSlope.
        var expected_value = reference_log(1.0 + x * x)
        var expected_slope = 2.0 * x / (1.0 + x * x)
        var value = checked[Penalty.Value](x)
        var slope = checked[Penalty.Slope](x)
        close(value, expected_value)
        close(slope, expected_slope)
        max_value_error = max(max_value_error, abs(value - expected_value))
        max_slope_error = max(max_slope_error, abs(slope - expected_slope))

        # A second application of the same Chain, with the wrapped call inside.
        close(checked[SquaredPenalty.Value](x), expected_value * expected_value)
        var nested_slope = checked[SquaredPenalty.Slope](x)
        var expected_nested = 4.0 * x * expected_value / (1.0 + x * x)
        close(nested_slope, expected_nested)
        max_nested_error = max(max_nested_error, abs(nested_slope - expected_nested))

        if i > 0 and i < 256:
            # Differentiate the original value path, with no supplied slopes.
            # Skip endpoints so both probes stay inside the allowed interval.
            var h = 1e-5 * max(1.0, abs(x))
            var numeric = (
                checked[Penalty.Value](x + h) - checked[Penalty.Value](x - h)
            ) / (2.0 * h)
            close(slope, numeric, 2e-9)
            max_numeric_error = max(max_numeric_error, abs(slope - numeric))
            var nested_numeric = (
                checked[SquaredPenalty.Value](x + h)
                - checked[SquaredPenalty.Value](x - h)
            ) / (2.0 * h)
            close(nested_slope, nested_numeric, 2e-9)
            max_nested_numeric_error = max(
                max_nested_numeric_error, abs(nested_slope - nested_numeric)
            )

        # Attaching even a wrong rule must not alter the value computation.
        assert_equal(checked[WrongPenalty.Value](x), value)

    print("PASS caller: 257 analytic points; 255 central differences for each composition")
    print("max value abs error:", max_value_error)
    print("max analytic slope abs error:", max_slope_error)
    print("max numeric slope abs error:", max_numeric_error)
    print("max nested analytic slope abs error:", max_nested_error)
    print("max nested numeric slope abs error:", max_nested_numeric_error)


def test_controls_and_composition() raises:
    # At x=1 the analytic derivative is 1, not 2 (wrong leaf) or 1/2
    # (missing chain factor). Zero alone would miss the wrong leaf rule.
    close(checked[Penalty.Slope](1.0), 1.0, 0.0)
    close(checked[WrongPenalty.Slope](1.0), 2.0, 0.0)
    close(checked[MissingFactor](1.0), 0.5, 0.0)
    assert_true(abs(checked[WrongPenalty.Slope](1.0) - 1.0) > 0.9)
    assert_true(abs(checked[MissingFactor](1.0) - 1.0) > 0.4)
    close(checked[Penalty.Slope](-2.0), -0.8)
    close(checked[MissingFactor](-2.0), 0.2)
    # The control disagrees with finite differences of its own unchanged value.
    var h: Float64 = 1e-5
    var numeric = (WrongPenalty.Value.apply(1.0 + h) - WrongPenalty.Value.apply(1.0 - h)) / (2.0 * h)
    close(numeric, 1.0, 2e-9)
    assert_true(abs(WrongPenalty.Slope.apply(1.0) - numeric) > 0.9)
    print("PASS controls at x=1: slope=1; wrong rule=2; missing factor=0.5")

    # Both associated operations remain ordinary ScalarOps usable by Mojj.
    var data: List[Float64] = [-4.0, -1.0, 0.0, 0.5, 2.0, 4.0]
    var values = jj.materialize[jj.Map[Penalty.Value]](data)
    var slopes = jj.materialize[jj.Map[Penalty.Slope]](data)
    comptime ScaledSlope = jj.Compose[jj.Scale[3], Penalty.Slope]
    for i in range(len(data)):
        assert_equal(values[i], checked[Penalty.Value](data[i]))
        assert_equal(slopes[i], checked[Penalty.Slope](data[i]))
        close(checked[ScaledSlope](data[i]), 3.0 * slopes[i])

    # A composed rule can also be the outer rule. Here |x| <= 2 keeps
    # x^2 in Penalty's domain and x^4 in Log1pRule's domain.
    for x in [-2.0, -1.0, 0.0, 0.5, 2.0]:
        var fourth_power = x * x * x * x
        close(checked[FourthPowerPenalty.Value](x, -2.0, 2.0), reference_log(1.0 + fourth_power))
        close(checked[FourthPowerPenalty.Slope](x, -2.0, 2.0), 4.0 * x * x * x / (1.0 + fourth_power))

    comptime value_description = Penalty.Value.describe()
    comptime slope_description = Penalty.Slope.describe()
    assert_equal(value_description, "compose(log1p, square)")
    assert_equal(slope_description, "product(compose(log1p_slope, square), scale[2])")
    assert_equal(Penalty.Value.describe(), jj.Compose[jj.Log1p, jj.Square].describe())
    print(value_description)
    print(slope_description)
    print("PASS composition: nested rule, Map, Compose, compile-time descriptions")


def test_boundaries() raises:
    var nonfinite: List[Float64] = [
        inf[DType.float64](), -inf[DType.float64](), nan[DType.float64]()
    ]
    var bad_leaf: List[Float64] = [-2.0, -1.0, -0.5001, 16.0001]
    bad_leaf.extend(nonfinite.copy())
    for u in bad_leaf:
        with assert_raises(contains="finite input in the allowed interval"):
            _ = checked[Log1pRule.Value](u, LEAF_MIN, LEAF_MAX)
        with assert_raises(contains="finite input in the allowed interval"):
            _ = checked[Log1pRule.Slope](u, LEAF_MIN, LEAF_MAX)
    var bad_caller: List[Float64] = [-4.0001, 4.0001, -1e308, 1e308]
    bad_caller.extend(nonfinite^)
    for x in bad_caller:
        with assert_raises(contains="finite input in the allowed interval"):
            _ = checked[Penalty.Value](x)
        with assert_raises(contains="finite input in the allowed interval"):
            _ = checked[Penalty.Slope](x)
    print("PASS domain guards: 14 leaf and 14 caller rejections")

    # The typed association preserves the ordinary public value path.
    close(jj.Expr["numpy.log1p of square"].apply(2.0), reference_log(5.0))
    # Existing supported symbolic composition remains a separate path.
    close(jj.Expr["(square of increment) derivative"].apply(2.0), 6.0)


def main() raises:
    test_leaf[Log1pRule]()
    test_caller()
    test_controls_and_composition()
    test_boundaries()
    print("PASS wrapped-scalar-derivative")
