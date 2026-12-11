"""Check the decrement/comparison reader fixtures against current, unmodified Mojj.

Run from the repository root: python3 tests/trials/valence-readers/check.py
This checks current execution, not an implementation of card B.
"""

from __future__ import annotations

import hashlib
import json
import platform
import re
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from datetime import datetime, timezone
from enum import StrEnum
from pathlib import Path


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
ALIASES = ("less_equal", "decrement", "le", "<:")


class ScalarKind(StrEnum):
    INT = "INT"
    BOOL = "BOOL"
    FLOAT = "FLOAT64"


@dataclass(frozen=True)
class Probe:
    id: str
    expression: str
    kind: ScalarKind
    value: int | bool | float


# IDs match the separately administered cards and answer key. Repairs use only
# existing words: there is no hypothetical-language evaluator in this trial.
PROBES = (
    Probe("1", "less_equal 8", ScalarKind.INT, 7),
    Probe("2", "3 decrement 5", ScalarKind.BOOL, True),
    Probe("3", "(less_equal identity) 8", ScalarKind.BOOL, True),
    Probe("4", "(plus less_equal) 8", ScalarKind.INT, 15),
    Probe("5a", "(decrement plus identity) 8", ScalarKind.INT, 15),
    Probe("5b", "3 (decrement plus identity) 8", ScalarKind.INT, 9),
    Probe("6", "(identity decrement identity) 8", ScalarKind.BOOL, True),
    Probe("repair-1", "decrement 8", ScalarKind.INT, 7),
    Probe("repair-2", "3 less_equal 5", ScalarKind.BOOL, True),
    Probe("repair-4", "(plus decrement) 8", ScalarKind.INT, 15),
    Probe("repair-5b", "3 (less_equal plus identity) 8", ScalarKind.INT, 9),
    Probe("repair-6", "(identity less_equal identity) 8", ScalarKind.BOOL, True),
    Probe("reference-at-most", "2 <: 2", ScalarKind.BOOL, True),
    Probe("reference-decrement", "<: 4", ScalarKind.INT, 3),
    Probe("noun-bond", "(3 bind less_equal) 8", ScalarKind.BOOL, True),
    Probe("verb-bond-monad", "(less_equal bind identity) 8", ScalarKind.INT, 7),
    Probe("verb-bond-dyad", "3 (less_equal bind identity) 8", ScalarKind.BOOL, True),
    Probe("singleton-insert", "decrement insert 8", ScalarKind.INT, 8),
    Probe("float", "less_equal 2.5", ScalarKind.FLOAT, 1.5),
)


HEADER = '''from std.collections import List
from std.testing import assert_equal, assert_true
from mojj import Expr, Noun
from mojj.nouns import NounDType
from mojj._syntax import Kind, parse
from mojj._session import Session, evaluate


def audit(id: String, source: String) raises -> Int:
    var ast = parse(source)
    assert_equal(ast.error, "")
    var hits = 0
    for node in ast.nodes:
        if node.kind == Kind.LESS_EQUAL:
            hits += 1
    if hits == 0:
        return 0
    var root = ast.nodes[ast.root]
    var role: String
    if root.kind == Kind.MONAD and ast.nodes[root.a].kind == Kind.LESS_EQUAL:
        role = "monad"
    elif root.kind == Kind.DYAD and ast.nodes[root.a].kind == Kind.LESS_EQUAL:
        role = "dyad"
    else:
        raise Error("new target structure needs manual role review: " + id)
    print("CORPUS|" + id + "|" + role + "|" + String(hits))
    return 1


def binding(name: String, allowed: Bool) raises:
    var env = Session()
    var accepted = True
    try:
        env.assign(name, Noun(17))
    except error:
        assert_equal(String(error), "reserved or invalid name: " + name)
        accepted = False
    assert_equal(accepted, allowed)


def script_sentence(source: String) raises -> Int:
    var ast = parse(source, session=True)
    assert_equal(ast.error, "")
    var hits = 0
    for index in range(len(ast.nodes)):
        var node = ast.nodes[index]
        if node.kind == Kind.LESS_EQUAL:
            # Deliberately bounded: a new alias or indirect use needs review.
            assert_equal(ast.name_at(node.position), "decrement")
            var parents = 0
            for parent in ast.nodes:
                if parent.kind == Kind.MONAD and parent.a == index:
                    parents += 1
            assert_equal(parents, 1)
            hits += 1
    assert_true(hits > 0)
    return hits


def main() raises:
    var selected = 0
'''


def driver(cases: list[dict], scripts: dict[str, list[str]]) -> str:
    lines = [HEADER]
    for case in cases:
        lines.append(f'    selected += audit({json.dumps(case["id"])}, '
                     f'{json.dumps(case["expression"])})\n')
    lines.append('    assert_equal(selected, 2)\n')
    for index, (path, sentences) in enumerate(scripts.items()):
        lines.append(f'    var script_{index} = 0\n')
        for sentence in sentences:
            lines.append(f'    script_{index} += script_sentence({json.dumps(sentence)})\n')
        lines.extend((
            f'    assert_equal(script_{index}, {len(sentences)})\n',
            f'    print({json.dumps("SCRIPT|" + path + "|")} + String(script_{index}))\n',
        ))
    for probe in PROBES:
        accessor = {ScalarKind.INT: "as_int", ScalarKind.BOOL: "as_bool",
                    ScalarKind.FLOAT: "as_float"}[probe.kind]
        lines.extend((
            f'    var p_{probe.id.replace("-", "_")} = '
            f'Expr[{json.dumps(probe.expression)}].value()\n',
            f'    assert_equal(p_{probe.id.replace("-", "_")}.rank, 0)\n',
            f'    assert_true(p_{probe.id.replace("-", "_")}.dtype '
            f'== NounDType.{probe.kind})\n',
            f'    assert_equal(p_{probe.id.replace("-", "_")}.{accessor}(), '
            f'{probe.value!r})\n',
        ))
    for index, word in enumerate(ALIASES):
        literal = json.dumps(word)
        name = f"alias_{index}"
        lines.extend((
            f'    var {name} = parse({literal})\n',
            f'    assert_equal({name}.error, "")\n',
            f'    assert_true({name}.nodes[{name}.root].kind == Kind.LESS_EQUAL)\n',
            f'    assert_equal(Expr[{literal}].describe(), "less-equal")\n',
            f'    assert_equal(Expr[{json.dumps(word + " 8")}].value().as_int(), 7)\n',
            f'    assert_equal(Expr[{json.dumps("3 " + word + " 5")}].value().as_bool(), True)\n',
            f'    binding({literal}, False)\n',
        ))
    lines.append('''    binding("at_most", True)
    var env = Session()
    env.assign("at_most", Noun(17))
    assert_equal(evaluate["at_most"](env).as_int(), 17)
    var missing_right = parse("3 less_equal")
    assert_true(missing_right.error != "")
    var samples = Expr["less_equal 4 8 12"].value()
    assert_true(samples.dtype == NounDType.INT)
    assert_equal(samples.dims(), [3])
    assert_equal(samples.as_ints(), [3, 7, 11])
    var comparison = Expr["6 less_equal 4 8 12"].value()
    assert_true(comparison.dtype == NounDType.BOOL)
    assert_equal(comparison.dims(), [3])
    assert_equal(comparison.as_bools(), [False, True, True])
    print("FIXTURES|PASS")
''')
    return "".join(lines)


def run(argv: list[str]) -> str:
    result = subprocess.run(argv, cwd=ROOT, text=True, capture_output=True,
                            timeout=180, check=False)
    if result.returncode:
        raise RuntimeError(f"Failed: {argv}\n{result.stdout[-5000:]}\n"
                           f"{result.stderr[-5000:]}")
    if result.stderr.strip():
        print(result.stderr.strip(), file=sys.stderr)
    return result.stdout


def main() -> None:
    raw = (ROOT / "tests/reference/cases.json").read_bytes()
    cases = json.loads(raw)
    assert len({c["id"] for c in cases}) == len(cases), "duplicate reference IDs"
    files = [p for p in run(["git", "ls-files", "tests", "examples"]).splitlines()
             if p.endswith(".mojj")]
    target = re.compile(r"<:|\b(?:" + "|".join(re.escape(a) for a in ALIASES[:-1]) + r")\b")
    scripts = {}
    for path in files:
        sentences = []
        for line in (ROOT / path).read_text().splitlines():
            if target.search(line):
                assignment = re.fullmatch(r"\s*[A-Za-z_]\w*\s*(?:=:|\bis\b)\s*(.+)", line)
                sentences.append(assignment[1] if assignment else line)
        if sentences:
            scripts[path] = sentences
    assert {p: len(s) for p, s in scripts.items()} == {
        "tests/trials/primitive-basis/iota-signed-rank2.mojj": 22,
        "tests/trials/primitive-basis/iota-witness.mojj": 2,
        "tests/trials/primitive-basis/scalar-derivations.mojj": 1,
    }, "script inventory changed; review aliases and required roles"
    print("Captured UTC:", datetime.now(timezone.utc).isoformat(), flush=True)
    print("HEAD:", run(["git", "rev-parse", "HEAD"]).strip(), flush=True)
    print("Host:", platform.system(), platform.machine(), flush=True)
    changes = run(["git", "diff", "HEAD", "--name-only", "--", "src/mojj",
                   "tests/reference/cases.json", "pixi.toml", "pixi.lock"])
    print("Tracked changes to runtime/corpus/toolchain:", changes.strip() or "none", flush=True)
    print("Toolchain:", run(["pixi", "run", "mojo", "--version"]).strip(), flush=True)
    print("Reference SHA256:", hashlib.sha256(raw).hexdigest(), flush=True)
    # Scratch source and binary are confined to the trial and automatically removed.
    with tempfile.TemporaryDirectory(prefix=".check-", dir=HERE) as scratch:
        source = Path(scratch) / "check.mojo"
        binary = Path(scratch) / "check"
        source.write_text(driver(cases, scripts))
        run(["pixi", "run", "mojo", "build", "--fp-mode", "contract=off",
             "-I", "src", str(source), "-o", str(binary)])
        output = run([str(binary)])
    rows = output.splitlines()
    assert sorted(rows) == sorted([
        "CORPUS|at-most|dyad|1", "CORPUS|decrement|monad|1", "FIXTURES|PASS",
        *(f"SCRIPT|{p}|{len(s)}" for p, s in scripts.items()),
    ]), output
    print(output, end="")
    print(f"Parsed reference cases: {len(cases)}; target-bearing: 2; target nodes: 2")
    print("Card-B role review: at-most unchanged; decrement needs `decrement 4`.")
    print("This role review covers only the two asserted direct-call ASTs.")
    print(f"Scanned {len(files)} tracked .mojj files under tests/ and examples/; "
          "25 target lines in 3 files parsed as monadic `decrement`, unchanged under B.")
    print(f"Checked {len(PROBES)} scalar fixtures, 8 alias calls, 2 vectors, "
          "4 refused bindings, 1 accepted binding/read, and missing-right parse.")


if __name__ == "__main__":
    main()
