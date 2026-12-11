"""J2 fixture: picked levels of integer block halving, using scalar Mojj repeat."""
from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT / "tests/reference"))
import compare


@dataclass(frozen=True)
class Case:
    name: str
    seed: dict
    counts: tuple[int, ...]


def noun(values: list[int], *, scalar: bool = False,
         dtype: compare.DType = compare.DType.INT) -> dict:
    return {"dtype": dtype, "rank": 0 if scalar else 1,
            "shape": [] if scalar else [len(values)], "values": values}


PICKS = (3, 0, 1, 3, 7, 2)
EMPTY_DTYPE_WITNESS = "boolean-empty-stepped"
CASES = (
    Case("scalar-picked", noun([65], scalar=True), PICKS),
    Case("vector-picked", noun([65, 129, 7]), PICKS),
    Case("scalar-zero", noun([65], scalar=True), (0,)),
    Case("vector-zero", noun([65, 129, 7]), (0,)),
    Case("small-blocks", noun([0, 1, 2, 3, 7]), (0, 1, 2, 7)),
    Case("integer-storage", noun([0, 1]), (0, 0)),
    Case("boolean-zero", noun([1], scalar=True, dtype=compare.DType.BOOL), (0, 0)),
    Case("boolean-promoted", noun([1, 0], dtype=compare.DType.BOOL), (0, 1, 3, 1)),
    Case("empty-cell", noun([]), PICKS),
    Case("boolean-empty-zero", noun([], dtype=compare.DType.BOOL), (0,)),
    Case(EMPTY_DTYPE_WITNESS, noun([], dtype=compare.DType.BOOL), (0, 1)),
    Case("count-limit", noun([65], scalar=True), (1024, 0, 1024)),
)

# These are J witnesses outside the fixture's nonempty, fixed-cell contract.
# Error numbers are emitted too: two arbitrary failures must not count as parity.
J_ERRORS = {
    "empty-scalar": "(<.@-:)^:(i.0) 65",
    "empty-vector": "(<.@-:)^:(i.0) 65 129 7",
    "empty-cell-and-request": "(<.@-:)^:(i.0) i.0",
    "empty-float-controls": "(<.@-:)^:(0$0.0) 65 129 7",
    "negative": "(<.@-:)^:(_1) 65",
    "fractional": "(<.@-:)^:(1.5) 65",
}
MOJJ_REJECTIONS = {
    "array-controls": "(floor of halve) repeat 0 1 3",
    "empty-controls": "(floor of halve) repeat (iota 0)",
    "negative": "(floor of halve) repeat _1",
    "fractional": "(floor of halve) repeat 1.5",
    "integral-float": "(floor of halve) repeat 3.0",
    "above-limit": "(floor of halve) repeat 1025",
}


def expected(case: Case) -> dict:
    # Independent, exact integer recurrence; no floating-point division.
    values = []
    for count in case.counts:
        level = list(case.seed["values"])
        for _ in range(count):
            level = [value // 2 for value in level]
        values.extend(level)
    dtype = (compare.DType.INT if any(case.counts) else case.seed["dtype"])
    shape = [len(case.counts)] + case.seed["shape"]
    return {"status": compare.Status.VALUE, "dtype": dtype,
            "rank": len(shape), "shape": shape, "values": values}


def sources() -> tuple[str, str]:
    mojo = [compare.MOJO_HEADER,
            "from mojj.array_modifiers import _assemble",
            "from mojj._syntax import parse",
            "from std.testing import assert_true",
            "\ndef main() raises:"]
    j = [compare.J_HEADER, "shrink=: <.@-:"]
    for index, case in enumerate(CASES):
        # Compile literal scalar powers. This is fixture generation, not an
        # implementation of a runtime power-array modifier or count dispatcher.
        assert case.counts and all(type(n) is int and 0 <= n <= 1024
                                   for n in case.counts)
        seed, cells = f"seed{index}", f"cells{index}"
        mojo += [f"    var {seed} = {compare.mojo_noun(case.seed)}",
                 f"    var {cells} = List[Noun]()"]
        for count in case.counts:
            mojo.append(f'    {cells}.append(Expr["(floor of halve) repeat {count}"].monad({seed}))')
        # Reuse existing cell assembly; its zero-atom dtype limit is checked below.
        mojo.append(f'    emit("{case.name}", _assemble([{len(case.counts)}], {cells}, {seed}))')
        counts = " ".join(map(str, case.counts))
        if len(case.counts) == 1:
            counts = "," + counts  # A length-one array, not a scalar exponent.
        j.append(f"'{case.name}' emit shrink^:({counts}) {compare.j_noun(case.seed)}")

    for name, source in MOJJ_REJECTIONS.items():
        mojo += [f'    assert_true(parse("{source}").error != "")',
                 f'    print("REJECT|{name}")']
    mojo.append('    print("DONE")')
    j += ["probe=: 4 : 0", " try.", '  x emit ". y', " catch.",
          "  code=. 13!:11''", "  output 'ERROR|',x",
          "  (x,'/error-number') emit code", " end.", ")"]
    for name, source in J_ERRORS.items():
        j.append(f"'{name}' probe '{source}'")
    j += ["'shape-change' emit (2&{.)^:(0 1 2) 65 129 7",
          "'integral-float' emit shrink^:(0.0 1.0 3.0) 65",
          "'invertible-negative' emit (-:)^:(_1) 64",
          "output 'DONE'", "2!:55''"]
    return "\n".join(mojo) + "\n", "\n".join(j) + "\n"


def require_equal(label: str, observed: dict, expected_rows: dict) -> None:
    if observed != expected_rows:
        differences = {key: {"observed": observed.get(key), "expected": expected_rows.get(key)}
                       for key in observed.keys() | expected_rows.keys()
                       if observed.get(key) != expected_rows.get(key)}
        raise AssertionError(f"{label}: {differences}")


def main() -> None:
    executable, pin = compare.runtime(False, None)
    mojo, j = sources()
    with TemporaryDirectory(prefix="mojj-power-array-") as directory:
        scratch = Path(directory)
        driver = scratch / "check.mojo"
        driver.write_text(mojo)
        binary = scratch / "check"
        compare.run(["pixi", "run", "mojo", "build", "--fp-mode", "contract=off",
                     "-I", "src", str(driver), "-o", str(binary)])
        actual = compare.run([str(binary)])
        script = scratch / "check.ijs"
        script.write_text(j)
        escaped = str(script).replace("'", "''")
        oracle = compare.run([str(executable), "-jprofile", "/dev/null"],
                             input=f"0!:0 <'{escaped}'\n")
    if ("DONE" not in actual.splitlines() or "DONE" not in oracle.splitlines()
            or "VERSION|" + pin["version"] not in oracle.splitlines()):
        raise AssertionError("Mojj or pinned J did not complete the trial")
    rejected = [line for line in actual.splitlines() if line.startswith("REJECT|")]
    assert rejected == [f"REJECT|{name}" for name in MOJJ_REJECTIONS], rejected
    fixtures = {case.name: expected(case) for case in CASES}
    # _assemble starts with the first cell's dtype and promotes while appending
    # atoms. Here there are no atoms to trigger Bool -> Int promotion. Preserve
    # this observed difference explicitly; it is outside the Int-cell contract.
    mojj_fixtures = fixtures | {
        EMPTY_DTYPE_WITNESS: {**fixtures[EMPTY_DTYPE_WITNESS], "dtype": compare.DType.BOOL},
    }
    require_equal("Mojj / recurrence and dtype witness",
                  compare.parse_results(actual, False), mojj_fixtures)
    witnesses = {}
    for name in J_ERRORS:
        witnesses[name] = {"status": compare.Status.ERROR}
        witnesses[name + "/error-number"] = {
            "status": compare.Status.VALUE, "dtype": compare.DType.INT,
            "rank": 0, "shape": [], "values": [3],
        }
    for name, shape, values in (
        ("shape-change", [3, 3], [65, 129, 7, 65, 129, 0, 65, 129, 0]),
        ("integral-float", [3], [65, 32, 8]),
        ("invertible-negative", [], [128]),
    ):
        witnesses[name] = {"status": compare.Status.VALUE, "dtype": compare.DType.INT,
                           "rank": len(shape), "shape": shape, "values": values}
    require_equal("pinned J / recurrence and witnesses",
                  compare.parse_results(oracle, True), fixtures | witnesses)
    print(f"PASS: {len(CASES) - 1} typed matches with scalar Mojj repeat, "
          "the integer recurrence, and pinned J")
    print("PASS: expected empty Boolean cell dtype difference (Mojj Bool, J Int)")
    print(f"PASS: {len(J_ERRORS)} J domain errors, 3 J boundary witnesses, "
          f"{len(MOJJ_REJECTIONS)} Mojj parser rejections")
    print("J:", pin["version"])


if __name__ == "__main__":
    main()
