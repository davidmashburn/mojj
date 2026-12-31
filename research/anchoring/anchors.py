"""Ordinary powers about a supplied point versus deferred scaling about zero."""
from fractions import Fraction as Q
from itertools import product
from math import comb, factorial
from pathlib import Path
from runpy import run_path

reference = run_path(str(Path(__file__).resolve().parents[1] / "symbolic/families.py"))
deferred_at = reference["deferred_at"]
horner = reference["horner"]
integrate = reference["integrate"]

MAX_DEGREE = 32
MAX_DEPTH = 3
MIN_INT = -(2**63)
MAX_INT = 2**63 - 1


def check_inputs(base, a, data):
    if not base or (len(base) > 1 and base[-1] == 0):
        raise ValueError("expected canonical coefficients")
    if not 1 <= len(data) <= MAX_DEPTH or len(base) - 1 + len(data) > MAX_DEGREE:
        raise ValueError("degree or depth outside trial")
    if any(type(v) is not int or not MIN_INT <= v <= MAX_INT for v in base):
        raise ValueError("expected Int64 input coefficients")
    if any(type(v) not in (int, Q) for v in (a, *data)):
        raise ValueError("expected exact, complete initial data")


def translate(base, a):
    """Ordinary coefficients of f(a + h), in ascending powers of h."""
    return tuple(sum(base[k] * comb(k, j) * Q(a)**(k-j)
                     for k in range(j, len(base)))
                 for j in range(len(base)))


def local_member(base, a, data):
    check_inputs(base, a, data)
    terms = translate(base, a)
    for initial in reversed(data):
        terms = (Q(initial), *(c / i for i, c in enumerate(terms, 1)))
    # Only a fully selected member may discard high zero coefficients.
    while len(terms) > 1 and not terms[-1]:
        terms = terms[:-1]
    return terms


def zero_origin_data(base, a, data):
    """Solve from the highest derivative down using only the old evaluator."""
    check_inputs(base, a, data)
    slots = ()
    for initial in reversed(data):
        offset = deferred_at(base, (Q(0), *slots), a)
        slots = (Q(initial) - offset, *slots)
    return slots


def select(base, keys, a, data, bindings):
    """Return new bindings for an existing family's slots, preserving aliases."""
    if len(keys) != len(data):
        raise ValueError("wrong number of initial derivatives")
    result = dict(bindings)
    for key, value in zip(keys, zero_origin_data(base, a, data)):
        if key in result and result[key] != value:
            raise ValueError("inconsistent")
        result[key] = value
    return result


def derivative(terms):
    return tuple(i * terms[i] for i in range(1, len(terms))) or (Q(0),)


def sweep():
    families = evaluations = 0
    bases = [(0,)] + [raw for n in range(1, 4)
                      for raw in product(range(-2, 3), repeat=n) if raw[-1]]
    for base, depth, a, values in product(
        bases, range(1, MAX_DEPTH + 1), (0, -2, Q(2, 3)),
        ((0, 0, 0), (Q(-3, 2), 4, Q(1, 3)))
    ):
        data = values[:depth]
        local = local_member(base, a, data)
        slots = zero_origin_data(base, a, data)
        # Check the complete polynomial identity independently of sample points.
        global_terms = translate(local, -a)
        for initial, slot in zip(data, slots):
            assert horner(global_terms, a) == initial and global_terms[0] == slot
            global_terms = derivative(global_terms)
        assert global_terms == base
        families += 1
        for x in (-1, Q(1, 2), 3):
            assert horner(local, x-a) == deferred_at(base, slots, x)
            evaluations += 1
    print(len(bases), "canonical inputs,", families, "initial-value problems,",
          evaluations, "point comparisons")


def solve_one(weight, residual):
    if weight:
        return Q(residual) / weight
    raise ValueError("inconsistent" if residual else "underdetermined")


def rejects(reason, fn, *args):
    try:
        fn(*args)
    except ValueError as error:
        assert str(error) == reason
    else:
        raise AssertionError("accepted " + reason)


def choices():
    velocity = (0, 2)
    assert zero_origin_data(velocity, 3, (11,)) == (2,)
    position = local_member(velocity, 3, (11,))
    assert position == (11, 6, 1) and horner(position, 5-3) == 27
    for value in (-8, 0, 11, Q(4, 3)):
        p = local_member(velocity, 3, (value,))
        delta = lambda a, b: horner(p, b-3) - horner(p, a-3)
        assert (delta(3, 5), delta(5, 3), delta(5, 5)) == (16, -16, 0)
    assert local_member((0,), 0, (7,)) == (7,)
    assert local_member((0,), 0, (0, 0)) == (0,)
    assert local_member((2,), 0, (0,)) != (7, 2)  # D(7+2x) loses 7.
    assert local_member((2,), 0, (7,)) == (7, 2)

    # p'' = x. At 2, p = 4/3 + C2 + 2*C1 and p' = 2 + C1.
    identity = (0, 1)
    assert zero_origin_data(identity, 6, (42, 19)) == (0, 1)
    candidates = ((Q(2), Q(0)), (Q(0), Q(1)))
    assert {deferred_at(identity, v, 2) for v in candidates} == {Q(10, 3)}
    assert {deferred_at(identity, v, 0) for v in candidates} == {0, 2}
    assert zero_origin_data(identity, 2, (Q(10, 3), 3)) == (0, 1)
    assert solve_one(2, Q(10, 3) - Q(4, 3)) == 1  # known C2 = 0
    rejects("underdetermined", solve_one, 0, 0)  # p(0)=0 says nothing about C1
    rejects("inconsistent", solve_one, 0, 1)

    # Integrate the same first family twice. Both children inherit its slope.
    first = integrate(identity)
    left, right = integrate(first), integrate(first)
    assert left[0] is not right[0] and left[1] is right[1] is first[0]
    independent = integrate(integrate(identity))
    assert independent[1] is not left[1]
    rejects("wrong number of initial derivatives", select, identity, left[:2],
            2, (Q(49, 3),), {})
    chosen = select(identity, left[:2], 2, (Q(49, 3), 6), {})
    assert chosen == {left[0]: 7, first[0]: 4}
    rejects("inconsistent", select, identity, right[:2], 2, (Q(37, 3), 7), chosen)
    paired = select(identity, right[:2], 2, (Q(31, 3), 6), chosen)
    bindings = select(identity, independent[:2], 2, (Q(37, 3), 7), paired)
    assert right[0] not in chosen and independent[0] not in paired
    assert bindings == {left[0]: 7, right[0]: 1, first[0]: 4,
                        independent[0]: 1, independent[1]: 5}

    def evaluate(family, x):
        return deferred_at(identity, tuple(Q(bindings[key]) for key in family[:2]), x)

    for x in (0, 1, 3):
        assert evaluate(left, x) - evaluate(right, x) == 6
        assert evaluate(left, x) - evaluate(independent, x) == 6-x
    assert evaluate(left, 1) - evaluate(left, 0) == Q(1, 6) + 4
    # Moving a shared family to 2 mixes its old identities in the value slot.
    assert evaluate(left, 2) == Q(4, 3) + 7 + 2*4
    assert evaluate(left, 2) != Q(4, 3) + 7
    assert zero_origin_data(identity, 2, (evaluate(left, 2), 6)) == (7, 4)
    assert zero_origin_data(identity, 2, (evaluate(right, 2), 6)) == (1, 4)
    assert zero_origin_data(identity, 2, (evaluate(independent, 2), 7)) == (1, 5)
    print("anchoring, ambiguity, shared parameters and endpoint checks passed")


def fits(q):
    return MIN_INT <= q.numerator <= MAX_INT and q.denominator <= MAX_INT


def limits():
    rejects("degree or depth outside trial", local_member, (1,), 0, (0,)*4)
    rejects("degree or depth outside trial", local_member, (0,)*32+(1,), 0, (0,))
    rejects("expected exact, complete initial data", local_member, (1,), 0, (None,))
    rejects("expected exact, complete initial data", local_member, (1,), 0.5, (0,))
    rejects("expected Int64 input coefficients", local_member, (MAX_INT+1,), 0, (0,))
    assert fits(Q(MIN_INT)) and not fits(-Q(MIN_INT))
    assert not fits(Q(1, 2**63))

    # A shifted coefficient fails even though the global member fits.
    high = (0,)*31 + (1,)
    assert zero_origin_data(high, 4, (0,)) == (-(2**59),)
    local = local_member(high, 4, (0,))
    assert local[2] == Q(31 * 4**30, 2) and not fits(local[2])
    assert horner(local, 0) == 0
    # Conversely a large anchor can make the global constant unrepresentable.
    a = 2**32
    local = local_member((0, 2), a, (0,))
    constant, = zero_origin_data((0, 2), a, (0,))
    assert constant == -(2**64) and not fits(constant)
    assert all(map(fits, local)) and horner(local, 1) == 2**33 + 1

    # Even representable coefficients and answer do not guarantee safe Horner.
    # The first product is 3*m, the result is 2*m, and the input fits.
    m = MAX_INT // 2
    p = local_member((-2*m, 2*m), 0, (-m,))
    assert all(map(fits, p)) and not fits(3*p[2]) and horner(p, 3) == 2*m
    print("bounds and three signed-64 overflow witnesses passed")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("enable Python assertions")
    sweep()
    choices()
    limits()
