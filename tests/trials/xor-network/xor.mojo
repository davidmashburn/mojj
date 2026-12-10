"""Train a two-layer XOR network with a fixed, hand-derived backward pass.

The hidden layer uses tanh. The output is linear. Both layers share their bias
across samples. Full-batch gradient descent minimizes half the sum of squared
errors. All forward and backward array operations are literal Mojj phrases.

Run from the repository root:
    pixi run mojo run --fp-mode contract=off -I src tests/trials/xor-network/xor.mojo
"""

from std.collections import List
from std.math import abs
from std.testing import assert_equal, assert_true
from mojj import Expr, Noun


@fieldwise_init
struct Dense(Movable):
    var weights: Noun
    var bias: Noun

    def apply(self, x: Noun) raises -> Noun:
        # Add the same bias vector to each row.
        return Expr["plus rank 1"].dyad(
            Expr["matmul"].dyad(x, self.weights), self.bias
        )

    def backward(self, x: Noun, incoming: Noun) raises -> DenseGradient:
        var dx = Expr["matmul"].dyad(
            incoming, Expr["transpose"].monad(self.weights)
        )
        var dw = Expr["matmul"].dyad(Expr["transpose"].monad(x), incoming)
        var db = Expr["sum"].monad(incoming)
        return DenseGradient(dx^, Dense(dw^, db^))

    def step(mut self, gradient: Dense) raises:
        comptime update = Expr["minus (0.12 bind times)"]
        self.weights = update.dyad(self.weights, gradient.weights)
        self.bias = update.dyad(self.bias, gradient.bias)


@fieldwise_init
struct DenseGradient(Movable):
    var inputs: Noun
    var parameters: Dense


@fieldwise_init
struct Activations(Movable):
    var hidden: Noun
    var prediction: Noun


@fieldwise_init
struct NetworkGradient(Movable):
    var hidden: DenseGradient
    var output: DenseGradient


def forward(x: Noun, hidden: Dense, output: Dense) raises -> Activations:
    var h = Expr["numpy_tanh"].monad(hidden.apply(x))
    var prediction = output.apply(h)
    return Activations(h^, prediction^)


def loss(residual: Noun) raises -> Float64:
    return Expr["halve of sum of ravel of square"].monad(residual).as_float()


def backward(
    x: Noun, hidden: Dense, output: Dense, h: Noun, residual: Noun
) raises -> NetworkGradient:
    # Half the sum of squared residuals gives dLoss/dPrediction = residual.
    var last = output.backward(h, residual)
    var dz = Expr["times (complement of square)"].dyad(last.inputs, h)
    var first = hidden.backward(x, dz)
    return NetworkGradient(first^, last^)


def same_array(actual: Noun, expected: Noun) raises:
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.as_floats(), expected.as_floats())


def check_dense() raises:
    # Four rows, two inputs, three outputs. Every axis has a distinct length.
    var x = Expr["4 2 reshape 1.0 2 _1 1 2 _1 0 3"].value()
    var layer = Dense(
        Expr["2 3 reshape 1.0 _2 0 3 1 _1"].value(), Expr["1.0 _1 2"].value()
    )
    var g = Expr["4 3 reshape 1.0 0 2 _1 3 1 2 _2 0 0 2 _2"].value()
    var grad = layer.backward(x, g)
    same_array(
        layer.apply(x),
        Expr["4 3 reshape 8.0 _1 0 3 2 1 0 _6 3 10 2 _1"].value(),
    )
    same_array(grad.inputs, Expr["4 2 reshape 1.0 1 _7 _1 6 4 _4 4"].value())
    same_array(
        grad.parameters.weights, Expr["2 3 reshape 6.0 _7 1 _1 11 _1"].value()
    )
    same_array(grad.parameters.bias, Expr["2.0 3 1"].value())


def loss_at(point: List[Noun], target: Noun) raises -> Float64:
    var state = forward(
        point[0],
        Dense(point[1].copy(), point[2].copy()),
        Dense(point[3].copy(), point[4].copy()),
    )
    return loss(Expr["minus"].dyad(state.prediction, target))


def check_network(x: Noun, hidden: Dense, output: Dense, target: Noun) raises:
    var state = forward(x, hidden, output)
    var residual = Expr["minus"].dyad(state.prediction, target)
    var gradient = backward(x, hidden, output, state.hidden, residual)
    var point: List[Noun] = [
        x.copy(),
        hidden.weights.copy(),
        hidden.bias.copy(),
        output.weights.copy(),
        output.bias.copy(),
    ]
    var gradients: List[Noun] = [
        gradient.hidden.inputs.copy(),
        gradient.hidden.parameters.weights.copy(),
        gradient.hidden.parameters.bias.copy(),
        gradient.output.parameters.weights.copy(),
        gradient.output.parameters.bias.copy(),
    ]
    var epsilon = Float64(1e-5)
    var worst = Float64(0)
    for i in range(len(point)):
        assert_equal(gradients[i].dims(), point[i].dims())
        for j in range(len(point[i].float_values)):
            var center = point[i].float_values[j]
            point[i].float_values[j] = center + epsilon
            var above = loss_at(point, target)
            point[i].float_values[j] = center - epsilon
            var below = loss_at(point, target)
            point[i].float_values[j] = center
            var diff = abs(
                (above - below) / (2 * epsilon) - gradients[i].float_values[j]
            )
            assert_true(diff < 1e-8)
            worst = max(worst, diff)
    print("Largest absolute gradient error:", worst)


def main() raises:
    check_dense()
    var x = Expr["4 2 reshape 0.0 0 0 1 1 0 1 1"].value()
    var target = Expr["4 1 reshape 0.0 1 1 0"].value()
    var hidden = Dense(
        Expr["2 3 reshape 0.4 _0.7 0.6 _0.3 0.8 0.5"].value(),
        Expr["0.1 _0.2 0.3"].value(),
    )
    var output = Dense(
        Expr["3 1 reshape 0.6 _0.4 0.2"].value(), Expr["1 reshape 0.05"].value()
    )
    check_network(x, hidden, output, target)
    var initial = forward(x, hidden, output)
    print("Initial loss:", loss(Expr["minus"].dyad(initial.prediction, target)))
    for _ in range(1000):
        var state = forward(x, hidden, output)
        var residual = Expr["minus"].dyad(state.prediction, target)
        var gradient = backward(x, hidden, output, state.hidden, residual)
        hidden.step(gradient.hidden.parameters)
        output.step(gradient.output.parameters)

    var final = forward(x, hidden, output)
    var final_loss = loss(Expr["minus"].dyad(final.prediction, target))
    print(
        "Final loss:",
        final_loss,
        "XOR predictions:",
        final.prediction.as_floats(),
    )
    assert_true(final_loss < 1e-4)
    for i in range(4):
        assert_equal(
            final.prediction.float_values[i] > 0.5, target.float_values[i] > 0.5
        )
