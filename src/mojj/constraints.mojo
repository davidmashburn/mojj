"""Local equality constraints with small dense Float64 Jacobians."""

from std.math import isfinite
from ._qr import _eliminate, _hypot, _pivoted_qr


trait Constraints:
    """Prepare once. Return unscaled errors and their row-major derivatives."""

    def residual(self, point: List[Float64]) raises -> List[Float64]:
        ...

    def jacobian(self, point: List[Float64]) raises -> List[Float64]:
        ...


@fieldwise_init
struct Termination(Equatable, ImplicitlyCopyable):
    var _tag: Int

    def __eq__(self, other: Self) -> Bool:
        return self._tag == other._tag

    def __ne__(self, other: Self) -> Bool:
        return not self == other

    comptime FEASIBLE = Self(0)
    comptime STALLED = Self(1)
    comptime ITERATION_LIMIT = Self(2)


@fieldwise_init
struct Solution:
    var point: List[Float64]
    var errors: List[Float64]
    var rank: Int
    var iterations: Int
    var reason: Termination


def _norm(values: List[Float64]) -> Float64:
    var total = Float64(0)
    for v in values:
        total = _hypot(total, v)
    return total


def _scaled(
    values: List[Float64], tolerances: List[Float64], width: Int,
) raises -> List[Float64]:
    if len(values) != len(tolerances) * width:
        raise Error("unexpected residual or Jacobian size")
    var scaled = List[Float64](capacity=len(values))
    for i in range(len(values)):
        var value = values[i] / tolerances[i // width]
        if not isfinite(value):
            raise Error("expected finite scaled errors and derivatives")
        scaled.append(value)
    return scaled^


def _step(
    jac: List[Float64], errors: List[Float64], n: Int, damping: Float64,
) raises -> List[Float64]:
    # Solve [J; damping I] d ~= [-errors; 0] without forming J^T J.
    var m = len(errors)
    var width = n + 1
    var a = List[Float64](length=(m + n) * width, fill=0)
    for i in range(m):
        for j in range(n):
            a[i * width + j] = jac[i * n + j]
        a[i * width + n] = -errors[i]
    for j in range(n):
        a[(m + j) * width + j] = damping
    for j in range(n):
        _eliminate(a, m + n, width, j)
    var step = List[Float64](length=n, fill=0)
    for i in range(n - 1, -1, -1):
        var value = a[i * width + n]
        for j in range(i + 1, n):
            value -= a[i * width + j] * step[j]
        step[i] = value / a[i * width + i]
    return step^


def _feasible(errors: List[Float64], tolerances: List[Float64]) -> Bool:
    for i in range(len(errors)):
        if abs(errors[i]) > tolerances[i]:
            return False
    return True


def solve[C: Constraints](
    model: C, seed: List[Float64], tolerances: List[Float64],
    max_iterations: Int = 100, rank_rtol: Float64 = 1e-12,
) raises -> Solution:
    """Stop at componentwise feasibility, numerical stall, or the trial budget."""
    var n = len(seed)
    var m = len(tolerances)
    if not n or not m or max_iterations < 0 or not (rank_rtol >= 0 and rank_rtol < 1):
        raise Error("invalid dimensions, iteration limit or rank tolerance")
    for t in tolerances:
        if not isfinite(t) or t <= 0:
            raise Error("expected positive finite tolerances")
    for x in seed:
        if not isfinite(x):
            raise Error("expected finite coordinates")

    var point = seed.copy()
    var raw = model.residual(point)
    var errors = _scaled(raw, tolerances, 1)
    var jac = _scaled(model.jacobian(point), tolerances, n)
    var damping = _norm(jac) * 0.01
    var trials = 0
    var reason = Termination.STALLED
    var feasible = _feasible(raw, tolerances)
    while not feasible:
        if trials == max_iterations:
            reason = Termination.ITERATION_LIMIT
            break
        if damping == 0:
            break
        var norm = _norm(errors)
        if not isfinite(norm) or not isfinite(damping):
            raise Error("scaled norm overflow")
        trials += 1
        var step = _step(jac, errors, n, damping)
        var candidate = point.copy()
        for j in range(n):
            candidate[j] += step[j]
            if not isfinite(candidate[j]):
                raise Error("nonfinite trial point")
        if candidate == point:
            break

        # Compare fractional decreases in the undamped squared residual.
        var linear = errors.copy()
        for i in range(m):
            for j in range(n):
                linear[i] += jac[i * n + j] * step[j]
        var ratio = _norm(linear) / norm
        var predicted = (1 - ratio) * (1 + ratio)
        if predicted <= 0:
            break
        var next_raw = model.residual(candidate)
        var next_errors = _scaled(next_raw, tolerances, 1)
        feasible = _feasible(next_raw, tolerances)
        ratio = _norm(next_errors) / norm
        var gain = (1 - ratio) * (1 + ratio) / predicted
        if gain < 0.25:
            damping *= 2
        elif gain > 0.75:
            damping *= 0.5
        # A point inside every tolerance can have a larger weighted norm.
        if feasible or gain > 0:
            point = candidate^
            raw = next_raw^
            errors = next_errors^
            jac = _scaled(model.jacobian(point), tolerances, n)
    if feasible:
        reason = Termination.FEASIBLE
    var pivots = List[Int](capacity=n)
    for j in range(n):
        pivots.append(j)
    var rank = _pivoted_qr(jac, m, pivots, rank_rtol)
    return Solution(point^, raw^, rank, trials, reason)
