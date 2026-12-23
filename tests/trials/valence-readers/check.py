"""Check current decrement/comparison contracts and retained reader fixtures.

Run from the repository root: python3 tests/trials/valence-readers/check.py
The cards and verification.txt retain the historical December 17 trial. Current
English words have separate argument contracts; the J glyph keeps both roles.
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
sys.path.insert(0, str(ROOT / "bin"))
from mojj_prompt import expand_verbs

ALIASES = ("less_equal", "decrement", "le", "<:")


class Parent(StrEnum):
    REFLEX = "REFLEX"
    MONAD = "MONAD"
    FORK = "FORK"
    INSERT = "INSERT"
    DYAD = "DYAD"


# Script name -> (number of lines, expected AST parent, prior verb definitions).
# Other names on the selected RHSs denote nouns. Additions require role review.
SCRIPT_ROLES = {
    "comparison-reflect": (1, Parent.REFLEX, ()),
    "copy-checked": (1, Parent.MONAD, ("isAtom",)),
    "copy-fold-vector": (1, Parent.FORK, ("counts", "weights", "moduli", "remainders")),
    "copy-gather": (1, Parent.INSERT, ("ends", "sites")),
    "copy-scalar": (1, Parent.INSERT, ("ends", "sites")),
    "copy-segmented": (1, Parent.MONAD, ()),
    "iota-signed-rank2": (22, Parent.MONAD, ()),
    "iota-witness": (2, Parent.MONAD, ()),
    "mean-dyad-bounded": (1, Parent.MONAD, ()),
    "mean-dyad-split": (1, Parent.MONAD, ()),
    "moveaxis-list": (1, Parent.DYAD, ()),
    "scalar-derivations": (1, Parent.MONAD, ()),
}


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


# IDs match the historical cards and answer key. Keep rejected calls below
# rather than silently dropping fixtures whose argument contract changed.
PROBES = (
    Probe("3", "(less_equal identity) 8", ScalarKind.BOOL, True),
    Probe("5a", "(decrement plus identity) 8", ScalarKind.INT, 15),
    Probe("repair-1", "decrement 8", ScalarKind.INT, 7),
    Probe("repair-2", "3 less_equal 5", ScalarKind.BOOL, True),
    Probe("repair-4", "(plus decrement) 8", ScalarKind.INT, 15),
    Probe("repair-5b", "3 (less_equal plus identity) 8", ScalarKind.INT, 9),
    Probe("repair-6", "(identity less_equal identity) 8", ScalarKind.BOOL, True),
    Probe("reference-at-most", "2 <: 2", ScalarKind.BOOL, True),
    Probe("reference-decrement", "<: 4", ScalarKind.INT, 3),
    Probe("noun-bond", "(3 bind less_equal) 8", ScalarKind.BOOL, True),
    Probe("verb-bond-dyad", "3 (less_equal bind identity) 8", ScalarKind.BOOL, True),
    Probe("repair-verb-bond-monad", "(decrement bind identity) 8", ScalarKind.INT, 7),
    Probe("repair-singleton-insert", "less_equal insert 8", ScalarKind.INT, 8),
    Probe("repair-float", "decrement 2.5", ScalarKind.FLOAT, 1.5),
)


@dataclass(frozen=True)
class Rejection:
    id: str
    expression: str
    word: str
    required: Parent

    @property
    def diagnostic(self) -> str:
        arguments = {Parent.MONAD: "one argument", Parent.DYAD: "two arguments"}
        return (f"Mojj syntax at byte {self.expression.index(self.word)}: "
                f"'{self.word}' takes {arguments[self.required]}")


REJECTIONS = (
    Rejection("1", "less_equal 8", "less_equal", Parent.DYAD),
    Rejection("2", "3 decrement 5", "decrement", Parent.MONAD),
    Rejection("4", "(plus less_equal) 8", "less_equal", Parent.DYAD),
    Rejection("5b", "3 (decrement plus identity) 8", "decrement", Parent.MONAD),
    Rejection("6", "(identity decrement identity) 8", "decrement", Parent.MONAD),
    Rejection("verb-bond-monad", "(less_equal bind identity) 8", "less_equal", Parent.DYAD),
    Rejection("singleton-insert", "decrement insert 8", "decrement", Parent.MONAD),
    Rejection("float", "less_equal 2.5", "less_equal", Parent.DYAD),
    Rejection("vector", "less_equal 4 8 12", "less_equal", Parent.DYAD),
)


# A missing required role denotes the J glyph's established two-role contract.
ALIAS_CONTRACTS = (
    ("less_equal", "less_equal", Parent.DYAD),
    ("decrement", "decrement", Parent.MONAD),
    ("le", "le", Parent.DYAD),
    ("<:", "less-equal", None),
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


def rejected(id: String, source: String, diagnostic: String) raises:
    for session in [False, True]:
        var ast = parse(source, session=session)
        if ast.error != diagnostic:
            raise Error("wrong rejection for " + id + ": " + ast.error)


def script_sentence(source: String, expected: Kind) raises -> Int:
    var ast = parse(source, session=True)
    assert_equal(ast.error, "")
    var hits = 0
    for index in range(len(ast.nodes)):
        var node = ast.nodes[index]
        if node.kind == Kind.LESS_EQUAL:
            var alias = "decrement" if expected == Kind.MONAD else "less_equal"
            assert_equal(ast.name_at(node.position), alias)
            var parents = 0
            for j in range(len(ast.nodes)):
                var parent = ast.nodes[j]
                if parent.kind != expected:
                    continue
                if expected == Kind.FORK:
                    parents += Int(parent.b == index)
                elif parent.a == index:
                    if expected == Kind.INSERT:
                        # "table" is dyadic here because it centers a fork.
                        var forks = 0
                        for outer in ast.nodes:
                            if outer.kind == Kind.FORK and outer.b == j:
                                forks += 1
                        assert_equal(forks, 1)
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
        role = SCRIPT_ROLES[Path(path).stem][1]
        for sentence in sentences:
            lines.append(f'    script_{index} += script_sentence({json.dumps(sentence)}, Kind.{role})\n')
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
    for rejection in REJECTIONS:
        lines.append(f'    rejected({json.dumps(rejection.id)}, '
                     f'{json.dumps(rejection.expression)}, '
                     f'{json.dumps(rejection.diagnostic)})\n')
    for index, (word, description, required) in enumerate(ALIAS_CONTRACTS):
        literal = json.dumps(word)
        name = f"alias_{index}"
        lines.extend((
            f'    var {name} = parse({literal})\n',
            f'    assert_equal({name}.error, "")\n',
            f'    assert_true({name}.nodes[{name}.root].kind == Kind.LESS_EQUAL)\n',
            f'    assert_equal(Expr[{literal}].describe(), {json.dumps(description)})\n',
            f'    binding({literal}, False)\n',
        ))
        for role, expression, accessor, value in (
            (Parent.MONAD, word + " 8", "as_int", "7"),
            (Parent.DYAD, "3 " + word + " 5", "as_bool", "True"),
        ):
            if required is None or required == role:
                lines.append(f'    assert_equal(Expr[{json.dumps(expression)}].value().'
                             f'{accessor}(), {value})\n')
            else:
                rejection = Rejection("alias-" + word, expression, word, required)
                lines.append(f'    rejected({json.dumps(rejection.id)}, '
                             f'{json.dumps(expression)}, '
                             f'{json.dumps(rejection.diagnostic)})\n')
    lines.append('''    binding("at_most", True)
    var env = Session()
    env.assign("at_most", Noun(17))
    assert_equal(evaluate["at_most"](env).as_int(), 17)
    var missing_right = parse("3 less_equal")
    assert_true(missing_right.error != "")
    var samples = Expr["decrement 4 8 12"].value()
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
        verbs = {}
        prior = SCRIPT_ROLES.get(Path(path).stem, (0, None, ()))[2]
        for line in (ROOT / path).read_text().splitlines():
            assignment = re.fullmatch(r"\s*([A-Za-z_]\w*)\s*(?:=:|\bis\b)\s*(.+)", line)
            if target.search(line):
                assert set(verbs) == set(prior), path
                sentences.append(expand_verbs(assignment[2] if assignment else line, verbs))
            if assignment and assignment[1] in prior:
                verbs[assignment[1]] = expand_verbs(assignment[2], verbs)
        if sentences:
            scripts[path] = sentences
    assert {p: len(s) for p, s in scripts.items()} == {
        f"tests/trials/primitive-basis/{name}.mojj": spec[0]
        for name, spec in SCRIPT_ROLES.items()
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
    print("J-glyph reference roles unchanged: at-most dyad and decrement monad.")
    print("The English decrement/comparison contracts are checked separately.")
    print(f"Scanned {len(files)} tracked .mojj files under tests/ and examples/; "
          f"{sum(map(len, scripts.values()))} target lines in {len(scripts)} files matched reviewed roles.")
    alias_calls = sum(2 if required is None else 1
                      for _, _, required in ALIAS_CONTRACTS)
    alias_rejections = 2 * len(ALIAS_CONTRACTS) - alias_calls
    print(f"Checked {len(PROBES)} scalar fixtures, {alias_calls} accepted alias calls, "
          f"{len(REJECTIONS) + alias_rejections} role rejections in both parse modes, "
          "2 vectors, 4 refused bindings, 1 accepted binding/read, and missing-right parse.")


if __name__ == "__main__":
    main()
