"""Audit parity/counting; optionally exercise the validation prefix in the CLI."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from enum import Enum
from itertools import product
from math import factorial, prod
from pathlib import Path
import re
import subprocess


STEM = Path(__file__).with_name("transpose-gather-generic")
LEAVES = {
    "shape": "monad", "behead": "monad", "iota": "monad", "ravel": "monad",
    "times": "dyad", "append": "dyad", "gather": "dyad", "equal": "dyad",
    "residue": "dyad", "plus": "dyad", "minus": "dyad", "reshape": "dyad",
    "insert": "modifier", "suffix": "modifier", "table": "modifier",
    "prefix": "modifier", "rank": "modifier", "0": "Bool literal", "1": "Bool literal",
}


class Gate(Enum):
    RANGE = "normalAxes"
    PERMUTATION = "checkedUnit"


# Fixtures only. Candidate sentences always come from the audited CLI body.
CLI_CONTROLS = [
    ("2 3 reshape iota 6", "1 _2", Gate.PERMUTATION, True),
    ("2 3 reshape iota 6", "0", Gate.PERMUTATION, False),
    ("2 3 reshape iota 6", "iota 0", Gate.PERMUTATION, False),
    ("2 3 reshape iota 6", "0 1 1", Gate.PERMUTATION, False),
    ("2 3 reshape iota 6", "0 0", Gate.PERMUTATION, False),
    ("2 3 reshape iota 6", "1 1", Gate.PERMUTATION, False),
    ("2 3 reshape iota 6", "1 _1", Gate.PERMUTATION, False),
    ("2 3 reshape iota 6", "_2 0", Gate.PERMUTATION, False),
    ("2 3 reshape iota 6", "0 2", Gate.RANGE, False),
    ("2 3 reshape iota 6", "_3 1", Gate.RANGE, False),
    ("7", "iota 0", Gate.PERMUTATION, True),
    ("7", "0", Gate.RANGE, False),
    ("7", "_1", Gate.RANGE, False),
    ("2 0 3 reshape iota 0", "_1 0 1", Gate.PERMUTATION, True),
    ("2 0 3 reshape iota 0", "iota 0", Gate.PERMUTATION, False),
    ("2 0 3 reshape iota 0", "0 1", Gate.PERMUTATION, False),
    ("2 0 3 reshape iota 0", "0 1 2 2", Gate.PERMUTATION, False),
    ("2 0 3 reshape iota 0", "1 _2 0", Gate.PERMUTATION, False),
    ("2 0 3 reshape iota 0", "0 1 3", Gate.RANGE, False),
    ("2 0 3 reshape iota 0", "_4 1 2", Gate.RANGE, False),
]


def check_cli_batch(body: list[tuple[str, str]], cases: list) -> None:
    program = []
    for index, (source, axes, gate, _) in cases:
        program += [str(1000 + index), f"source is {source}",
                    f"axes is 0 plus ravel ({axes})"]
        for name, sentence in body:
            if name == gate.value:
                # Display the first rejecting sentence instead of binding it.
                # The CLI continues after errors: do not evaluate later stages
                # against stale bindings from a preceding case.
                program.append(sentence)
                break
            program.append(f"{name} is {sentence}")
        else:
            raise AssertionError(gate)
    result = subprocess.run(
        [str(STEM.parents[3] / "bin" / "mojj"), "run", "-"],
        input="\n".join(program) + "\n", text=True,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=900,
    )
    assert result.returncode == 1, (result.returncode, result.stdout)
    regions = re.split(r"^10[0-9]{2}\n", result.stdout, flags=re.M)
    assert regions[0] == "" and len(regions) == len(cases) + 1, result.stdout
    for (_, case), region in zip(cases, regions[1:]):
        assert region.strip() == ("True" if case[3] else "gather index out of range"), (case, result.stdout)


def check_cli_controls(body: list[tuple[str, str]]) -> None:
    cases = list(enumerate(CLI_CONTROLS))
    # Keep incremental REPL compilation bounded, without changing any sentence.
    batches = [cases[start:start + 5] for start in range(0, len(cases), 5)]
    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(lambda batch: check_cli_batch(body, batch), batches))
    accepted = sum(case[3] for case in CLI_CONTROLS)
    print(f"Actual CLI validation: {len(CLI_CONTROLS)} controls; {accepted} accept; "
          f"{len(CLI_CONTROLS) - accepted} reject at the intended gate")


def main(cli_controls: bool = False) -> None:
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
    documented = re.search(r"```text\n(sourceShape is .*?)\n```",
                           STEM.with_suffix(".md").read_text(), flags=re.S)
    assert documented is not None
    assert [tuple(line.split(" is ", 1)) for line in documented[1].splitlines()] == replay
    assert len(replay) == 15
    seen, used = {"source", "axes"}, set()
    for name, sentence in replay:
        assert name not in seen
        tokens = set(re.findall(r"[A-Za-z][A-Za-z0-9]*|[0-9]+", sentence))
        assert not tokens - seen - LEAVES.keys(), (name, tokens - seen - LEAVES.keys())
        used |= tokens & LEAVES.keys()
        seen.add(name)
    assert used == LEAVES.keys()
    print("Exact parity: 3 CLI blocks, documentation, and typed replay share all 15 candidate assignments")
    print("19 billed leaves (+0 for validation); 14 intermediate nouns + result; 2 inputs; no forward dependencies")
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
    controls = accepted = 0
    for rank in range(4):
        fixtures = 3 * (1 if rank == 0 else 2)
        controls += fixtures * sum((2 * rank + 2) ** length for length in range(rank + 2))
        accepted += fixtures * factorial(rank) * 2 ** rank
    assert (controls, accepted, controls - accepted) == (29775, 351, 29424)
    assert len(CLI_CONTROLS) == len(set(CLI_CONTROLS)) == 20
    print("Control census: 21 typed inputs; total/accept/reject:", (controls, accepted, controls - accepted))
    if cli_controls:
        check_cli_controls(bodies[0])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cli-controls", action="store_true", help="also run invalid/valid controls through bin/mojj")
    main(parser.parse_args().cli_controls)
