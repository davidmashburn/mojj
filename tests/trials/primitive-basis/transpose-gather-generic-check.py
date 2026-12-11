"""Audit sentence parity and counting; never generate a phrase or an index map."""
from itertools import product
from math import factorial, prod
from pathlib import Path
import re


STEM = Path(__file__).with_name("transpose-gather-generic")
LEAVES = {
    "shape": "monad", "behead": "monad", "iota": "monad", "ravel": "monad",
    "times": "dyad", "append": "dyad", "gather": "dyad", "equal": "dyad",
    "residue": "dyad", "plus": "dyad", "minus": "dyad", "reshape": "dyad",
    "insert": "modifier", "suffix": "modifier", "table": "modifier",
    "prefix": "modifier", "rank": "modifier", "0": "Bool literal", "1": "Bool literal",
}


def main() -> None:
    blocks = re.split(r"(?=^source is )", STEM.with_suffix(".mojj").read_text(), flags=re.M)
    blocks = [block for block in blocks if block.strip()]
    bodies = []
    for block in blocks:
        definitions, displays = [], []
        for line in block.splitlines():
            if " is " in line:
                name, sentence = line.split(" is ", 1)
                if name not in {"source", "axes"}:
                    definitions.append((name, sentence))
            elif line.strip():
                displays.append(line.strip())
        assert displays == ["derived", "axes transpose source"]
        bodies.append(definitions)
    assert len(blocks) == 3
    assert all(body == bodies[0] for body in bodies)
    replay = re.findall(r'env.assign\("(\w+)", evaluate\["([^"\n]+)"\]\(env\)\)',
                        STEM.with_suffix(".mojo").read_text())
    assert replay == bodies[0]
    assert len(replay) == 11
    seen, used = {"source", "axes"}, set()
    for name, sentence in replay:
        assert name not in seen
        tokens = set(re.findall(r"[A-Za-z][A-Za-z0-9]*|[0-9]+", sentence))
        assert not tokens - seen - LEAVES.keys(), (name, tokens - seen - LEAVES.keys())
        used |= tokens & LEAVES.keys()
        seen.add(name)
    assert used == LEAVES.keys()
    print("Exact parity: 3 CLI blocks and typed replay share all 11 candidate assignments")
    print("19 billed leaves; 10 intermediate nouns + result; 2 inputs; no forward dependencies")
    print("Leaves:", ", ".join(sorted(used)))

    # Independent fixture bookkeeping. This computes counts, not candidate data.
    shapes = [s for rank in range(5) for s in product(range(4 if rank < 4 else 3), repeat=rank)]
    shapes += [(2, 3, 4, 5), (2, 1, 3, 1, 2), (1,) * 5, (2, 1, 1, 2, 1, 1), (1,) * 6]
    shapes += [tuple(0 if i == empty else 2 for i in range(rank))
               for rank in (5, 6) for empty in range(rank)]
    assert len(shapes) == len(set(shapes)) == 182
    comparisons = empty = negative = atoms = 0
    for shape in shapes:
        rank, size = len(shape), prod(shape)
        signs = 1 if rank == 0 else 2 if rank == 1 else 3
        count = 3 * factorial(rank) * signs
        comparisons += count
        empty += count if size == 0 else 0
        negative += 3 * factorial(rank) * (signs - 1)
        atoms += count * size
    # Rank 16: three dtypes, reverse and negative rotation of 12 atoms,
    # and negative rotation of an empty shape.
    totals = comparisons + 9, empty + 3, negative + 6, atoms + 72
    assert totals == (80892, 60453, 53922, 102279), totals
    print("Fixture census: 546 full-permutation inputs + 6 rank-16 inputs; comparisons/empty/negative/atoms:", totals)


if __name__ == "__main__":
    main()
