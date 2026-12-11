"""A supplied VJP inside an ordinary ArrayGrad graph, with independent checks."""

from std.ffi import external_call
from std.testing import assert_equal, assert_true, assert_raises
import mojj as jj


comptime LOGITS = "(x matmul weights) (plus rank 1) bias"
comptime ROWS = "scipy.special.logsumexp axis 1 (" + LOGITS + ")"
# The square changes the cotangent reaching the rule; bias occurs on two paths.
comptime SOURCE = "(square (" + ROWS + ")) plus (numpy.sum square bias)"


def row_backward(x: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
    return jj.Expr["times"].dyad(jj.scipy_special_softmax(x, 1), seed)


def wrong_backward(x: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
    # Same shape and row sums as the true VJP, but uniformly distributed.
    return jj.Expr["times"].dyad(
        filled(x.dims(), 1.0 / Float64(x.axis_length(1))), seed
    )


def wrong_dtype(x: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
    return jj.Noun(List[Int](length=x.length(), fill=0)).with_shape(x.dims())


def wrong_rank(x: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
    return seed.copy()


def wrong_shape(x: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
    return filled([x.axis_length(1), x.axis_length(0)], 0)


def invalid_storage(x: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
    var returned = x.copy()
    returned.int_values.append(1)
    return returned^


def short_buffer(x: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
    var returned = x.copy()
    _ = returned.float_values.pop()
    return returned^


def short_dimensions(x: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
    var returned = x.copy()
    _ = returned._dimensions.pop()
    return returned^


def throwing_backward(x: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
    raise Error("supplied rule was called")


comptime Graph = jj.ArrayGrad[SOURCE, logsumexp_axis1_backward=row_backward]
comptime Wrong = jj.ArrayGrad[SOURCE, logsumexp_axis1_backward=wrong_backward]


def filled(dims: List[Int], value: Float64) raises -> jj.Noun:
    var count = 1
    for dim in dims:
        count *= dim
    return jj.Noun.from_owned_float64(
        List[Float64](length=count, fill=value)
    ).with_shape(dims)


def inputs() raises -> jj.Bindings:
    var env = jj.Bindings()
    env.assign("x", jj.Expr["4 2 reshape 1.0 2 _1 0.5 2 _1 0.25 1.5"].value())
    env.assign("weights", jj.Expr["2 3 reshape 0.25 _0.5 0.75 _0.375 0.625 0.125"].value())
    env.assign("bias", jj.Expr["0.125 _0.25 0.375"].value())
    return env^


def error(actual: jj.Noun, expected: jj.Noun) raises -> Float64:
    assert_true(actual.is_float64())
    assert_equal(actual.dims(), expected.dims())
    var worst = Float64(0)
    for i in range(actual.length()):
        var delta = abs(actual.float_values[i] - expected.float_values[i])
        assert_true(delta < 1e100)  # Also reject NaN.
        worst = max(worst, delta)
    return worst


def close(actual: jj.Noun, expected: jj.Noun) raises:
    assert_true(error(actual, expected) < 2e-12)


def gradients_close(actual: jj.Bindings, expected: jj.Bindings) raises:
    assert_equal(len(actual.names), len(expected.names))
    for name in expected.names:
        close(actual.lookup(name), expected.lookup(name))


def reference(env: jj.Bindings, seed: jj.Noun) raises -> Tuple[jj.Noun, jj.Bindings]:
    # Scalar exp/log and explicit affine derivatives, without scientific helpers
    # or ArrayGrad. Small binary-fraction fixture from the manual caller.
    var x = env.lookup("x")
    var w = env.lookup("weights")
    var b = env.lookup("bias")
    var output = filled([4], 0)
    var dx = filled([4, 2], 0)
    var dw = filled([2, 3], 0)
    var db = filled([3], 0)
    var bias_energy = Float64(0)
    var seed_sum = Float64(0)
    for j in range(3):
        bias_energy += b.float_values[j] * b.float_values[j]
    for i in range(4):
        var exponentials = List[Float64]()
        var total = Float64(0)
        for j in range(3):
            var z = b.float_values[j]
            for k in range(2):
                z += x.float_values[i * 2 + k] * w.float_values[k * 3 + j]
            var exponential = external_call["exp", Float64](z)
            exponentials.append(exponential)
            total += exponential
        var row = external_call["log", Float64](total)
        output.float_values[i] = row * row + bias_energy
        seed_sum += seed.float_values[i]
        for j in range(3):
            var dz = 2 * row * seed.float_values[i] * exponentials[j] / total
            db.float_values[j] += dz
            for k in range(2):
                dx.float_values[i * 2 + k] += dz * w.float_values[k * 3 + j]
                dw.float_values[k * 3 + j] += x.float_values[i * 2 + k] * dz
    for j in range(3):
        db.float_values[j] += 2 * b.float_values[j] * seed_sum
    var gradient = jj.Bindings()
    gradient.assign("x", dx^)
    gradient.assign("weights", dw^)
    gradient.assign("bias", db^)
    return (output^, gradient^)


def objective(env: jj.Bindings, seed: jj.Noun) raises -> Float64:
    # Evaluate the original sentence, independent of its supplied reverse rule.
    var output = jj.ArrayGrad[SOURCE].value(env)
    var result = Float64(0)
    for i in range(4):
        result += output.float_values[i] * seed.float_values[i]
    return result


def finite_difference(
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
            var above = objective(env, seed)
            env.values[i].float_values[j] = center - h
            var below = objective(env, seed)
            env.values[i].float_values[j] = center
            var delta = abs((above - below) / (2 * h) - g.float_values[j])
            assert_true(delta < 1e100)
            worst = max(worst, delta)
            count += 1
    assert_equal(count, 17)
    return worst


def check_composition() raises:
    var env = inputs()
    var seed = jj.Expr["1.25 _0.75 0.5 _1.5"].value()
    var expected = reference(env, seed)
    close(Graph.value(env), expected[0])
    close(Graph.value(env), jj.ArrayGrad[SOURCE].value(env))
    close(Wrong.value(env), expected[0])
    var gradient = Graph.pullback(env, seed)
    gradients_close(gradient, expected[1])
    var worst = finite_difference(env, seed, gradient)
    assert_true(worst < 2e-9)
    print("supplied array rule finite-difference error (17 atoms):", worst)
    var wrong = Wrong.pullback(env, seed)
    assert_true(error(wrong.lookup("weights"), expected[1].lookup("weights")) > 0.1)
    assert_true(finite_difference(env, seed, wrong) > 0.1)

    # Scalar gradient seeds with one, equivalent to a vector pullback with ones.
    var scalar = jj.ArrayGrad[
        "numpy.sum (" + SOURCE + ")", logsumexp_axis1_backward=row_backward,
    ].gradient(env)
    gradients_close(scalar, Graph.pullback(env, filled([4], 1)))
    var zero = Graph.pullback(env, filled([4], 0))
    for name in env.names:
        close(zero.lookup(name), filled(env.lookup(name).dims(), 0))

    # Results own their buffers, and a later call reevaluates changed bindings.
    gradient.values[0].float_values[0] += 123
    gradients_close(Graph.pullback(env, seed), expected[1])
    env.assign("bias", jj.Expr["_0.5 0.25 0.75"].value())
    var rebound = reference(env, seed)
    close(Graph.value(env), rebound[0])
    gradients_close(Graph.pullback(env, seed), rebound[1])


def check_rejections() raises:
    var env = inputs()
    var seed = filled([4], 1)
    comptime Throws = jj.ArrayGrad[SOURCE, logsumexp_axis1_backward=throwing_backward]
    # Root validation happens before calling the rule, including gradient's seed.
    with assert_raises(contains="seed must be Float64 and match the result shape"):
        _ = Throws.pullback(env, jj.Noun(List[Int](length=4, fill=1)))
    with assert_raises(contains="seed must be Float64 and match the result shape"):
        _ = Throws.pullback(env, filled([2, 2], 1))
    with assert_raises(contains="seed must be Float64 and match the result shape"):
        _ = Throws.pullback(env, filled([3], 1))
    with assert_raises(contains="seed must be Float64 and match the result shape"):
        _ = Throws.gradient(env)
    with assert_raises(contains="malformed Float64 noun storage"):
        _ = jj.ArrayGrad[SOURCE, logsumexp_axis1_backward=invalid_storage].pullback(env, seed)
    with assert_raises(contains="malformed Float64 noun shape"):
        _ = jj.ArrayGrad[SOURCE, logsumexp_axis1_backward=short_buffer].pullback(env, seed)
    with assert_raises(contains="malformed Float64 noun shape"):
        _ = jj.ArrayGrad[SOURCE, logsumexp_axis1_backward=short_dimensions].pullback(env, seed)
    with assert_raises(contains="supplied rule was called"):
        _ = Throws.pullback(env, seed)
    # Even a throwing rule cannot replace the original forward evaluation.
    close(Throws.value(env), Graph.value(env))
    var unused = jj.ArrayGrad[
        "numpy.sum square bias", logsumexp_axis1_backward=throwing_backward,
    ].gradient(env)
    close(unused.lookup("bias"), jj.Expr["double"].monad(env.lookup("bias")))
    with assert_raises(contains="supplied array backward rule must return Float64 with the input shape"):
        _ = jj.ArrayGrad[SOURCE, logsumexp_axis1_backward=wrong_dtype].pullback(env, seed)
    with assert_raises(contains="supplied array backward rule must return Float64 with the input shape"):
        _ = jj.ArrayGrad[SOURCE, logsumexp_axis1_backward=wrong_rank].pullback(env, seed)
    with assert_raises(contains="supplied array backward rule must return Float64 with the input shape"):
        _ = jj.ArrayGrad[SOURCE, logsumexp_axis1_backward=wrong_shape].pullback(env, seed)


def main() raises:
    check_composition()
    check_rejections()
    print("supplied array backward rule: PASS")
