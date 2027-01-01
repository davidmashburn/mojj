"""Finite operations on scalar formula graphs in local coordinates."""
from ._rational import _Rat
from ._formula import Formula, _Op, _ZERO, _ONE

comptime _MAX_ORDER = 12
comptime _MAX_TAYLOR_TERMS = 2048
comptime _BOTH = 0
comptime _LEFT = -1
comptime _RIGHT = 1
comptime _UNKNOWN = "undetermined"
comptime _DISAGREE = "does not exist"
comptime _POSITIVE = "+infinity"
comptime _NEGATIVE = "-infinity"


def _bounded(mut f: Formula, root: Int, axis: Int, bounds: List[Float64]) raises -> Int:
    var coefficients = f._poly(root, axis)
    if bounds[0] == bounds[1]:
        return _ZERO
    var a = f._constant(bounds[0])
    var b = f._constant(bounds[1])
    var lower = _ONE
    var upper = _ONE
    var total = _ZERO
    for j in range(len(coefficients)):
        lower = f._binary(_Op.MUL, lower, a)
        upper = f._binary(_Op.MUL, upper, b)
        if coefficients[j] == _ZERO:
            continue
        var width = f._binary(_Op.SUB, upper, lower)
        var degree = f._constant(Float64(j + 1))
        var moment = f._binary(_Op.DIV, width, degree)
        var term = f._binary(_Op.MUL, coefficients[j], moment)
        total = f._binary(_Op.ADD, total, term)
    return total


def _expand(mut f: Formula, root: Int, center: List[Int], offsets: List[Int],
            first: Int, repeat: Int, remaining: Int, monomial: Int, factorial: Int,
            mut budget: Int) raises -> Int:
    # Nondecreasing axis sequences visit each multi-index exactly once.
    # Repeating axis i divides by the next factor in alpha_i!.
    if budget == 0:
        raise Error("Taylor term limit exceeded")
    budget -= 1
    var value = f._replace(root, center)
    var divisor = f._constant(Float64(factorial))
    var coefficient = f._binary(_Op.DIV, value, divisor)
    var total = f._binary(_Op.MUL, coefficient, monomial)
    if remaining:
        for i in range(first, len(center)):
            var d = f._partial(root, i)
            if d == _ZERO:
                continue
            var count = repeat + 1 if i == first else 1
            var product = f._binary(_Op.MUL, monomial, offsets[i])
            var term = _expand(
                f, d, center, offsets, i, count, remaining - 1, product, factorial * count, budget
            )
            total = f._binary(_Op.ADD, total, term)
    return total


def _taylor(mut f: Formula, root: Int, dim: Int, order: Int,
            coordinates: List[Float64]) raises -> Int:
    if coordinates and len(coordinates) != dim:
        raise Error("Taylor center needs one value per coordinate")
    var center = List[Int]()
    var offsets = List[Int]()
    for i in range(dim):
        var c = f._constant(coordinates[i]) if coordinates else _ZERO
        center.append(c)
        offsets.append(f._binary(_Op.SUB, i, c))
    var budget = _MAX_TAYLOR_TERMS
    return _expand(f, root, center, offsets, 0, 0, order, _ONE, 1, budget)


def _evaluate(mut f: Formula, coefficients: List[Int], x: Int) raises -> Int:
    var value = _ZERO
    for j in range(len(coefficients) - 1, -1, -1):
        var product = f._binary(_Op.MUL, value, x)
        value = f._binary(_Op.ADD, product, coefficients[j])
    return value


def _add_difference(mut f: Formula, mut terms: List[Int], k: Int, scale: Int,
                    op: _Op) raises:
    # Delta x^k = sum_{j<k} choose(k,j) x^j. k <= 33.
    var choose = 1
    for j in range(k):
        var weight = f._constant(Float64(choose))
        var term = f._binary(_Op.MUL, scale, weight)
        terms[j] = f._binary(op, terms[j], term)
        choose = choose * (k - j) // (j + 1)


def _prefix_formula(mut f: Formula, coefficients: List[Int]) raises -> Int:
    # Keep integer prefix values exact for small counts by dividing once
    # after Horner evaluation. Fall back if rescaling would overflow.
    var common = 1
    for i in coefficients:
        if not Bool(f._nodes[i].exact):
            return _evaluate(f, coefficients, 0)
        var den = f._nodes[i].exact.value().den
        var factor = _Rat(den, common).num
        if common > Int.MAX // factor:
            return _evaluate(f, coefficients, 0)
        common *= factor
    if common == 1:
        return _evaluate(f, coefficients, 0)
    var scaled = List[Int]()
    for i in coefficients:
        var q = f._nodes[i].exact.value().copy()
        var num = Int128(q.num) * Int128(common // q.den)
        if num < Int128(Int.MIN) or num > Int128(Int.MAX):
            return _evaluate(f, coefficients, 0)
        scaled.append(f._fraction(_Rat(Int(num))))
    var numerator = _evaluate(f, scaled, 0)
    var denominator = f._fraction(_Rat(common))
    return f._binary(_Op.DIV, numerator, denominator)


def _prefix(mut f: Formula, root: Int, bounds: List[Float64]) raises -> Int:
    var residual = f._poly(root, 0)
    if bounds and bounds[0] == bounds[1]:
        return _ZERO
    var solution = List[Int](length=len(residual) + 1, fill=_ZERO)
    for k in range(len(residual), 0, -1):
        if residual[k-1] != _ZERO:
            var degree = f._constant(Float64(k))
            solution[k] = f._binary(_Op.DIV, residual[k-1], degree)
            _add_difference(f, residual, k, solution[k], _Op.SUB)
    if not bounds:
        return _prefix_formula(f, solution)
    var a = f._constant(bounds[0])
    var b = f._constant(bounds[1])
    var lower = _evaluate(f, solution, a)
    var upper = _evaluate(f, solution, b)
    return f._binary(_Op.SUB, upper, lower)


def _has_call(f: Formula, root: Int, *, varying_only: Bool = False) -> Bool:
    # Track dependence on the local slot so constant calls can serve as
    # polynomial coefficients, including the C in an antidifference.
    var depends = List[Bool](length=root + 1, fill=False)
    var found = List[Bool](length=root + 1, fill=False)
    depends[0] = True
    for i in range(root + 1):
        ref node = f._nodes[i]
        for child in node.args:
            depends[i] = depends[i] or depends[child]
            found[i] = found[i] or found[child]
        if varying_only:
            if depends[i] and node.op in (_Op.SIN, _Op.COS, _Op.CALL):
                found[i] = True
        elif node.op == _Op.CALL:
            found[i] = True
    return found[root]


def _difference(mut f: Formula, root: Int) raises -> Int:
    if _has_call(f, root, varying_only=True):
        var shifted = f._binary(_Op.ADD, 0, _ONE)
        var upper = f._replace(root, [shifted])
        return f._binary(_Op.SUB, upper, root)
    var coefficients = f._poly(root, 0)
    var terms = List[Int](length=len(coefficients) - 1, fill=_ZERO)
    for k in range(1, len(coefficients)):
        if coefficients[k] != _ZERO:
            _add_difference(f, terms, k, coefficients[k], _Op.ADD)
    return _evaluate(f, terms, 0)


struct _LocalSeries:
    var coefficients: List[Int]
    var derivative: Int

    def __init__(out self, mut f: Formula, root: Int, center: List[Int]) raises:
        self.derivative = root
        self.coefficients = []
        if not _has_call(f, root, varying_only=True):
            # Expand p(c+h) once. Repeated product rules on e.g. h^16
            # would exhaust the graph before reaching the search bound.
            var shift = f._binary(_Op.ADD, 0, center[0])
            var shifted = f._replace(root, [shift])
            self.coefficients = f._poly(shifted, 0)

    def coefficient(mut self, mut f: Formula, center: List[Int], k: Int,
                    factorial: Int) raises -> Int:
        if self.coefficients:
            return self.coefficients[k] if k < len(self.coefficients) else _ZERO
        if k:
            self.derivative = f._partial(self.derivative, 0)
        var value = f._replace(self.derivative, center)
        var divisor = f._constant(Float64(factorial))
        return f._binary(_Op.DIV, value, divisor)


def _limit(mut f: Formula, a: Int, b: Int, point: Float64, side: Int) raises -> Int:
    if _has_call(f, a) or _has_call(f, b):
        f._outcome = _UNKNOWN
        return _ZERO
    var center: List[Int] = [f._constant(point)]
    if b == _ONE:
        return f._replace(a, center)
    var top = _LocalSeries(f, a, center)
    var bottom = _LocalSeries(f, b, center)
    var factorial = 1
    var first = -1
    var negative = False
    for k in range(_MAX_ORDER + 1):
        if k:
            factorial *= k
        var denominator = bottom.coefficient(f, center, k, factorial)
        var numerator = _ZERO
        if first < 0:
            numerator = top.coefficient(f, center, k, factorial)
        if denominator != _ZERO:
            if f._nodes[denominator].op != _Op.NUMBER:
                break
            if first < 0:
                return f._binary(_Op.DIV, numerator, denominator)
            var odd = (k - first) % 2 == 1
            negative = negative != (f._nodes[denominator].number < 0)
            if odd and side == _BOTH:
                f._outcome = _DISAGREE
            else:
                if odd and side == _LEFT:
                    negative = not negative
                f._outcome = _NEGATIVE if negative else _POSITIVE
            return _ZERO
        if first < 0 and numerator != _ZERO:
            if f._nodes[numerator].op != _Op.NUMBER:
                break
            first = k
            negative = f._nodes[numerator].number < 0
    f._outcome = _UNKNOWN
    return _ZERO
