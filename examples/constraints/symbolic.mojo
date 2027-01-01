"""Prepare both Mojj formulas once, then solve from either side of the axis."""

from std.testing import assert_equal, assert_true
import mojj as jj
# Load the standalone solver alongside the separate calculus checkout.
from numerical.physics import Body2D, ImpulseRow, Vec2
from numerical.constraints import Constraints, Termination, solve


struct CircleLine(Constraints):
    var errors: jj.Formula
    var derivatives: jj.Formula

    def __init__(out self) raises:
        var source = String(
            "radial is ((square of left) plus (square of right)) minus 25:\n"
            "vertical is left minus 3:\n"
            "errors is radial collect vertical\n"
            "errors"
        )
        self.errors = jj.calculus(source, 2)
        self.derivatives = jj.calculus(source + " jacobian", 2)

    def residual(self, p: List[Float64]) raises -> List[Float64]:
        return self.errors.at(p).as_floats()

    def jacobian(self, p: List[Float64]) raises -> List[Float64]:
        return self.derivatives.at(p).as_floats()


def main() raises:
    var model = CircleLine()
    print(model.derivatives.describe())
    var point: List[Float64] = [3., 4.]
    var jac = model.jacobian(point)
    assert_equal(jac, [6., 8., 1., 0.])
    # (-4, 3) is tangent to the circle, but crosses the vertical line.
    assert_equal(jac[0] * -4 + jac[1] * 3, 0.)
    assert_equal(jac[2] * -4 + jac[3] * 3, -4.)
    # The distance row differentiates length, while radial uses length².
    # Divide the relative directional derivative by twice the radius.
    for velocity in [Vec2(-4, 3), Vec2(3, 4), Vec2(-1, -2)]:
        var drift = Vec2(1, -3)
        var pair: List[Body2D] = [
            Body2D(Vec2(0, 0), drift, 1, 0, 0),
            Body2D(Vec2(3, 4), drift + velocity, 1, 0, 0),
        ]
        var row = ImpulseRow.distance(pair, 0, 1)
        var speed = (jac[0] * velocity.x + jac[1] * velocity.y) / 10
        assert_true(abs(row.speed(pair[0], pair[1]) - speed) < 1e-12)
    for j in range(2):
        var plus = point.copy()
        var minus = point.copy()
        var h = Float64(1e-5)
        plus[j] += h
        minus[j] -= h
        var a = model.residual(plus)
        var b = model.residual(minus)
        for i in range(2):
            assert_true(abs((a[i] - b[i]) / (2 * h) - jac[2 * i + j]) < 1e-8)
    for sign in range(-1, 2, 2):
        var result = solve(model, [3., 3. * Float64(sign)], [1e-8, 1e-9])
        assert_true(result.reason == Termination.FEASIBLE)
        assert_true(abs(result.point[1] - 4. * Float64(sign)) < 1e-8)
        print(result.point, result.errors, result.rank, result.iterations)
