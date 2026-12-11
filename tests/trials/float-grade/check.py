"""Bounded, exact-bit Float64 vector grade differential; no downloads or core edits."""

import argparse
from collections import Counter
from dataclasses import dataclass
from datetime import datetime, timezone
from enum import StrEnum
from itertools import product
import json
import math
import os
from pathlib import Path
import platform
import random
import struct
import sys
from tempfile import TemporaryDirectory

sys.dont_write_bytecode = True
CHECKER = Path(__file__).resolve()
HERE = CHECKER.parent
ROOT = HERE.parents[2]
sys.path[:0] = [str(ROOT / "tests/reference"), str(ROOT / "bin")]
import compare
from mojj_prompt import expand_verbs


class Direction(StrEnum):
    UP = "up"
    DOWN = "down"


class Part(StrEnum):
    ORDER = "order"
    IDS = "ids"
    BITS = "bits"


SIGN = 1 << 63
MASK = (1 << 64) - 1
FRACTION_MASK = (1 << 52) - 1
PZERO, NZERO = 0, SIGN
ONE = 0x3FF0000000000000
PINF, NINF = 0x7FF0000000000000, 0xFFF0000000000000
QNAN, NQNAN = 0x7FF8000000000000, 0xFFF8000000000000
SNAN, NSNAN = 0x7FF0000000000001, 0xFFF0000000000001
NUMERIC = [PZERO, NZERO, 1, SIGN | 1, 0x000FFFFFFFFFFFFF,
           0x800FFFFFFFFFFFFF, 0x0010000000000000, 0x8010000000000000,
           0x0010000000000001, 0x8010000000000001, ONE - 1, ONE, ONE + 1,
           SIGN | (ONE - 1), SIGN | ONE, SIGN | (ONE + 1),
           0x4340000000000000, 0x4340000000000001, 0x4340000000000002,
           0xC340000000000000, 0xC340000000000001, 0xC340000000000002,
           PINF - 1, PINF - 2, NINF - 1, NINF - 2, PINF, NINF]
POSITIVE_NANS = [QNAN, QNAN + 1, QNAN + 2, QNAN + 0x1234,
                 0x7FFFFFFFFFFFFFFF, SNAN, SNAN + 1, QNAN - 1]
ALL_NANS = POSITIVE_NANS + [b | SIGN for b in POSITIVE_NANS]
LENGTHS = [15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129,
           255, 256, 257, 1023, 1024, 1025, 4095, 4096, 4097, 16384]


@dataclass(frozen=True)
class Case:
    name: str
    family: str
    bits: list[int]
    ids: list[int]


def case(name, family, bits, ids=None):
    bits = list(bits)
    if ids is None:
        ids = list(range(1001, 1001 + len(bits)))
        random.Random(name).shuffle(ids)
    return Case(name, family, bits, ids)


def cases():
    yield case("aligned", "numeric", [0x4000000000000000, NZERO, PINF,
               0x4000000000000000, PZERO, NINF, ONE + 1, ONE],
               [108, 102, 107, 101, 106, 103, 105, 104])
    yield case("quiet-positive", "single-positive-nan",
               [QNAN, ONE, QNAN, NZERO, NINF, PINF, PZERO])
    yield case("negative-nan", "negative-nan", [ONE, NQNAN, PZERO, NQNAN],
               [40, 10, 30, 20])
    yield case("positive-payloads", "nan-payloads", [QNAN + 1, QNAN, QNAN + 1, ONE],
               [40, 10, 30, 20])
    yield case("positive-payloads-up-match", "nan-payloads", [QNAN, QNAN + 1, ONE])
    yield case("signaling", "signaling-nan", [SNAN, NSNAN, QNAN, NQNAN, ONE, SNAN])
    yield case("zeros", "numeric", [NZERO, PZERO, NZERO, PZERO], [90, 10, 80, 20])
    yield case("adjacent", "numeric", [ONE + 1, ONE, ONE - 1, ONE, SIGN | ONE,
               SIGN | (ONE + 1), 1, SIGN | 1, PINF - 1, NINF - 1])
    yield case("duplicate-ids", "numeric", [ONE, NZERO, ONE, PZERO, ONE], [9, 3, 9, 3, 9])
    yield case("negative-control", "numeric", [ONE] * 17, list(range(117, 100, -1)))
    # All pairs over the full special-value alphabet; no random coverage claim.
    alphabet = NUMERIC + ALL_NANS
    for i, pair in enumerate(product(alphabet, repeat=2)):
        yield case(f"pair-{i}", "all-pairs", pair)
    # Includes empty/singleton, repeated zeros, repeated NaNs and mixed signs.
    for n in range(4):
        for i, values in enumerate(product([NINF, NZERO, PZERO, ONE, PINF, QNAN, NQNAN], repeat=n)):
            yield case(f"short-{n}-{i}", "short-exhaustive", values)
    rng = random.Random(0xF10A7)
    for n in LENGTHS:
        for family, pool in [("numeric", NUMERIC), ("single-positive-nan", NUMERIC + [QNAN] * 5),
                             ("all-nans", ALL_NANS), ("mixed", NUMERIC + ALL_NANS)]:
            yield case(f"{family}-{n}", family, [rng.choice(pool) for _ in range(n)])
        # Unrestricted raw words supplement, rather than replace, targeted cases.
        raw = [rng.getrandbits(64) for _ in range(n)]
        raw[:min(n, len(ALL_NANS))] = ALL_NANS[:n]
        yield case(f"raw-{n}", "raw-bits", raw)
    for n in [17, 33, 257, 4097]:
        yield case(f"zeros-{n}", "numeric", [NZERO, PZERO] * (n // 2) + [NZERO])
        yield case(f"negative-only-{n}", "single-negative-nan", [NQNAN] * n)


def signed(word):
    return word if word < SIGN else word - (1 << 64)


def noun(values):
    return {"dtype": compare.DType.INT, "rank": 1, "shape": [len(values)], "values": values}


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def numeric_order(c, direction):
    # Independent Python stable sort: numeric order, zeros equal, all NaNs tied last.
    def key(i):
        value = struct.unpack(">d", c.bits[i].to_bytes(8, "big"))[0]
        return (1, 0.0) if math.isnan(value) else (0, value)
    return sorted(range(len(c.bits)), key=key, reverse=direction == Direction.DOWN)


def representation_order(c, direction):
    # Separate bit-only hypothesis for pinned J, NOT a Mojj/NumPy NaN contract.
    # Normalize both zeros; flip positive sign bits and complement negative words.
    def key(i):
        bits = c.bits[i]
        if bits & ~SIGN == 0:
            return SIGN
        return MASK ^ bits if bits & SIGN else bits | SIGN
    return sorted(range(len(c.bits)), key=key, reverse=direction == Direction.DOWN)


def shared_domain(c):
    """Two-direction agreement criterion under the two observed order models."""
    nans = [b for b in c.bits if (b & PINF) == PINF and (b & FRACTION_MASK) != 0]
    return (len(set(nans)) <= 1 and
            (not nans or not nans[0] & SIGN or len(nans) == len(c.bits)))


def expected(c, order):
    return {Part.ORDER: noun(order), Part.IDS: noun([c.ids[i] for i in order]),
            Part.BITS: noun([signed(c.bits[i]) for i in order])}


def check_value(results, name, value):
    actual = results[name]
    require(actual == {"status": compare.Status.VALUE, **value},
            f"{name}: expected {str(value)[:500]}, observed {str(actual)[:500]}")


def parsed(output, is_j):
    names = [line.split("|")[1] for line in output.splitlines()
             if line.startswith(("RESULT|", "ERROR|"))]
    require(len(names) == len(set(names)), "Duplicate result IDs")
    result = compare.parse_results(output, is_j)
    require(set(result) == set(names), "Unparsed results")
    return result


def phrases():
    verbs = {}
    for line in (HERE / "grade.mojj").read_text().splitlines():
        name, body = line.split(" is ", 1)
        verbs[name] = expand_verbs(body, verbs)
    require(set(verbs) == set(Direction), "Expected exactly two grade verbs")
    return verbs


def sources(core):
    verbs = phrases()
    mojo = [compare.MOJO_HEADER, "from std.memory import bitcast",
            "from mojj._session import Session, assign_phrase, evaluate", '''
def words(value: Noun) raises -> Noun:
    if not value.is_float64() or value.rank != 1:
        raise Error("expected a Float64 vector")
    var bits = List[Int]()
    for v in value.float_values:
        bits.append(Int(bitcast[DType.int64](v)))
    return Noun(bits^)

def main() raises:
    var input: String
    with open("/dev/stdin", "r") as stream:
        input = stream.read()
    for row in input.splitlines():
        var fields = row.split("|")
        var name = String(fields[0])
        var values = List[Float64]()
        var labels = List[Int]()
        for word in fields[1].split():
            values.append(bitcast[DType.float64](Int64(Int(word))))
        for label in fields[2].split():
            labels.append(Int(label))
        var k = Noun(values^)
        var ids = Noun(labels^)
        emit(name + "/before", words(k))
''']
    for direction in Direction:
        mojo += [f'        var {direction} = Expr[{json.dumps(verbs[direction])}].monad(k)']
        for part, expression in [(Part.ORDER, str(direction)),
                                 (Part.IDS, f'Expr["gather"].dyad({direction}, ids)'),
                                 (Part.BITS, f'words(Expr["gather"].dyad({direction}, k))')]:
            mojo.append(f'        emit(name + "/{direction}/{part}", {expression})')
    mojo += ['        emit(name + "/after", words(k))',
             '        if name == "negative-control":',
             '            var bad = Expr["reverse of numpy.argsort"].monad(k)',
             '            emit("control/order", bad)',
             '            emit("control/ids", Expr["gather"].dyad(bad, ids))',
             '            emit("control/bits", words(Expr["gather"].dyad(bad, k)))',
             "    var env = Session()"]
    qualified = {f"grade.{name}": body for name, body in verbs.items()}
    lines = (HERE / "aligned.mojj").read_text().splitlines()
    require(lines[0] == "import grade", "Fixture module changed")
    displays = 0
    for line in lines[1:]:
        if not line.strip():
            continue
        if " is " in line:
            name, body = line.split(" is ", 1)
            mojo.append(f'    _ = assign_phrase[{json.dumps(body)}](env, {json.dumps(name)})')
        else:
            source = json.dumps(expand_verbs(line, qualified))
            mojo.append(f'    emit("fixture/{displays}", evaluate[{source}](env))')
            displays += 1
    require(displays == 4, "Missing/extra aligned displays")

    j = [compare.J_HEADER, "words=: 3 : '_3 (3!:4) 2 (3!:5) y'"]
    for c in core:
        j += [f"k=: _2 (3!:5) 3 (3!:4) {compare.j_noun(noun([signed(b) for b in c.bits]))}",
              f"ids=: {compare.j_noun(noun(c.ids))}",
              f"'{c.name}/type' emit 3!:0 k", f"'{c.name}/before' emit words k"]
        for direction in Direction:
            grade = "/:" if direction == Direction.UP else "\\:"
            j += [f"p=: {grade} k", f"'{c.name}/{direction}/{Part.ORDER}' emit p",
                  f"'{c.name}/{direction}/{Part.IDS}' emit p {{ ids",
                  f"'{c.name}/{direction}/{Part.BITS}' emit words p {{ k"]
        j.append(f"'{c.name}/after' emit words k")
    return "\n".join(mojo), "\n".join(j)


def reconcile(core, jr, mr):
    common = {f"{c.name}/{d}/{p}" for c in core for d in Direction for p in Part}
    common |= {f"{c.name}/{when}" for c in core for when in ("before", "after")}
    require(set(jr) == common | {f"{c.name}/type" for c in core}, "Missing/extra J results")
    require(set(mr) == common | {f"control/{p}" for p in Part} |
            {f"fixture/{i}" for i in range(4)}, "Missing/extra Mojj results")
    stats, divergences, witnesses = Counter(), [], []
    shared_cases = 0
    for c in core:
        require(len(c.ids) == len(c.bits), c.name)
        require(all(0 <= b <= MASK for b in c.bits), c.name)
        check_value(jr, f"{c.name}/type", {"dtype": compare.DType.INT, "rank": 0,
                                            "shape": [], "values": [8]})
        for when in ("before", "after"):
            for results in (jr, mr):
                check_value(results, f"{c.name}/{when}", noun([signed(b) for b in c.bits]))
        witness = {"case": c.name, "bits_hex": [f"{b:016x}" for b in c.bits], "ids": c.ids}
        both_match = True
        for direction in Direction:
            mo = numeric_order(c, direction)
            jo = representation_order(c, direction)
            for results, order in ((mr, mo), (jr, jo)):
                for part, value in expected(c, order).items():
                    check_value(results, f"{c.name}/{direction}/{part}", value)
            # Full differential, including permutations when IDs/values repeat.
            matches = all(mr[f"{c.name}/{direction}/{p}"] == jr[f"{c.name}/{direction}/{p}"]
                          for p in Part)
            require(matches == (mo == jo), f"Differential inconsistency: {c.name}")
            both_match &= matches
            stats[(c.family, direction, matches)] += 1
            if not matches:
                first = next(i for i, (a, b) in enumerate(zip(mo, jo)) if a != b)
                divergences.append({"case": c.name, "direction": direction, "length": len(mo),
                                    "first_position": first, "mojj_index": mo[first], "j_index": jo[first]})
            if c.name in ("quiet-positive", "negative-nan", "positive-payloads",
                          "positive-payloads-up-match", "signaling", "zeros", "adjacent"):
                witness[direction] = {"match": matches, "mojj_order": mo, "j_order": jo,
                                      "mojj_ids": [c.ids[i] for i in mo], "j_ids": [c.ids[i] for i in jo]}
        require(both_match == shared_domain(c), f"Shared-domain criterion failed: {c.name}")
        shared_cases += both_match
        if Direction.UP in witness:
            witnesses.append(witness)
    example = core[0]
    for direction, part in product(Direction, [Part.ORDER, Part.IDS]):
        # aligned.mojj displays both permutations, then both ID vectors.
        display = (0 if part == Part.ORDER else 2) + list(Direction).index(direction)
        check_value(mr, f"fixture/{display}", expected(example, numeric_order(example, direction))[part])
    control = next(c for c in core if c.name == "negative-control")
    correct = expected(control, numeric_order(control, Direction.DOWN))
    broken = expected(control, list(reversed(range(len(control.bits)))))
    for part in Part:
        check_value(mr, f"control/{part}", broken[part])
    check_value(mr, "control/bits", correct[Part.BITS])  # Sorted keys alone miss the bug.
    rejected = []
    for part in (Part.ORDER, Part.IDS):
        try:
            check_value(mr, f"control/{part}", correct[part])
        except AssertionError:
            rejected.append(part)
    require(rejected == [Part.ORDER, Part.IDS], "Negative control did not detect reversed ties")
    require(len(witnesses) == 7 and divergences, "Missing evidence witnesses")
    return {"shared_domain_cases": shared_cases,
            "by_family": [{"family": f, "direction": d, "matches": m, "count": n}
                          for (f, d, m), n in sorted(stats.items())],
            "divergences": divergences, "witnesses": witnesses,
            "negative_control": {"rejected": rejected, "sorted_key_bits_still_match": True,
                                 "correct_order": correct[Part.ORDER]["values"],
                                 "broken_order": broken[Part.ORDER]["values"],
                                 "correct_ids": correct[Part.IDS]["values"],
                                 "broken_ids": broken[Part.IDS]["values"]}}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--jconsole", type=Path, help="Existing checksum-pinned J installation")
    parser.add_argument("--mojo", default="mojo", help="Compiler in an activated Pixi environment")
    parser.add_argument("--compile-timeout-seconds", type=int, default=600)
    parser.add_argument("--evidence", type=Path, help="Write bounded JSON evidence after all checks pass")
    args = parser.parse_args()
    jconsole, pin = compare.runtime(False, args.jconsole)
    core = list(cases())
    require(len({c.name for c in core}) == len(core), "Duplicate case names")
    mojo, j = sources(core)
    payload = "\n".join(f"{c.name}|{' '.join(str(signed(b)) for b in c.bits)}|"
                        + " ".join(map(str, c.ids)) for c in core) + "\n"
    old_tmpdir = os.environ.get("TMPDIR")
    try:
        with TemporaryDirectory(prefix=".check-", dir=HERE) as directory:
            scratch = Path(directory)
            compare.BUILD = scratch
            os.environ["TMPDIR"] = str(scratch)
            j_output = compare.j_run(jconsole, j, "float-grade")
            require("VERSION|" + pin["version"] in j_output.splitlines(), "Unexpected J version")
            source, binary = scratch / "check.mojo", scratch / "check"
            source.write_text(mojo)
            compare.run([args.mojo, "build", "--fp-mode", "contract=off", "-I",
                         str(ROOT / "src"), str(source), "-o", str(binary)],
                        timeout=args.compile_timeout_seconds)
            mojj_output = compare.run([str(binary)], input=payload)
    finally:
        if old_tmpdir is None:
            os.environ.pop("TMPDIR", None)
        else:
            os.environ["TMPDIR"] = old_tmpdir
    jr, mr = parsed(j_output, True), parsed(mojj_output, False)
    evidence = reconcile(core, jr, mr)
    evidence.update({"captured_utc": datetime.now(timezone.utc).isoformat(),
                     "revision": compare.run(["git", "rev-parse", "HEAD"]).strip(),
                     "platform": platform.platform(), "python": platform.python_version(),
                     "mojo": compare.run([args.mojo, "--version"]).strip(),
                     "j": pin, "cases": len(core), "atoms": sum(len(c.bits) for c in core),
                     "lengths": sorted({len(c.bits) for c in core}),
                     "j_records": len(jr), "mojj_records": len(mr),
                     "matched_directions": len(core) * 2 - len(evidence["divergences"]),
                     "divergent_directions": len(evidence["divergences"]),
                     "input_payload_sha256": compare.sha(payload.encode()),
                     "result_sha256": {"j": compare.sha(j_output.encode()),
                                       "mojj": compare.sha(mojj_output.encode())},
                     "source_sha256": {str(p.relative_to(ROOT)): compare.sha(p.read_bytes()) for p in
                                       [HERE / "grade.mojj", HERE / "aligned.mojj", CHECKER,
                                        ROOT / "src/mojj/numpy_sort.mojo", ROOT / "src/mojj/numpy_searchsorted.mojo"]}})
    if args.evidence:
        args.evidence.write_text(json.dumps(evidence, indent=2) + "\n")
    print(f"{len(core)} cases / {evidence['atoms']} input atoms; all Mojj results match the numeric stable oracle")
    print("All J results match the independent signed-representation oracle (zeros normalized)")
    print(f"Mojj/J: {evidence['matched_directions']} matching, {evidence['divergent_directions']} divergent directions")
    print(f"Two-direction shared-domain criterion verified on all cases ({evidence['shared_domain_cases']} inside)")
    print(f"{len(jr)} J and {len(mr)} Mojj records reconciled; exact bits before/after and gathered")
    print("4 aligned displays checked; broken descending tie order rejected for both indices and IDs")
    print(f"J: {pin['version']}")


if __name__ == "__main__":
    main()
