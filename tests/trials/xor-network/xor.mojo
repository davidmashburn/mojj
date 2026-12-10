"""Train a two-layer XOR network from its forward Mojj sentences.

Run from the repository root:
    pixi run test-xor-network
"""

from std.math import abs
from std.testing import assert_equal, assert_true
from mojj import ArrayGrad, Bindings, Expr, Noun


comptime affine = "(x matmul weights) (plus rank 1) bias"
comptime hidden = "numpy_tanh (" + affine + ")"
comptime prediction = "((" + hidden + ") matmul readout) (plus rank 1) offset"
comptime Predict = ArrayGrad[prediction]
comptime Loss = ArrayGrad[
    "halve numpy_sum square ((" + prediction + ") minus target)"
]


def same_array(actual: Noun, expected: Noun) raises:
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.as_floats(), expected.as_floats())


def check_dense() raises:
    # Four rows, two inputs, three outputs. Every axis has a distinct length.
    var env = Bindings()
    env.assign("x", Expr["4 2 reshape 1.0 2 _1 1 2 _1 0 3"].value())
    env.assign("weights", Expr["2 3 reshape 1.0 _2 0 3 1 _1"].value())
    env.assign("bias", Expr["1.0 _1 2"].value())
    var seed = Expr["4 3 reshape 1.0 0 2 _1 3 1 2 _2 0 0 2 _2"].value()
    var grad = ArrayGrad[affine].pullback(env, seed)
    same_array(
        ArrayGrad[affine].value(env),
        Expr["4 3 reshape 8.0 _1 0 3 2 1 0 _6 3 10 2 _1"].value(),
    )
    same_array(
        grad.lookup("x"), Expr["4 2 reshape 1.0 1 _7 _1 6 4 _4 4"].value()
    )
    same_array(
        grad.lookup("weights"), Expr["2 3 reshape 6.0 _7 1 _1 11 _1"].value()
    )
    same_array(grad.lookup("bias"), Expr["2.0 3 1"].value())


def check_network(mut env: Bindings) raises:
    var gradient = Loss.gradient(env)
    var epsilon = Float64(1e-5)
    var worst = Float64(0)
    for i in range(len(env.names)):
        var g = gradient.lookup(env.names[i])
        assert_equal(g.dims(), env.values[i].dims())
        for j in range(len(env.values[i].float_values)):
            var center = env.values[i].float_values[j]
            env.values[i].float_values[j] = center + epsilon
            var above = Loss.value(env).as_float()
            env.values[i].float_values[j] = center - epsilon
            var below = Loss.value(env).as_float()
            env.values[i].float_values[j] = center
            var diff = abs((above - below) / (2 * epsilon) - g.float_values[j])
            assert_true(diff < 1e-8)
            worst = max(worst, diff)
    print("Largest absolute gradient error:", worst)


def main() raises:
    check_dense()
    var env = Bindings()
    env.assign("x", Expr["4 2 reshape 0.0 0 0 1 1 0 1 1"].value())
    env.assign("target", Expr["4 1 reshape 0.0 1 1 0"].value())
    env.assign("weights", Expr["2 3 reshape 0.4 _0.7 0.6 _0.3 0.8 0.5"].value())
    env.assign("bias", Expr["0.1 _0.2 0.3"].value())
    env.assign("readout", Expr["3 1 reshape 0.6 _0.4 0.2"].value())
    env.assign("offset", Expr["1 reshape 0.05"].value())
    check_network(env)
    print("Initial loss:", Loss.value(env).as_float())
    for _ in range(1000):
        var gradient = Loss.gradient(env)
        for name in ["weights", "bias", "readout", "offset"]:
            env.assign(
                name,
                Expr["minus (0.12 bind times)"].dyad(
                    env.lookup(name), gradient.lookup(name)
                ),
            )
    var final_loss = Loss.value(env).as_float()
    var predictions = Predict.value(env).as_floats()
    var targets = env.lookup("target").as_floats()
    print("Final loss:", final_loss, "XOR predictions:", predictions)
    assert_true(final_loss < 1e-4)
    for i in range(4):
        assert_equal(predictions[i] > 0.5, targets[i] > 0.5)
