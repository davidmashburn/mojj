"""Local equality constraints with small dense Float64 Jacobians."""

from std.math import isfinite, sqrt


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


def _hypot(x: Float64, y: Float64) -> Float64:
    # Keep the squares bounded without introducing another libc hypot
    # declaration alongside the symbolic evaluator's math bindings.
    var scale = max(abs(x), abs(y))
    if scale == 0 or not isfinite(scale):
        return scale
    var ratio = min(abs(x), abs(y)) / scale
    return scale * sqrt(1 + ratio * ratio)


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


def _eliminate(mut a: List[Float64], rows: Int, width: Int, k: Int) raises:
    """Givens rotations clear column k, rotating any appended RHS too."""
    var top = k * width
    for i in range(k + 1, rows):
        var bottom = i * width
        var x = a[top + k]
        var y = a[bottom + k]
        if y == 0:
            continue
        var r = _hypot(x, y)
        if not isfinite(r):
            raise Error("QR overflow")
        var c = x / r
        var s = y / r
        a[top + k] = r
        a[bottom + k] = 0
        for j in range(k + 1, width):
            var u = a[top + j]
            var v = a[bottom + j]
            a[top + j] = c * u + s * v
            a[bottom + j] = c * v - s * u


def _rank(var a: List[Float64], m: Int, n: Int, rtol: Float64) raises -> Int:
    """Recompute remaining column norms before each pivot on undamped J."""
    var threshold = Float64(0)
    for k in range(min(m, n)):
        var pivot = k
        var largest = Float64(0)
        for j in range(k, n):
            var norm = Float64(0)
            for i in range(k, m):
                norm = _hypot(norm, a[i * n + j])
            if norm > largest:
                largest = norm
                pivot = j
        if not isfinite(largest):
            raise Error("Jacobian column norm overflow")
        if k == 0:
            threshold = rtol * largest
        if largest <= threshold:
            return k
        if pivot != k:
            for i in range(m):
                var tmp = a[i * n + k]
                a[i * n + k] = a[i * n + pivot]
                a[i * n + pivot] = tmp
        _eliminate(a, m, n, k)
    return min(m, n)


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
    while True:
        var feasible = True
        for i in range(m):
            if abs(raw[i]) > tolerances[i]:
                feasible = False
        if feasible:
            reason = Termination.FEASIBLE
            break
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
        ratio = _norm(next_errors) / norm
        var gain = (1 - ratio) * (1 + ratio) / predicted
        if gain < 0.25:
            damping *= 2
        elif gain > 0.75:
            damping *= 0.5
        if gain > 0:
            point = candidate^
            raw = next_raw^
            errors = next_errors^
            jac = _scaled(model.jacobian(point), tolerances, n)
    return Solution(point^, raw^, _rank(jac^, m, n, rank_rtol), trials, reason)
