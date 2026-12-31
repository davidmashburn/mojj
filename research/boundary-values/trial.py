#!/usr/bin/env python3
"""Select a second integral from two heights, using exact rational arithmetic."""
from fractions import Fraction as Q
from itertools import combinations, product
from pathlib import Path
from runpy import run_path

anchor = run_path(str(Path(__file__).resolve().parents[1] / "anchoring/anchors.py"))
evaluate = anchor["deferred_at"]
horner = anchor["horner"]
integrate = anchor["reference"]["ordinary_integral"]


def two_heights(base, left, right):
    """Return value and slope at zero for p'' = base."""
    (a, u), (b, v) = left, right
    for x in (a, b):
        anchor["check_inputs"](base, x, (u, v))
    if a == b:
        raise ValueError("underdetermined" if u == v else "inconsistent")
    ra = u - evaluate(base, (0, 0), a)
    rb = v - evaluate(base, (0, 0), b)
    slope = (rb - ra) / (b - a)
    return ra - a * slope, slope


def sweep():
    bases = ((0,), (2,), (0, 1), (2, -6, 12), (0,) * 30 + (1,))
    points = (-2, Q(-1, 3), 0, Q(1, 2), 2)
    values = (Q(0), Q(-3, 2), Q(5, 7))
    cases = 0
    for base, intercept, slope, (a, b) in product(bases, values, values, combinations(points, 2)):
        # Construct complete polynomials independently in ordinary powers.
        velocity = integrate(tuple(map(Q, base)), slope)
        curve = integrate(velocity, intercept)
        left, right = (a, horner(curve, a)), (b, horner(curve, b))
        actual = two_heights(base, left, right)
        assert actual == (intercept, slope) == two_heights(base, right, left)
        assert actual == anchor["zero_origin_data"](base, a, (left[1], horner(velocity, a)))
        for x in points:
            assert evaluate(base, actual, x) == horner(curve, x)
        cases += 1
    print(cases, "problems, each reversed,", cases * len(points), "point comparisons")


def witnesses():
    base = (0, 1)
    chosen = two_heights(base, (6, 42), (12, 300))
    assert chosen == (0, 1) == anchor["zero_origin_data"](base, 6, (42, 19))
    shifted = two_heights(base, (6, 47), (12, 305))
    assert shifted == (5, 1)
    for slots in (chosen, shifted):
        assert evaluate(base, slots, 12) - evaluate(base, slots, 6) == 258
    anchor["rejects"]("underdetermined", two_heights, base, (6, 42), (6, 42))
    anchor["rejects"]("inconsistent", two_heights, base, (6, 42), (6, 47))

    # The uncorrected quadratic can overflow even if the selected curve fits.
    a = 2**32
    assert not anchor["fits"](evaluate((2,), (0, 0), a))
    assert two_heights((2,), (a, 0), (a + 1, a + 1)) == (0, -a)
    assert anchor["zero_origin_data"]((2,), a, (0, a)) == (0, -a)
    print("displacement, coincident points and range witness passed")


if __name__ == "__main__":
    sweep()
    witnesses()
