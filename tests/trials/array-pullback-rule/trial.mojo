"""A supplied row-logsumexp VJP feeds an existing multiclass logits graph."""

from std.ffi import external_call
from std.math import nan, inf
from std.testing import assert_equal, assert_true, assert_raises
import mojj as jj

from rules import RowLogSumExp, softmax_reverse


comptime Logits = jj.ArrayGrad["(x matmul weights) (plus rank 1) bias"]
comptime RowLSE = RowLogSumExp[softmax_reverse]


def inputs() raises -> jj.Bindings:
    var env = jj.Bindings()
    env.assign("x", jj.Expr["4 2 reshape 1.0 2 _1 0.5 2 _1 0.25 1.5"].value())
    env.assign("weights", jj.Expr["2 3 reshape 0.25 _0.5 0.75 _0.375 0.625 0.125"].value())
    env.assign("bias", jj.Expr["0.125 _0.25 0.375"].value())
    return env^


def signed_seed() raises -> jj.Noun:
    return jj.Expr["1.25 _0.75 0.5 _1.5"].value()


def classes() -> List[Int]:
    return [2, 0, 1, 2]


def zeros(dims: List[Int]) raises -> jj.Noun:
    var size = 1
    for extent in dims:
        size *= extent
    return jj.Noun.from_owned_float64(List[Float64](length=size, fill=0)).with_shape(dims)


def error(actual: jj.Noun, expected: jj.Noun) raises -> Float64:
    assert_true(actual.is_float64())
    assert_true(expected.is_float64())
    assert_equal(actual.dims(), expected.dims())
    var worst = Float64(0)
    for i in range(actual.length()):
        var delta = abs(actual.float_values[i] - expected.float_values[i])
        # NaN must fail here, rather than disappear into max's ordering.
        assert_true(delta <= 1e100)
        worst = max(worst, delta)
    return worst


def close(actual: jj.Noun, expected: jj.Noun, tolerance: Float64 = 2e-12) raises:
    var delta = error(actual, expected)
    if delta > tolerance:
        print("mismatch:", actual.float_values, "expected:", expected.float_values, "max error:", delta)
    assert_true(delta <= tolerance)


def gradients_close(actual: jj.Bindings, expected: jj.Bindings, tolerance: Float64 = 2e-12) raises:
    assert_equal(len(actual.names), 3)
    for name in ["x", "weights", "bias"]:
        close(actual.lookup(name), expected.lookup(name), tolerance)


def through_logits[reverse: def(jj.Noun, jj.Noun) raises thin -> jj.Noun](
    env: jj.Bindings, seed: jj.Noun,
) raises -> jj.Bindings:
    var z = Logits.value(env)
    var dz = RowLogSumExp[reverse].pullback(z, seed)
    # This is the public reverse pass, not a handwritten layer backward pass.
    return Logits.pullback(env, dz)


def row_objective(env: jj.Bindings, seed: jj.Noun) raises -> Float64:
    var rows = RowLSE.value(Logits.value(env))
    return jj.Expr["numpy.sum"].monad(jj.Expr["times"].dyad(rows, seed)).as_float()


def log_probabilities(env: jj.Bindings) raises -> jj.Noun:
    var z = Logits.value(env)
    return jj.Expr["minus"].dyad(z, RowLSE.value(z))


def class_objective(env: jj.Bindings, weights: jj.Noun) raises -> Float64:
    var logp = log_probabilities(env)
    var labels = classes()
    var result = Float64(0)
    for row in range(4):
        result -= weights.float_values[row] * logp.float_values[row * 3 + labels[row]]
    return result


def class_pullback(env: jj.Bindings, weights: jj.Noun) raises -> jj.Bindings:
    var dz = RowLSE.pullback(Logits.value(env), weights)
    var labels = classes()
    # d sum_i weights_i * (LSE(z_i) - z_i,label_i).
    # The selected-logit branch is essential; an LSE-only rule is insufficient.
    for row in range(4):
        dz.float_values[row * 3 + labels[row]] -= weights.float_values[row]
    return Logits.pullback(env, dz)


# Independent small-data reference: scalar loops, unshifted libm exp/log, and the
# written-out affine VJP. It calls neither ArrayGrad nor the scientific helpers.
def reference_logits(env: jj.Bindings) raises -> jj.Noun:
    var x = env.lookup("x")
    var w = env.lookup("weights")
    var b = env.lookup("bias")
    var z = zeros([4, 3])
    for i in range(4):
        for j in range(3):
            var value = b.float_values[j]
            for k in range(2):
                value += x.float_values[i * 2 + k] * w.float_values[k * 3 + j]
            z.float_values[i * 3 + j] = value
    return z^


def reference_rows(z: jj.Noun) raises -> jj.Noun:
    var rows = zeros([4])
    for i in range(4):
        var total = Float64(0)
        for j in range(3):
            total += external_call["exp", Float64](z.float_values[i * 3 + j])
        rows.float_values[i] = external_call["log", Float64](total)
    return rows^


def reference_cotangent(z: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
    var dz = zeros([4, 3])
    for i in range(4):
        var total = Float64(0)
        for j in range(3):
            total += external_call["exp", Float64](z.float_values[i * 3 + j])
        for j in range(3):
            dz.float_values[i * 3 + j] = seed.float_values[i] * external_call["exp", Float64](z.float_values[i * 3 + j]) / total
    return dz^


def reference_layer(env: jj.Bindings, dz: jj.Noun) raises -> jj.Bindings:
    var x = env.lookup("x")
    var w = env.lookup("weights")
    var dx = zeros([4, 2])
    var dw = zeros([2, 3])
    var db = zeros([3])
    for i in range(4):
        for j in range(3):
            var g = dz.float_values[i * 3 + j]
            db.float_values[j] += g
            for k in range(2):
                dx.float_values[i * 2 + k] += g * w.float_values[k * 3 + j]
                dw.float_values[k * 3 + j] += x.float_values[i * 2 + k] * g
    var result = jj.Bindings()
    result.assign("x", dx^)
    result.assign("weights", dw^)
    result.assign("bias", db^)
    return result^


def finite_difference[value: def(jj.Bindings, jj.Noun) raises thin -> Float64](
    mut env: jj.Bindings, seed: jj.Noun, gradient: jj.Bindings,
) raises -> Float64:
    comptime h = 1e-5
    var worst = Float64(0)
    var count = 0
    for i in range(len(env.names)):
        var g = gradient.lookup(env.names[i])
        for j in range(env.values[i].length()):
            var center = env.values[i].float_values[j]
            env.values[i].float_values[j] = center + h
            var above = value(env, seed)
            env.values[i].float_values[j] = center - h
            var below = value(env, seed)
            env.values[i].float_values[j] = center
            var delta = abs((above - below) / (2 * h) - g.float_values[j])
            assert_true(delta < 2e-9)
            worst = max(worst, delta)
            count += 1
    assert_equal(count, 17)
    return worst


def check_reference_and_class_loss() raises:
    var env = inputs()
    var z = Logits.value(env)
    close(z, jj.Expr["4 3 reshape _0.375 0.5 1.375 _0.3125 0.5625 _0.3125 1 _1.875 1.75 _0.375 0.5625 0.75"].value(), 0)
    close(z, reference_logits(env), 0)
    close(RowLSE.value(z), reference_rows(z))
    var seed = signed_seed()
    var dz = RowLSE.pullback(z, seed)
    close(dz, reference_cotangent(z, seed))
    var gradient = through_logits[softmax_reverse](env, seed)
    gradients_close(gradient, reference_layer(env, reference_cotangent(z, seed)))
    print("signed row objective:", row_objective(env, seed))
    print("row VJP max finite-difference error (17 atoms):", finite_difference[row_objective](env, seed, gradient))

    var sample_weights = jj.Expr["0.75 1.25 0.5 1.5"].value()
    close(log_probabilities(env), jj.scipy_special_log_softmax(z, 1))
    var class_dz = reference_cotangent(z, sample_weights)
    var labels = classes()
    var expected_loss = Float64(0)
    var rows = reference_rows(z)
    for row in range(4):
        class_dz.float_values[row * 3 + labels[row]] -= sample_weights.float_values[row]
        expected_loss += sample_weights.float_values[row] * (rows.float_values[row] - z.float_values[row * 3 + labels[row]])
    assert_true(abs(class_objective(env, sample_weights) - expected_loss) < 2e-12)
    var class_gradient = class_pullback(env, sample_weights)
    gradients_close(class_gradient, reference_layer(env, class_dz))
    close(jj.numpy_sum(class_dz, 1), zeros([4]))
    print("weighted class loss:", class_objective(env, sample_weights))
    print("class loss max finite-difference error (17 atoms):", finite_difference[class_objective](env, sample_weights, class_gradient))


def linear_combination(a: jj.Noun, b: jj.Noun) raises -> jj.Noun:
    return jj.Expr["minus"].dyad(a, jj.Expr["times"].dyad(b, jj.Noun(2.0)))


def check_linearity_and_shift() raises:
    var env = inputs()
    var z = Logits.value(env)
    var a = signed_seed()
    var b = jj.Expr["_0.25 1.5 _1 0.25"].value()
    var combined = linear_combination(a, b)
    close(RowLSE.pullback(z, combined), linear_combination(RowLSE.pullback(z, a), RowLSE.pullback(z, b)))
    close(RowLSE.pullback(z, zeros([4])), zeros([4, 3]), 0)
    var ga = through_logits[softmax_reverse](env, a)
    var gb = through_logits[softmax_reverse](env, b)
    var gc = through_logits[softmax_reverse](env, combined)
    var gz = through_logits[softmax_reverse](env, zeros([4]))
    for name in ["x", "weights", "bias"]:
        close(gc.lookup(name), linear_combination(ga.lookup(name), gb.lookup(name)))
        close(gz.lookup(name), zeros(env.lookup(name).dims()), 0)
    close(jj.numpy_sum(RowLSE.pullback(z, a), 1), a)

    # These shifts overflow a naive exp(z), yet preserve the dyadic logit gaps.
    var shifts = jj.Expr["1024.0 _1024 4096 _4096"].value()
    var shifted = jj.Expr["plus"].dyad(z, shifts)
    close(RowLSE.value(shifted), jj.Expr["plus"].dyad(RowLSE.value(z), shifts))
    close(RowLSE.pullback(shifted, a), RowLSE.pullback(z, a))
    close(jj.Expr["minus"].dyad(shifted, RowLSE.value(shifted)), jj.scipy_special_log_softmax(z, 1))
    var singleton = jj.Expr["2 1 reshape 3.0 _7"].value()
    var singleton_seed = jj.Expr["_2.0 0.5"].value()
    close(RowLSE.value(singleton), jj.Expr["3.0 _7"].value(), 0)
    close(RowLSE.pullback(singleton, singleton_seed), singleton_seed.with_shape([2, 1]), 0)
    print("seed linearity, zero seed, row sums, large row shifts, singleton classes: PASS")


def check_ownership_and_rebinding() raises:
    var env = inputs()
    var seed = signed_seed()
    var seed_before = seed.copy()
    var z = Logits.value(env)
    var z_before = z.copy()
    var first = RowLSE.pullback(z, seed)
    var second = RowLSE.pullback(z, seed)
    close(first, second, 0)
    first.float_values[0] = 99
    close(z, z_before, 0)
    close(seed, seed_before, 0)
    close(second, RowLSE.pullback(z, seed), 0)
    z.float_values[0] += 0.5
    close(second, RowLSE.pullback(z_before, seed), 0)
    assert_true(error(second, RowLSE.pullback(z, seed)) > 0.01)
    seed.float_values[0] -= 0.25
    close(second, RowLSE.pullback(z_before, seed_before), 0)
    assert_true(error(second, RowLSE.pullback(z_before, seed)) > 0.01)
    seed = seed_before.copy()

    var old = through_logits[softmax_reverse](env, seed)
    var other = through_logits[softmax_reverse](env, seed)
    gradients_close(old, other, 0)
    old.values[0].float_values[0] = 99
    gradients_close(other, through_logits[softmax_reverse](env, seed), 0)
    var pristine = inputs()
    for name in ["x", "weights", "bias"]:
        close(env.lookup(name), pristine.lookup(name), 0)
    close(seed, seed_before, 0)

    # Rebind each named input in turn; no custom rule caches old logits.
    for name in ["x", "weights", "bias"]:
        var rebound = env.lookup(name)
        rebound.float_values[0] += 0.125
        env.assign(name, rebound^)
        var now = through_logits[softmax_reverse](env, seed)
        var expected = reference_layer(env, reference_cotangent(reference_logits(env), seed))
        gradients_close(now, expected)
        assert_true(error(Logits.value(env), z_before) > 0.01)
    assert_true(error(other.lookup("weights"), through_logits[softmax_reverse](env, seed).lookup("weights")) > 0.01)
    gradients_close(other, reference_layer(pristine, reference_cotangent(reference_logits(pristine), seed)))
    print("repeated calls, independent outputs, unchanged inputs/seeds, x/weights/bias rebinding: PASS")


def uniform_reverse(z: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
    # Deliberately wrong: shape-correct, linear, shift-invariant, right row sums.
    var result = zeros(z.dims())
    var width = z.axis_length(1)
    for row in range(z.axis_length(0)):
        for col in range(width):
            result.float_values[row * width + col] = seed.float_values[row] / Float64(width)
    return result^


def wrong_shape(z: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
    return softmax_reverse(z, seed).with_shape([3, 4])


def wrong_dtype(z: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
    return jj.Expr["4 3 reshape 1"].value()


def nonfinite_reverse(z: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
    var result = softmax_reverse(z, seed)
    result.float_values[0] = nan[DType.float64]()
    return result^


def check_wrong_rule() raises:
    var env = inputs()
    var seed = signed_seed()
    var bad_dz = RowLogSumExp[uniform_reverse].pullback(Logits.value(env), seed)
    close(jj.numpy_sum(bad_dz, 1), seed)
    var bad = through_logits[uniform_reverse](env, seed)
    var expected = reference_layer(env, reference_cotangent(reference_logits(env), seed))
    var gap = Float64(0)
    for name in ["x", "weights", "bias"]:
        gap = max(gap, error(bad.lookup(name), expected.lookup(name)))
    assert_true(gap > 0.1)
    # The same finite-difference checker must reject the plausible wrong rule.
    with assert_raises(contains="condition was unexpectedly False"):
        _ = finite_difference[row_objective](env, seed, bad)
    print("wrong uniform rule rejected by reference and finite differences; max gradient gap:", gap)


def check_domain_and_shape() raises:
    var z = Logits.value(inputs())
    var seed = signed_seed()
    with assert_raises(contains="Float64 matrix"):
        _ = RowLSE.value(jj.Expr["4 3 reshape 1"].value())
    with assert_raises(contains="Float64 matrix"):
        _ = RowLSE.value(jj.Noun(1.0))
    with assert_raises(contains="Float64 matrix"):
        _ = RowLSE.value(z.with_shape([2, 2, 3]))
    with assert_raises(contains="nonempty"):
        _ = RowLSE.value(zeros([4, 0]))
    with assert_raises(contains="nonempty"):
        _ = RowLSE.value(zeros([0, 3]))
    with assert_raises(contains="Float64 vector"):
        _ = RowLSE.pullback(z, jj.Noun(1.0))
    with assert_raises(contains="Float64 vector"):
        _ = RowLSE.pullback(z, jj.Expr["1 2 3 4"].value())
    with assert_raises(contains="Float64 vector"):
        _ = RowLSE.pullback(z, seed.with_shape([4, 1]))
    with assert_raises(contains="row count"):
        _ = RowLSE.pullback(z, zeros([3]))
    for invalid in [nan[DType.float64](), inf[DType.float64](), -inf[DType.float64](), Float64(10001)]:
        var bad = z.copy()
        bad.float_values[0] = invalid
        with assert_raises(contains="finite logits"):
            _ = RowLSE.value(bad)
        with assert_raises(contains="finite logits"):
            _ = RowLSE.pullback(bad, seed)
    for invalid in [nan[DType.float64](), inf[DType.float64](), -inf[DType.float64](), Float64(17)]:
        var bad = seed.copy()
        bad.float_values[0] = invalid
        with assert_raises(contains="finite values"):
            _ = RowLSE.pullback(z, bad)
    with assert_raises(contains="logit-shaped"):
        _ = RowLogSumExp[wrong_shape].pullback(z, seed)
    with assert_raises(contains="logit-shaped"):
        _ = RowLogSumExp[wrong_dtype].pullback(z, seed)
    with assert_raises(contains="finite cotangents"):
        _ = RowLogSumExp[nonfinite_reverse].pullback(z, seed)
    var boundary = jj.Expr["1 3 reshape 10000.0 _10000 9999"].value()
    var boundary_seed = jj.Expr["1 reshape 16.0"].value()
    close(jj.numpy_sum(RowLSE.pullback(boundary, boundary_seed), 1), boundary_seed)
    assert_true(RowLSE.value(boundary).float_values[0] > 10000)
    # The upstream public pullback independently enforces its output seed shape.
    with assert_raises(contains="match the result shape"):
        _ = Logits.pullback(inputs(), seed)
    print("bounded domain, dtype, rank, empty axes, seed/output shape and finiteness: PASS")


def main() raises:
    check_reference_and_class_loss()
    check_linearity_and_shift()
    check_ownership_and_rebinding()
    check_wrong_rule()
    check_domain_and_shape()
    print("array pullback rule trial: PASS")
