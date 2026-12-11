"""One hard-routed two-expert prediction, using only published ArrayGrad.

See README.md for repository-relative reproduction commands and the contract.
"""

from std.ffi import external_call
from std.math import abs, isfinite
from std.testing import assert_equal, assert_raises, assert_true
import mojj as jj


comptime X = "x"
comptime LEFT_WEIGHT = "left_weight"
comptime LEFT_BIAS = "left_bias"
comptime RIGHT_WEIGHT = "right_weight"
comptime RIGHT_BIAS = "right_bias"
comptime SCALE = "scale"
comptime OFFSET = "offset"
comptime Left = jj.ArrayGrad[
    "(scale times (numpy.tanh ((left_weight times x) plus left_bias))) plus offset"
]
comptime Right = jj.ArrayGrad[
    "(scale times (numpy.tanh ((right_weight times x) plus right_bias))) plus offset"
]


struct Expert(Equatable, ImplicitlyCopyable):
    var tag: Int

    def __init__(out self, tag: Int):
        self.tag = tag

    def __eq__(self, other: Self) -> Bool:
        return self.tag == other.tag

    comptime LEFT = Self(0)
    comptime RIGHT = Self(1)


def select_expert(x: Float64) -> Expert:
    # Fixed host policy: negative -> left; zero (including -0.0) -> right.
    return Expert.LEFT if x < 0.0 else Expert.RIGHT


def prediction(env: jj.Bindings) raises -> Float64:
    if select_expert(env.lookup(X).as_float()) == Expert.LEFT:
        return Left.value(env).as_float()
    return Right.value(env).as_float()


def expert_pullback(env: jj.Bindings, seed: Float64, expert: Expert) raises -> jj.Bindings:
    # Mojj performs the entire active numerical backward pass. The host only
    # dispatches and fills missing exclusive parameters with zero.
    if expert == Expert.LEFT:
        var grad = Left.pullback(env, jj.Noun(seed))
        grad.assign(RIGHT_WEIGHT, jj.Noun(0.0))
        grad.assign(RIGHT_BIAS, jj.Noun(0.0))
        return grad^
    var grad = Right.pullback(env, jj.Noun(seed))
    grad.assign(LEFT_WEIGHT, jj.Noun(0.0))
    grad.assign(LEFT_BIAS, jj.Noun(0.0))
    return grad^


def pullback(env: jj.Bindings, seed: Float64) raises -> jj.Bindings:
    # Reselect on every call; no route or forward intermediates are cached.
    return expert_pullback(env, seed, select_expert(env.lookup(X).as_float()))


def fixture() raises -> jj.Bindings:
    var env = jj.Bindings()
    env.assign(X, jj.Noun(-1.0))
    env.assign(LEFT_WEIGHT, jj.Noun(-0.5))
    env.assign(LEFT_BIAS, jj.Noun(0.25))
    env.assign(RIGHT_WEIGHT, jj.Noun(1.0))
    env.assign(RIGHT_BIAS, jj.Noun(-0.125))
    env.assign(SCALE, jj.Noun(1.5))
    env.assign(OFFSET, jj.Noun(-0.25))
    return env^


def analytic(env: jj.Bindings, seed: Float64) raises -> Tuple[Float64, jj.Bindings]:
    # Independent scalar formula: no Mojj evaluation, AD, or select_expert.
    var x = env.lookup(X).as_float()
    var a = env.lookup(SCALE).as_float()
    var c = env.lookup(OFFSET).as_float()
    var w = env.lookup(RIGHT_WEIGHT).as_float()
    var b = env.lookup(RIGHT_BIAS).as_float()
    if x < 0.0:
        w = env.lookup(LEFT_WEIGHT).as_float()
        b = env.lookup(LEFT_BIAS).as_float()
    var h = external_call["tanh", Float64](w * x + b)
    var dz = seed * a * (1.0 - h * h)
    var grad = jj.Bindings()
    grad.assign(X, jj.Noun(dz * w))
    grad.assign(SCALE, jj.Noun(seed * h))
    grad.assign(OFFSET, jj.Noun(seed))
    grad.assign(LEFT_WEIGHT, jj.Noun(dz * x if x < 0.0 else 0.0))
    grad.assign(LEFT_BIAS, jj.Noun(dz if x < 0.0 else 0.0))
    grad.assign(RIGHT_WEIGHT, jj.Noun(0.0 if x < 0.0 else dz * x))
    grad.assign(RIGHT_BIAS, jj.Noun(0.0 if x < 0.0 else dz))
    return (a * h + c, grad^)


def gradient_error(actual: jj.Bindings, expected: jj.Bindings) raises -> Float64:
    assert_equal(len(actual.names), 7)
    assert_equal(len(expected.names), 7)
    var worst = Float64(0)
    for name in [X, LEFT_WEIGHT, LEFT_BIAS, RIGHT_WEIGHT, RIGHT_BIAS, SCALE, OFFSET]:
        var g = actual.lookup(name)
        assert_true(g.is_float64())
        assert_true(g.is_scalar())
        var error = abs(g.as_float() - expected.lookup(name).as_float())
        assert_true(isfinite(error))
        worst = max(worst, error)
    return worst


def finite_differences(mut env: jj.Bindings, seed: Float64) raises -> jj.Bindings:
    var result = jj.Bindings()
    var epsilon = Float64(1e-5)
    var expert = select_expert(env.lookup(X).as_float())
    assert_true(abs(env.lookup(X).as_float()) > epsilon)
    for name in [X, LEFT_WEIGHT, LEFT_BIAS, RIGHT_WEIGHT, RIGHT_BIAS, SCALE, OFFSET]:
        var center = env.lookup(name).as_float()
        env.assign(name, jj.Noun(center + epsilon))
        assert_true(select_expert(env.lookup(X).as_float()) == expert)
        var above = seed * prediction(env)
        env.assign(name, jj.Noun(center - epsilon))
        assert_true(select_expert(env.lookup(X).as_float()) == expert)
        var below = seed * prediction(env)
        env.assign(name, jj.Noun(center))
        result.assign(name, jj.Noun((above - below) / (2.0 * epsilon)))
    return result^


def check_raw_omissions(env: jj.Bindings) raises:
    # Zero padding is a caller contract, not an implicit ArrayGrad guarantee.
    var left = Left.pullback(env, jj.Noun(1.0))
    var right = Right.pullback(env, jj.Noun(1.0))
    assert_equal(len(left.names), 5)
    assert_equal(len(right.names), 5)
    with assert_raises(contains="undefined name"):
        _ = left.lookup(RIGHT_WEIGHT)
    with assert_raises(contains="undefined name"):
        _ = left.lookup(RIGHT_BIAS)
    with assert_raises(contains="undefined name"):
        _ = right.lookup(LEFT_WEIGHT)
    with assert_raises(contains="undefined name"):
        _ = right.lookup(LEFT_BIAS)


def check_case(mut env: jj.Bindings, x: Float64, expected_expert: Expert) raises -> Float64:
    env.assign(X, jj.Noun(x))
    assert_true(select_expert(x) == expected_expert)
    var worst = Float64(0)
    for seed in [Float64(1.25), Float64(-0.75)]:
        var expected = analytic(env, seed)
        assert_true(abs(prediction(env) - expected[0]) <= 2e-12)
        var grad = pullback(env, seed)
        assert_true(gradient_error(grad, expected[1]) <= 2e-12)
        var fd = finite_differences(env, seed)
        var error = gradient_error(grad, fd)
        assert_true(error <= 2e-9)
        worst = max(worst, error)
        if expected_expert == Expert.LEFT:
            assert_equal(grad.lookup(RIGHT_WEIGHT).as_float(), 0.0)
            assert_equal(grad.lookup(RIGHT_BIAS).as_float(), 0.0)
        else:
            assert_equal(grad.lookup(LEFT_WEIGHT).as_float(), 0.0)
            assert_equal(grad.lookup(LEFT_BIAS).as_float(), 0.0)
    print("PASS rebound x:", x, "left:", expected_expert == Expert.LEFT, "prediction:", prediction(env))
    return worst


def check_controls() raises:
    var env = fixture()
    env.assign(X, jj.Noun(0.75))  # Right is required; forcing left models a stale route.
    var seed = Float64(-0.75)
    var expected = analytic(env, seed)
    var fd = finite_differences(env, seed)
    var wrong_branch = expert_pullback(env, seed, Expert.LEFT)
    var branch_error = gradient_error(wrong_branch, expected[1])
    assert_true(abs(Left.value(env).as_float() - expected[0]) > 0.1)
    assert_true(branch_error > 0.1)
    assert_true(gradient_error(wrong_branch, fd) > 0.1)
    # Correct forward route, incorrect backward seed. Both independent checks
    # must reject it, even though forward-only assertions would pass.
    assert_true(abs(prediction(env) - expected[0]) <= 2e-12)
    var wrong_seed = pullback(env, 1.0)
    var seed_error = gradient_error(wrong_seed, expected[1])
    assert_true(seed_error > 0.1)
    assert_true(gradient_error(wrong_seed, fd) > 0.1)
    print("PASS rejected wrong branch; max analytic gradient error:", branch_error)
    print("PASS rejected ignored negative seed; max analytic gradient error:", seed_error)


def check_switch() raises:
    var env = fixture()
    # Equal expert outputs at zero remove a jump; unequal slopes leave a kink.
    env.assign(LEFT_BIAS, jj.Noun(0.0))
    env.assign(RIGHT_BIAS, jj.Noun(0.0))
    env.assign(X, jj.Noun(0.0))
    assert_true(select_expert(0.0) == Expert.RIGHT)
    assert_true(select_expert(-0.0) == Expert.RIGHT)
    var center = prediction(env)
    assert_equal(center, -0.25)
    var grad = pullback(env, 1.0)
    var expected = analytic(env, 1.0)
    assert_equal(center, expected[0])
    assert_true(gradient_error(grad, expected[1]) <= 2e-12)
    assert_equal(grad.lookup(X).as_float(), 1.5)
    assert_equal(grad.lookup(LEFT_BIAS).as_float(), 0.0)
    assert_equal(grad.lookup(RIGHT_BIAS).as_float(), 1.5)
    print("PASS tie selects right; selected branch pullback dx:", grad.lookup(X).as_float())
    for epsilon in [Float64(1e-4), Float64(1e-5)]:
        env.assign(X, jj.Noun(-epsilon))
        var below = prediction(env)
        env.assign(X, jj.Noun(epsilon))
        var above = prediction(env)
        env.assign(X, jj.Noun(0.0))
        var left = (center - below) / epsilon
        var right = (above - center) / epsilon
        var centered = (above - below) / (2.0 * epsilon)
        assert_true(abs(left - (-0.75)) < 1e-8)
        assert_true(abs(right - 1.5) < 1e-8)
        assert_true(abs(centered - 0.375) < 1e-8)
        assert_true(abs(left - right) > 2.0)
        assert_true(abs(centered - grad.lookup(X).as_float()) > 1.0)
        print("PASS switch h:", epsilon, "left:", left, "right:", right, "centered:", centered)
    print("Switch: unequal one-sided slopes; no two-sided input derivative.")


def main() raises:
    var env = fixture()
    check_raw_omissions(env)
    print("PASS raw ArrayGrad omits the two inactive exclusive names")
    var worst = check_case(env, -1.0, Expert.LEFT)
    worst = max(worst, check_case(env, 0.75, Expert.RIGHT))
    # Reuse the same compiled branches and Bindings after parameter rebinding too.
    env.assign(LEFT_WEIGHT, jj.Noun(-1.0))
    env.assign(RIGHT_WEIGHT, jj.Noun(0.5))
    env.assign(SCALE, jj.Noun(-0.75))
    env.assign(OFFSET, jj.Noun(0.25))
    worst = max(worst, check_case(env, -0.5, Expert.LEFT))
    worst = max(worst, check_case(env, 1.25, Expert.RIGHT))
    print("PASS analytic values and all 56 signed scalar gradients; exact inactive zeros")
    print("Max absolute finite-difference gradient error:", worst)
    check_controls()
    check_switch()
    print("PASS conditional-gradient (published ArrayGrad; host hard routing)")
