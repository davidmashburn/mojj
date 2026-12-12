"""Audit CLI/replay parity and exercise admissions in the actual Mojj CLI.

Run: pixi run python3 tests/trials/primitive-basis/take-along-rows.py --cli-controls
The regular DERIVED_CHECK runner checks the companion's successful fixtures.
"""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from enum import Enum
from pathlib import Path
import re
import subprocess


STEM = Path(__file__).with_suffix("")
ROOT = STEM.parents[3]


class Rejection(Enum):
    FRAME = "rank frame agreement failed"
    GATHER_RANGE = "gather index out of range"
    GATHER_INTEGER = "gather requires an integer within Int64 range"
    NATIVE_RANGE = "numpy_take_along_axis index "
    NATIVE_DTYPE = "numpy kernel requires an Int64 noun"
    NATIVE_ROWS = "numpy_take_along_axis broadcast shape mismatch"
    NATIVE_RANK = "numpy_take_along_axis requires equal input and index ranks"


@dataclass(frozen=True)
class Case:
    label: str
    source: str
    indices: str
    candidate: str | Rejection
    native: str | Rejection


DATA = "2 3 reshape 10 11 12 20 21 22"
CASES = [
    Case("singleton indices", DATA, "1 2 reshape 2 0", Rejection.FRAME,
         "shape [2, 2] [12, 10, 22, 20]"),
    Case("singleton data", "1 3 reshape 10 11 12", "2 2 reshape 2 0 _2 _1",
         Rejection.FRAME, "shape [2, 2] [12, 10, 11, 12]"),
    Case("zero data rows, unused invalid indices", "0 3 reshape 7", "1 2 reshape 99",
         Rejection.FRAME, "shape [0, 2] []"),
    Case("zero index rows", "1 3 reshape 10 11 12", "0 2 reshape iota 0",
         Rejection.FRAME, "shape [0, 2] []"),
    Case("empty prototype", "0 0 reshape 7", "0 2 reshape iota 0",
         Rejection.GATHER_RANGE, "shape [0, 2] []"),
    Case("incompatible rows", DATA, "3 1 reshape 0 1 2", Rejection.FRAME, Rejection.NATIVE_ROWS),
    Case("positive column overflow", DATA, "2 1 reshape 0 3", Rejection.GATHER_RANGE, Rejection.NATIVE_RANGE),
    Case("negative column overflow", DATA, "2 1 reshape 0 _4", Rejection.GATHER_RANGE, Rejection.NATIVE_RANGE),
    Case("Int64 minimum", DATA, "2 1 reshape 0 _9223372036854775808",
         Rejection.GATHER_RANGE, Rejection.NATIVE_RANGE),
    Case("Int64 maximum", DATA, "2 1 reshape 0 9223372036854775807",
         Rejection.GATHER_RANGE, Rejection.NATIVE_RANGE),
    Case("Bool indices", DATA, "2 1 reshape (0 1 equal 1)",
         "shape [2, 1] [10, 21]", Rejection.NATIVE_DTYPE),
    Case("Float64 indices", DATA, "2 1 reshape 0.0 1.0",
         "shape [2, 1] [10, 21]", Rejection.NATIVE_DTYPE),
    Case("near-integer Float64 indices", DATA, "2 1 reshape 0.0 1.000000000000001",
         "shape [2, 1] [10, 21]", Rejection.NATIVE_DTYPE),
    Case("fractional index", DATA, "2 1 reshape 0.0 0.25",
         Rejection.GATHER_INTEGER, Rejection.NATIVE_DTYPE),
    Case("empty Float64 indices", DATA, "2 0 reshape 0.5",
         "shape [2, 0] []", Rejection.NATIVE_DTYPE),
    Case("empty Bool indices", DATA, "2 0 reshape (1 equal 1)",
         "shape [2, 0] []", Rejection.NATIVE_DTYPE),
    Case("vector indices", DATA, "2 0", "shape [2, 2] [12, 10, 22, 20]", Rejection.NATIVE_RANK),
    Case("scalar indices", DATA, "tail iota 2", "[11, 21]", Rejection.NATIVE_RANK),
    Case("zero selected columns", DATA, "2 0 reshape iota 0", "shape [2, 0] []", "shape [2, 0] []"),
    Case("zero-width source and selection", "2 0 reshape 0.5", "2 0 reshape iota 0",
         "shape [2, 0] []", "shape [2, 0] []"),
]


def audit() -> str:
    bindings = re.findall(r"^takeAlongRows is (.+)$", STEM.with_suffix(".mojj").read_text(), re.M)
    replay = re.findall(r'^comptime TAKE_ALONG_ROWS = "([^"]+)"$', STEM.with_suffix(".mojo").read_text(), re.M)
    assert bindings == replay == ["gather rank 1"], (bindings, replay)
    print("CLI/replay parity: gather (dyad), rank (modifier), 1 (Bool literal): 3 leaves")
    return bindings[0]


def _expect(actual: str, expected: str | Rejection, label: str) -> None:
    # Match a known diagnostic, not just any process/compile failure.
    if isinstance(expected, Rejection):
        assert len(actual.splitlines()) == 1 and actual.startswith(expected.value), (label, expected, actual)
    else:
        assert actual == expected, (label, expected, actual)


def _batch(body: str, cases: list[tuple[int, Case]]) -> None:
    program = [f"takeAlongRows is {body}"]
    for index, case in cases:
        program += [f"source is {case.source}", f"indices is {case.indices}",
                    str(10000 + 2 * index), "indices takeAlongRows source",
                    str(10001 + 2 * index), "source numpy.take_along_axis indices"]
    program.append("19999")
    run = subprocess.run(
        [str(ROOT / "bin" / "mojj"), "run", "-"], cwd=ROOT,
        input="\n".join(program) + "\n", text=True,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=600,
    )
    expected_exit = int(any(isinstance(value, Rejection) for _, case in cases
                            for value in (case.candidate, case.native)))
    assert run.returncode == expected_exit, (run.returncode, run.stdout)
    pieces = re.split(r"^(1[0-9]{4})\n", run.stdout, flags=re.M)
    assert pieces[0] == "" and pieces[-2:] == ["19999", ""], run.stdout
    regions = dict(zip(pieces[1::2], (piece.strip() for piece in pieces[2::2])))
    assert len(regions) == 2 * len(cases) + 1, run.stdout
    for index, case in cases:
        _expect(regions[str(10000 + 2 * index)], case.candidate, case.label + " candidate")
        _expect(regions[str(10001 + 2 * index)], case.native, case.label + " native")


def main(cli_controls: bool) -> None:
    body = audit()
    if cli_controls:
        # Bound incremental REPL compilation; no worker agents or persistent
        # generated programs. Only original caller fixtures go to the candidate.
        cases = list(enumerate(CASES))
        batches = [cases[start:start + 5] for start in range(0, len(cases), 5)]
        with ThreadPoolExecutor(max_workers=2) as pool:
            list(pool.map(lambda batch: _batch(body, batch), batches))
        candidate_ok = sum(isinstance(case.candidate, str) for case in CASES)
        native_ok = sum(isinstance(case.native, str) for case in CASES)
        print(f"Actual CLI: {len(CASES)} admission controls / {2 * len(CASES)} calls; "
              f"candidate accepts {candidate_ok}, native accepts {native_ok}; all expected results/diagnostics match")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cli-controls", action="store_true")
    main(parser.parse_args().cli_controls)
