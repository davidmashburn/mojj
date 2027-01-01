"""Dense local equality constraints, including singular and infeasible cases."""

from std.math import inf, nan
from std.sys import argv
from std.testing import assert_equal, assert_raises, assert_true
from mojj.constraints import Constraints, Termination, solve


@fieldwise_init
struct CircleLine(Constraints):
    var x: Float64

    def residual(self, p: List[Float64]) raises -> List[Float64]:
        return [p[0] * p[0] + p[1] * p[1] - 25, p[0] - self.x]

    def jacobian(self, p: List[Float64]) raises -> List[Float64]:
        return [2 * p[0], 2 * p[1], 1, 0]


@fieldwise_init
struct Circles(Constraints):
    var copies: Int

    def residual(self, p: List[Float64]) raises -> List[Float64]:
        var error = p[0] * p[0] + p[1] * p[1] - 25
        return List[Float64](length=self.copies, fill=error)

    def jacobian(self, p: List[Float64]) raises -> List[Float64]:
        var rows = List[Float64]()
        for _ in range(self.copies):
            rows.append(2 * p[0])
            rows.append(2 * p[1])
        return rows^


@fieldwise_init
struct CurvedPair(Constraints):
    def residual(self, p: List[Float64]) raises -> List[Float64]:
        var x = p[0]
        return [1.1 - x + 3 * x * x - 2 * x * x * x, 0.8 * x * x]

    def jacobian(self, p: List[Float64]) raises -> List[Float64]:
        var x = p[0]
        return [-1 + 6 * x - 6 * x * x, 1.6 * x]


def check_feasible_trial() raises:
    # The first step enters the tolerance box but increases the L2 norm.
    var model = CurvedPair()
    var result = solve(model, [0.], [1., 1.], max_iterations=1)
    assert_true(result.reason == Termination.FEASIBLE)
    assert_equal(result.iterations, 1)
    assert_equal(result.errors, model.residual(result.point))
    assert_true(abs(result.errors[0]) <= 1 and abs(result.errors[1]) <= 1)
    assert_equal(result.rank, 1)


@fieldwise_init
struct Constant(Constraints):
    var errors: List[Float64]
    var derivatives: List[Float64]

    def residual(self, p: List[Float64]) raises -> List[Float64]:
        return self.errors.copy()

    def jacobian(self, p: List[Float64]) raises -> List[Float64]:
        return self.derivatives.copy()


def check_derivatives() raises:
    var model = CircleLine(3)
    var p: List[Float64] = [3., -4.]
    var jac = model.jacobian(p)
    var h = Float64(1e-5)
    for j in range(2):
        var plus = p.copy()
        var minus = p.copy()
        plus[j] += h
        minus[j] -= h
        var a = model.residual(plus)
        var b = model.residual(minus)
        for i in range(2):
            assert_true(abs((a[i] - b[i]) / (2 * h) - jac[2 * i + j]) < 1e-8)


def check_branches(export: Bool) raises:
    var tolerances: List[Float64] = [1e-8, 1e-9]
    for line in range(3, 7, 3):
        var model = CircleLine(Float64(line))
        for y in range(-3, 4, 3):
            var result = solve(model, [3., Float64(y)], tolerances)
            assert_equal(result.errors, model.residual(result.point))
            assert_true(result.iterations > 0)
            if line == 3 and y != 0:
                assert_true(result.reason == Termination.FEASIBLE)
                assert_equal(result.rank, 2)
                assert_true(abs(result.point[0] - 3) <= 1e-9)
                assert_true(abs(result.point[1] - (4. if y > 0 else -4.)) < 1e-8)
                assert_true(abs(result.errors[0]) <= tolerances[0])
            else:
                assert_true(result.reason == Termination.STALLED)
                assert_true(abs(result.errors[1]) > tolerances[1])
                if y == 0:
                    assert_equal(result.rank, 1)
                    assert_equal(result.point[1], 0.)
                if line == 6:
                    assert_true(abs(result.point[0] - 5.46636171) < 1e-7)
                    assert_true(abs(result.point[1]) < 1e-6)
            if export:
                print(line, y, result.point[0], result.point[1], result.errors[0], result.errors[1])


def check_rank() raises:
    for copies in range(1, 4):
        var tolerances = List[Float64](length=copies, fill=1e-8)
        # A zero first column requires pivoting, even for a single row.
        var result = solve(Circles(copies), [0., 4.], tolerances)
        assert_true(result.reason == Termination.FEASIBLE)
        assert_equal(result.rank, 1)
        assert_true(abs(result.point[1] - 5) < 1e-8)
    var origin = solve(Circles(1), [0., 0.], [1e-8])
    assert_equal(origin.rank, 0)
    assert_true(origin.reason == Termination.STALLED)
    var small = Constant([0., 0.], [1., 0., 0., 1e-10])
    assert_equal(solve(small, [0., 0.], [1., 1.]).rank, 2)
    assert_equal(solve(small, [0., 0.], [1., 1.], rank_rtol=1e-9).rank, 1)
    assert_equal(solve(small, [0., 0.], [1., 1e3]).rank, 1)


def check_budget() raises:
    var model = CircleLine(3)
    var tol: List[Float64] = [1e-8, 1e-9]
    var root = solve(model, [3., 4.], tol, max_iterations=0)
    assert_true(root.reason == Termination.FEASIBLE)
    assert_equal(root.iterations, 0)
    var early = solve(model, [3., 3.], tol, max_iterations=1)
    assert_true(early.reason == Termination.ITERATION_LIMIT)
    assert_equal(early.iterations, 1)
    assert_true(abs(early.errors[0]) < 7)
    # A near-axis step overshoots badly. Rejection preserves the seed.
    var rejected = solve(model, [3., 0.1], tol, max_iterations=1)
    assert_true(rejected.reason == Termination.ITERATION_LIMIT)
    assert_equal(rejected.point, [3., 0.1])
    var recovered = solve(model, [3., 0.1], tol)
    assert_true(recovered.reason == Termination.FEASIBLE)


def check_inputs() raises:
    var model = Constant([1.], [1.])
    with assert_raises(contains="dimensions"):
        _ = solve(model, [], [1.])
    with assert_raises(contains="dimensions"):
        _ = solve(model, [1.], [])
    with assert_raises(contains="iteration limit"):
        _ = solve(model, [1.], [1.], max_iterations=-1)
    with assert_raises(contains="rank tolerance"):
        _ = solve(model, [1.], [1.], rank_rtol=nan[DType.float64]())
    with assert_raises(contains="positive finite"):
        _ = solve(model, [1.], [0.])
    with assert_raises(contains="positive finite"):
        _ = solve(model, [1.], [inf[DType.float64]()])
    with assert_raises(contains="coordinates"):
        _ = solve(model, [nan[DType.float64]()], [1.])
    with assert_raises(contains="size"):
        _ = solve(model, [1.], [1., 1.])
    with assert_raises(contains="size"):
        _ = solve(model, [1., 2.], [1.])
    with assert_raises(contains="finite scaled"):
        _ = solve(Constant([1.], [inf[DType.float64]()]), [1.], [1.])


def main() raises:
    check_derivatives()
    check_branches(len(argv()) > 1 and argv()[1] == "--export")
    check_rank()
    check_feasible_trial()
    check_budget()
    check_inputs()
