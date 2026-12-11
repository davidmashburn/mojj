"""Two-column Int64 row grade versus pinned J and independent tuple ordering."""

import argparse
from dataclasses import dataclass
from enum import StrEnum
from itertools import product
import json
import os
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path[:0] = [str(ROOT / "tests/reference"), str(ROOT / "bin")]
import compare
from mojj_prompt import expand_verbs


class Direction(StrEnum):
    UP = "up"
    DOWN = "down"


class Part(StrEnum):
    ORDER = "order"
    KEYS = "keys"
    IDS = "ids"


@dataclass(frozen=True)
class Case:
    name: str
    rows: list[tuple[int, ...]]
    ids: list[int]
    width: int = 2


def cases():
    billing = Case("billing", [(20, 2), (10, 3), (20, 1), (10, 1), (20, 2),
                               (10, 3), (10, 2), (20, 1), (10, 1), (20, 3)],
                   list(range(501, 511)))
    yield billing
    shuffled = [5, 4, 1, 8, 9, 3, 0, 7, 6, 2]
    yield Case("reordered-ties", [billing.rows[i] for i in shuffled],
               [billing.ids[i] for i in shuffled])
    yield Case("empty", [], [])
    yield Case("singleton", [(7, -9)], [77])
    yield Case("all-equal", [(4, -2)] * 4, [80, 20, 90, 10])
    lo, hi = compare.INT64_MIN, compare.INT64_MAX
    yield Case("int64-limits", [(lo, hi), (hi, lo), (lo, lo), (hi, hi),
                                (lo, hi), (hi, lo), (0, hi), (0, lo)],
               list(range(101, 109)))
    big = 2**53
    yield Case("above-2^53", [(big + 1, big), (big, big + 1), (big, big),
                             (big + 1, big + 1), (big, big), (-big - 1, -big)],
               list(range(201, 207)))
    yield Case("merge-ties", [(i * 7 % 5 - 2, (i * 3 + i // 5) % 7 - 3)
                             for i in range(41)], list(range(941, 900, -1)))
    alphabet = [(-1, -1), (-1, 1), (1, -1), (1, 1)]
    for size in range(4):
        for i, rows in enumerate(product(alphabet, repeat=size)):
            yield Case(f"exhaustive-{size}-{i}", list(rows), list(range(size)))


def noun(shape, values):
    return {"dtype": compare.DType.INT, "rank": len(shape),
            "shape": shape, "values": values}


def inputs(case):
    return (noun([len(case.rows), case.width], [v for row in case.rows for v in row]),
            noun([len(case.ids)], case.ids))


def expected(case, direction, *, width=None):
    order = sorted(range(len(case.rows)), key=lambda i: case.rows[i][:width],
                   reverse=direction == Direction.DOWN)
    return {
        Part.ORDER: noun([len(order)], order),
        Part.KEYS: noun([len(order), case.width],
                        [v for i in order for v in case.rows[i]]),
        Part.IDS: noun([len(order)], [case.ids[i] for i in order]),
    }


def phrases():
    # Reuse the CLI's verb expansion; the trial contains only verb definitions.
    verbs = {}
    for line in (HERE / "rowgrade.mojj").read_text().splitlines():
        name, body = line.split(" is ", 1)
        verbs[name] = expand_verbs(body, verbs)
    return verbs


def sources(core, wide):
    verbs = phrases()
    mojo = [compare.MOJO_HEADER,
            "from mojj._session import Session, assign_phrase, evaluate",
            "\ndef emit_case(id: String, k: Noun, ids: Noun) raises:"]
    j = [compare.J_HEADER]
    for direction in Direction:
        mojo.extend([
            f'    var {direction} = Expr[{json.dumps(verbs[direction])}].monad(k)',
            f'    emit(id + "/{direction}/{Part.ORDER}", {direction})',
            f'    emit(id + "/{direction}/{Part.KEYS}", Expr["gather"].dyad({direction}, k))',
            f'    emit(id + "/{direction}/{Part.IDS}", Expr["gather"].dyad({direction}, ids))',
        ])
    mojo.extend(["\ndef main() raises:"])
    for case in [*core, wide]:
        k, ids = inputs(case)
        mojo.append(f'    emit_case("{case.name}", {compare.mojo_noun(k)}, {compare.mojo_noun(ids)})')
        j.extend([f"k =: {compare.j_noun(k)}", f"ids =: {compare.j_noun(ids)}"])
        for direction in Direction:
            grade = "/:" if direction == Direction.UP else "\\:"
            j.extend([f"p =: {grade} k", f"'{case.name}/{direction}/{Part.ORDER}' emit p",
                      f"'{case.name}/{direction}/{Part.KEYS}' emit p {{ k",
                      f"'{case.name}/{direction}/{Part.IDS}' emit p {{ ids"])

    # Execute every display line of the actual billing fixture through Session.
    qualified = {f"rowgrade.{name}": body for name, body in verbs.items()}
    mojo.append("    var env = Session()")
    displays = 0
    lines = (HERE / "billing.mojj").read_text().splitlines()
    require(lines[0] == "import rowgrade", "Billing fixture import changed")
    for line in lines[1:]:
        if not line.strip():
            continue
        if " is " in line:
            name, body = line.split(" is ", 1)
            mojo.append(f'    _ = assign_phrase[{json.dumps(body)}](env, {json.dumps(name)})')
        else:
            phrase = json.dumps(expand_verbs(line, qualified))
            mojo.append(f'    emit("fixture/{displays}", evaluate[{phrase}](env))')
            displays += 1
    require(displays == len(Direction) * len(Part), "Missing/extra billing displays")

    # A zero-column table has no column to gather. Probe J independently and
    # require the phrase's explicit gather failure rather than treating it as grade.
    for count in (0, 3):
        empty_rows = noun([count, 0], [])
        j.append(f"k =: {compare.j_noun(empty_rows)}")
        for direction in Direction:
            name = f"zero-columns-{count}/{direction}"
            grade = "/:" if direction == Direction.UP else "\\:"
            j.append(f"'{name}' emit {grade} k")
            mojo.extend([
                "    try:",
                f'        emit("{name}", Expr[{json.dumps(verbs[direction])}].monad({compare.mojo_noun(empty_rows)}))',
                "    except e:", f'        print("ERROR|{name}")',
                '        print("DETAIL|", e, sep="")',
            ])
    return "\n".join(mojo), "\n".join(j)


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def parsed(output, is_j):
    ids = [line.split("|")[1] for line in output.splitlines()
           if line.startswith(("RESULT|", "ERROR|"))]
    require(len(ids) == len(set(ids)), "Duplicate result IDs")
    return compare.parse_results(output, is_j)


def check_value(results, name, value):
    require(results[name] == {"status": compare.Status.VALUE, **value},
            f"{name}: expected {value}, observed {results[name]}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--jconsole", type=Path, help="Existing checksum-pinned J runtime")
    parser.add_argument("--mojo", default="mojo", help="Mojo compiler; defaults to Pixi's PATH")
    parser.add_argument("--compile-timeout-seconds", type=int, default=600)
    args = parser.parse_args()
    jconsole, pin = compare.runtime(False, args.jconsole)
    core = list(cases())
    wide = Case("unsupported-width-3", [(4, 2, 9), (4, 2, -9)], [61, 62], width=3)
    mojo, j = sources(core, wide)
    with TemporaryDirectory(prefix=".check-", dir=HERE) as directory:
        scratch = Path(directory)
        compare.BUILD = scratch
        os.environ["TMPDIR"] = str(scratch)
        j_output = compare.j_run(jconsole, j, "row-grade")
        require("VERSION|" + pin["version"] in j_output.splitlines(), "Unexpected J version")
        source, binary = scratch / "check.mojo", scratch / "check"
        source.write_text(mojo)
        compare.run([args.mojo, "build", "--fp-mode", "contract=off", "-I",
                     str(ROOT / "src"), str(source), "-o", str(binary)],
                    timeout=args.compile_timeout_seconds)
        mojj_output = compare.run([str(binary)])
    jr, mr = parsed(j_output, True), parsed(mojj_output, False)
    common = {f"{case.name}/{direction}/{part}"
              for case in [*core, wide] for direction in Direction for part in Part}
    zero = {f"zero-columns-{n}/{direction}" for n in (0, 3) for direction in Direction}
    fixture = {f"fixture/{i}" for i in range(6)}
    require(set(jr) == common | zero, "Missing/extra J results")
    require(set(mr) == common | zero | fixture, "Missing/extra Mojj results")
    for case in core:
        require(len(case.ids) == len(set(case.ids)) == len(case.rows), case.name)
        for direction in Direction:
            for part, value in expected(case, direction).items():
                name = f"{case.name}/{direction}/{part}"
                check_value(jr, name, value)
                check_value(mr, name, value)
    for i, (direction, part) in enumerate(product(Direction, Part)):
        check_value(mr, f"fixture/{i}", expected(core[0], direction)[part])
    for count in (0, 3):
        for direction in Direction:
            name = f"zero-columns-{count}/{direction}"
            check_value(jr, name, noun([count], list(range(count))))
            require(mr[name] == {"status": compare.Status.ERROR}, f"Expected rejection: {name}")
    require(mojj_output.splitlines().count("DETAIL|gather index out of range") == 4,
            "Unexpected zero-column error")
    for direction in Direction:
        for part in Part:
            name = f"{wide.name}/{direction}/{part}"
            check_value(jr, name, expected(wide, direction)[part])
            check_value(mr, name, expected(wide, direction, width=2)[part])
    require(mr[f"{wide.name}/{Direction.UP}/{Part.ORDER}"] !=
            jr[f"{wide.name}/{Direction.UP}/{Part.ORDER}"], "Width-3 witness disappeared")
    print(f"{len(core)} two-column cases / {len(core) * 6} exact results agree with J and tuples")
    print("6 billing fixture displays reconciled; 4 zero-column probes and width-3 exclusion verified")
    print(f"J: {pin['version']}")


if __name__ == "__main__":
    main()
