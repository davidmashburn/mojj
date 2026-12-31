"""Exact endpoint dependencies for one zero-origin polynomial family."""
from collections import Counter
from fractions import Fraction as Q
from itertools import product
from math import factorial
from pathlib import Path
from runpy import run_path

ref = run_path(str(Path(__file__).resolve().parents[1] / "symbolic/families.py"))
Parameter = ref["Parameter"]
deferred_at = ref["deferred_at"]


class NeedsValues(ValueError):
    """Arguments are the surviving, unbound parameter identities."""


def difference(base, slots, a, b, bindings):
    """One valid family, one set of independent bindings, exact endpoints."""
    if a == b:
        return Q(0)
    symmetric = a == -b

    def active(j):
        return j > 0 and (not symmetric or j % 2 != 0)

    missing = [key for j, key in enumerate(slots) if active(j) and key not in bindings]
    if missing:
        raise NeedsValues(*missing)
    # Remove proven zero contributions, including bound terms, before evaluation.
    values = tuple(Q(bindings[key]) if active(j) else Q(0) for j, key in enumerate(slots))
    kept = tuple(c if active(len(slots) + k) else 0 for k, c in enumerate(base))
    return deferred_at(kept, values, b) - deferred_at(kept, values, a)


def coefficients(base, slots, a, b, bindings):
    """Reference 1. Subtract the two endpoint coefficient rows exactly."""
    r = len(slots)
    fixed = sum(Q(c * factorial(k), factorial(k + r)) * (b**(k+r) - a**(k+r))
                for k, c in enumerate(base))
    weights = {}
    for j, key in enumerate(slots):
        weight = (b**j - a**j) / Q(factorial(j))
        if key in bindings:
            fixed += weight * bindings[key]
        elif weight:
            weights[key] = weight
    return fixed, weights


def probe(base, left, right, a, b, bindings):
    """Reference 2. Evaluate ordinary polynomials while varying each free ID."""
    def at(keys, x, varying=None):
        terms = tuple(map(Q, base))
        for key in reversed(keys):
            initial = bindings.get(key, Q(int(key is varying)))
            terms = ref["ordinary_integral"](terms, initial)
        return ref["horner"](terms, x)

    fixed = at(right, b) - at(left, a)
    weights = {}
    for key in (set(left) | set(right)) - bindings.keys():
        change = at(right, b, key) - at(left, a, key) - fixed
        if change:
            weights[key] = change
    return fixed, weights


def sweep():
    counts = Counter()
    points = tuple(map(Q, (-2, Q(-1, 2), 0, Q(1, 2), 2)))
    for depth in range(1, 4):
        slots = tuple(Parameter() for _ in range(depth))
        for mask in product((False, True), repeat=depth):
            bindings = {key: value for key, value, bound in
                        zip(slots, (Q(7), Q(-3, 2), Q(2, 3)), mask) if bound}
            for base, a, b in product(((0,), (1,), (0, 1), (0, 2), (-2, 3, -1)),
                                      points, points):
                fixed, weights = coefficients(base, slots, a, b, bindings)
                assert (fixed, weights) == probe(base, slots, slots, a, b, bindings)
                try:
                    result = difference(base, slots, a, b, bindings)
                except NeedsValues as error:
                    assert weights and error.args == tuple(weights)
                    counts["needs choices"] += 1
                else:
                    assert not weights and result == fixed
                    assert difference(base, slots, b, a, bindings) == -result
                    counts["numeric"] += 1
                    if not all(mask):
                        counts["rejected by full selection"] += 1
                    if not all(mask[1:]):
                        if a == b:
                            counts["missed equal"] += 1
                        else:
                            assert a == -b
                            counts["missed symmetric"] += 1
    assert counts["numeric"] + counts["needs choices"] == 1750
    print(dict(counts))


def sharing():
    c1, c2, c3 = Parameter(), Parameter(), Parameter()
    slots = (c3, c2, c1)
    assert coefficients((0, 1), slots, -2, 2, {}) == (0, {c2: 4})
    assert difference((0, 1), slots, -2, 2, {c2: 3}) == 12
    assert difference((0, 1), slots, 2, -2, {c2: 3}) == -12
    # For a free (x-1)^2/2 term, evaluate the endpoints in coordinates h=x-1.
    assert coefficients((0,), slots, -3, 1, {c2: 0}) == (0, {c1: -4})
    assert coefficients((0,), slots, -2, 2, {c2: 0}) == (0, {})
    assert coefficients((0, 1), (c2, c1), 0, 1, {}) == (Q(1, 6), {c1: 1})
    assert difference((0, 2), (c1,), 3, 5, {}) == 16
    assert probe((0, 1), slots, tuple(list(slots)), 2, 2, {}) == (0, {})
    # Different families are subtraction of separate choices, not definite integration.
    fresh = Parameter()
    siblings = (fresh, c2, c1)
    assert probe((0, 1), slots, siblings, 2, 2, {}) == (0, {fresh: 1, c3: -1})
    other = tuple(Parameter() for _ in slots)
    assert len(probe((0, 1), slots, other, 2, 2, {})[1]) == 6
    print("equal, reversed, symmetric, copied, sibling and independent cases passed")


def limits():
    lo, hi = -(2**63), 2**63 - 1

    def fits(value):
        return lo <= value.numerator <= hi and value.denominator <= hi

    slots = tuple(Parameter() for _ in range(3))
    # No power or endpoint result is needed to decide dependency.
    assert difference((0, 1), slots, lo, lo, {}) == 0
    assert not fits(lo**4)
    assert not fits(hi - (-hi))
    assert difference((0, 1), slots, -hi, hi, {slots[1]: Q(1, 2)}) == hi
    # Distinct large endpoints. Neither square fits, but their difference does.
    a, b = 2**32, 2**32 + 1
    assert not fits(a*a) and not fits(b*b)
    assert difference((0, 2), slots[:1], a, b, {}) == (b-a)*(b+a) == 2**33 + 1
    # Reversing the interval changes representability at the signed minimum.
    assert difference((1,), slots[:1], 0, lo, {}) == lo
    assert not fits(difference((1,), slots[:1], lo, 0, {}))
    print("signed-64 representability witnesses passed")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("enable Python assertions")
    sweep()
    sharing()
    limits()
