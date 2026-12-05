"""Classify single binary gates by closure on all two-input truth tables."""
from itertools import product


ROWS = tuple(product((False, True), repeat=2))
LEFT = tuple(x for x, _ in ROWS)
RIGHT = tuple(y for _, y in ROWS)
LESS = tuple(x < y for x, y in ROWS)
FALSE = (False,) * 4
TRUE = (True,) * 4


def closure(gate, starting_tables):
    tables = set(starting_tables)
    while True:
        composed = {
            tuple(gate[2 * x + y] for x, y in zip(left, right))
            for left, right in product(tables, repeat=2)
        }
        if composed <= tables:
            return tables
        tables.update(composed)


def universal_gates(starting_tables):
    return {
        ''.join(str(int(value)) for value in gate)
        for gate in product((False, True), repeat=4)
        if len(closure(gate, starting_tables)) == 16
    }


if __name__ == '__main__':
    wired = universal_gates([LEFT, RIGHT])
    with_constants = universal_gates([LEFT, RIGHT, FALSE, TRUE])
    assert wired == {'1000', '1110'}  # NOR, NAND
    assert with_constants == {'0010', '0100', '1000', '1011', '1101', '1110'}
    assert len(closure(LESS, [LEFT, RIGHT, TRUE])) == 16
    assert all(not table[0] for table in closure(LESS, [LEFT, RIGHT]))
    print('projections:', *sorted(wired))
    print('projections and both constants:', *sorted(with_constants))
