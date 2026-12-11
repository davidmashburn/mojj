"""Finite-depth + wiring, with whole vectors and optional scalar atom projections.

Terminals have depth 0; +(left, right) has depth 1 + max(child depths).
Each lane is an exact nonnegative affine form (input coefficients, then constant).
This is a mathematical-integer quotient, NOT checked-Int/Float64 equivalence:
it forgets grouping, overflow and rounding. The enumerated depths <= 3 are safe
for native Int on atoms in [-7, 7] (at most eight leaves, literals 0 and 1).
sum.mojo checks native shape agreement and discriminates unsafe regrouping.
No fold, variable-index projection, reshape, or other gate is admitted.
"""

from dataclasses import dataclass
from enum import Enum, auto
from itertools import combinations_with_replacement
from math import comb


class Projections(Enum):
    NONE = auto()  # Whole noun argument wiring does not extract atoms.
    ATOMS = auto()  # Extra capability: each fixed index is a scalar terminal.


@dataclass(frozen=True)
class Wire:
    dims: tuple[int, ...]
    lanes: tuple[tuple[int, ...], ...]


def literal(arity, value):
    return Wire((), ((0,) * arity + (value,),))


def atom(arity, index):
    return Wire((), (tuple(int(i == index) for i in range(arity)) + (0,),))


def plus(left, right):
    """Only equal vector shapes and scalar extension occur in this grammar."""
    if left.dims and right.dims and left.dims != right.dims:
        raise ValueError('shape agreement failed')
    dims = left.dims or right.dims
    size = dims[0] if dims else 1
    return Wire(dims, tuple(
        tuple(a + b for a, b in zip(
            left.lanes[i if left.dims else 0],
            right.lanes[i if right.dims else 0],
        ))
        for i in range(size)
    ))


def closure(arity, depth, projections, constants=(0, 1)):
    """Return every denotation reachable at each depth <= depth, not just sums."""
    whole = Wire((arity,), tuple(atom(arity, i).lanes[0] for i in range(arity)))
    reached = {whole, *(literal(arity, c) for c in constants)}
    if projections is Projections.ATOMS:
        reached.update(atom(arity, i) for i in range(arity))
    layers = [reached]
    for _ in range(depth):
        reached = reached | {
            plus(left, right)
            for left, right in combinations_with_replacement(reached, 2)
        }
        layers.append(reached)
    return layers


def total(arity):
    # Independent target: every input atom once, no added constant, scalar shape.
    return Wire((), ((1,) * arity + (0,),))


def balanced_fixed_sum(arity):
    """Construct one fixed-arity binary tree, without enumerating a huge closure.

    This host loop generates a different tree for each arity. It is not a single
    bounded-depth expression handling variable input length, nor a native fold.
    """
    level = [(atom(arity, i), 0) for i in range(arity)]
    while len(level) > 1:
        next_level = []
        for i in range(0, len(level) - 1, 2):
            left, ld = level[i]
            right, rd = level[i + 1]
            next_level.append((plus(left, right), 1 + max(ld, rd)))
        if len(level) % 2:
            next_level.append(level[-1])
        level = next_level
    return level[0]


def main():
    for arity, depth in ((3, 2), (4, 2), (5, 3)):
        projected = closure(arity, depth, Projections.ATOMS)
        unprojected = closure(arity, depth, Projections.NONE)
        for d, (with_atoms, without_atoms) in enumerate(zip(projected, unprojected)):
            # Independent stars-and-bars count: arity variables + constant;
            # nonnegative coefficient sum <= 2**d (zero pads unused leaves).
            scalars = {wire for wire in with_atoms if not wire.dims}
            assert len(scalars) == comb(2**d + arity + 1, arity + 1)
            assert {wire for wire in without_atoms if not wire.dims} == {
                literal(arity, c) for c in range(2**d + 1)
            }
            assert total(arity) not in without_atoms
            assert (total(arity) in with_atoms) == (arity <= 2**d)
            # Even y+y and y+constant retain the vector shape. Nothing here
            # extracts an atom unless that terminal was explicitly supplied.
            assert all(wire.dims in ((), (arity,)) for wire in with_atoms)
            assert all(sum(lane) <= 2**d for wire in with_atoms for lane in wire.lanes)
        first = next(d for d, layer in enumerate(projected) if total(arity) in layer)
        print(f'n={arity}: scalar closures {[sum(not w.dims for w in s) for s in projected]}; '
              f'sum first at depth {first}; no atom projections: constants only')

    # Discriminate coefficient agreement from agreeing on one all-ones input.
    repeated_first = Wire((), ((3, 0, 0, 0),))
    assert repeated_first in closure(3, 2, Projections.ATOMS)[2]
    assert repeated_first != total(3)
    assert sum(a * x for a, x in zip(repeated_first.lanes[0][:-1], (1, 1, 1))) == 3
    assert sum(a * x for a, x in zip(repeated_first.lanes[0][:-1], (3, -1, 4))) == 9
    assert sum(a * x for a, x in zip(total(3).lanes[0][:-1], (3, -1, 4))) == 6

    # Empty-input zero is supplied by a literal, not inferred from binary +.
    assert total(0) in closure(0, 0, Projections.ATOMS)[0]
    assert all(total(0) not in s for s in closure(0, 2, Projections.ATOMS, constants=(1,)))
    assert all(total(0) not in s for s in closure(0, 2, Projections.ATOMS, constants=()))

    tree, depth = balanced_fixed_sum(20)
    assert tree == total(20)
    assert depth == 5  # 20 is not a counterexample to a depth-16 fan-in budget.
    assert 2**16 == 65536  # 65537 independent atoms exceed that fan-in budget.
    print('Empty scalar zero requires the licensed zero literal; fixed n=20 tree has depth 5.')
    print('Binary fan-in bound: at most 2**d independent atoms; arbitrary-length exclusion uses that argument.')


if __name__ == '__main__':
    main()
