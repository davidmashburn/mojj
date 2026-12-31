"""Exact reference experiment for repeated univariate integration, not production code."""
from dataclasses import dataclass
from fractions import Fraction as Q
from itertools import product
from math import factorial


@dataclass(frozen=True, eq=False)
class Parameter:
    """Identity is local to an integration, independent of the display name."""


def integrate(poly):
    # Entry k is the coefficient of x^k/k!, i.e. the kth derivative at zero.
    return (Parameter(), *poly)


def differentiate(poly):
    return poly[1:] or (Q(0),)


def at(poly, x, bindings):
    total = Q(0)
    for k, value in enumerate(poly):
        if isinstance(value, Parameter):
            if value not in bindings:
                raise ValueError("unresolved integration constant")
            value = bindings[value]
        total += value * Q(x) ** k / factorial(k)
    return total


def ordinary_integral(coeffs, constant):
    return (constant, *(v / k for k, v in enumerate(coeffs, 1)))


def horner(coeffs, x):
    result = Q(0)
    for v in reversed(coeffs):
        result = result * x + v
    return result


def deferred_at(base, newest_first, x):
    """Keep ordinary coefficients unchanged and divide only during evaluation."""
    depth = len(newest_first)
    total = Q(0)
    for degree in reversed(range(len(base) + depth)):
        if degree < depth:
            term = Q(newest_first[degree])
            start = 1
        else:
            term = Q(base[degree - depth])
            start = degree - depth + 1
        for divisor in range(start, degree + 1):
            term /= divisor
        total = total * x + term
    return total


def check():
    identity = (Q(0), Q(1))
    once = integrate(identity)
    twice = integrate(once)
    newest, first = twice[:2]
    assert newest is not first and first is once[0]
    assert differentiate(twice) == once
    assert integrate(identity)[0] is not first
    assert integrate(differentiate((Q(7), Q(2))))[0] != 7
    choices = {first: Q(4), newest: Q(-3)}
    assert at(twice, 2, choices) == Q(8, 6) + 4 * 2 - 3
    assert at(twice, 2, choices) - at(twice, 2, choices) == 0
    try:
        at(twice, 2, {first: Q(4)})
    except ValueError as exc:
        assert str(exc) == "unresolved integration constant"
    else:
        raise AssertionError("missing constant accepted")

    position = integrate((Q(0), Q(2)))
    c = position[0]
    fixed = {c: Q(11) - at(position, 3, {c: Q(0)})}
    assert fixed[c] == 2 and at(position, 3, fixed) == 11
    for value in (Q(-17), Q(0), Q(2), Q(5, 7)):
        assert at(position, 5, {c: value}) - at(position, 3, {c: value}) == 16
    # The second integral still depends on the first constant after differencing.
    assert at(twice, 1, choices) - at(twice, 0, choices) == Q(1, 6) + 4

    cases = 0
    for raw in product(range(-2, 3), repeat=4):
        ordinary = tuple(map(Q, raw))
        divided = tuple(v * factorial(i) for i, v in enumerate(ordinary))
        values = {}
        constants = []
        for order, value in enumerate((Q(3, 2), Q(-4), Q(2, 3)), 1):
            constants.insert(0, value)
            before = divided
            divided = integrate(divided)
            assert differentiate(divided) == before
            values[divided[0]] = value
            ordinary = ordinary_integral(ordinary, value)
            for x in (Q(-2), Q(-1, 3), Q(0), Q(1, 2), Q(3)):
                expected = horner(ordinary, x)
                assert at(divided, x, values) == expected, (raw, order, x)
                assert deferred_at(raw, constants, x) == expected, (raw, order, x)
                cases += 1
    assert deferred_at((0,) * 21 + (1,), [Q(0)], 1) == Q(1, 22)
    # Integer slots must stay exact during the factorial divisions.
    assert deferred_at((0,), (0, 0, 1), Q(1, 3)) == Q(1, 18)
    assert factorial(20) < 2**63 <= factorial(21)
    print(cases, "cases agree across divided powers, deferred scaling and ordinary-power Horner")
    print("first unit monomial exceeding Int64 after factorial scaling: x^21")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("enable Python assertions")
    check()
