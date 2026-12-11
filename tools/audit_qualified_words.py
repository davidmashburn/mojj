#!/usr/bin/env python3
"""Check the qualified-word candidate; keep per-occurrence audits outside Git.

Read-only against tracked source. Run with --audit-dir /absolute/private/path.
The generated registration.mojo also checks native preparation (not installation).
"""
from __future__ import annotations

import argparse
import bisect
import collections
import csv
from enum import StrEnum
import hashlib
import io
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import tokenize


ROOT = Path(__file__).resolve().parents[1]
AUDIT_REVISION = "f30ea6a3ebf17a0309f3d786586aecbb89c3e7bb"
MAPPING = ROOT / "docs/inventory/qualified-words.csv"


class Family(StrEnum):
    UNARY = "unary"
    PREDICATE = "predicate"
    REDUCTION = "reduction"
    DYAD = "dyad"
    AXIS = "axis"
    DIRECT = "direct"
    TYPED = "typed_only"


class Role(StrEnum):
    PHRASE = "mojj_source"
    LITERAL = "source_literal"
    NATIVE = "native_identifier"
    PATH = "native_path"
    COMMENT = "comment"
    DOC = "documentation"
    FROZEN = "frozen_data"
    OTHER = "other"


class Origin(StrEnum):
    AUTHORED = "authored"
    GENERATED = "active_generated"
    FROZEN = "frozen"


class PreparedForm(StrEnum):
    MONAD = "monad"
    DYAD = "dyad"
    BOTH = "both"
    NOT_PHRASE = "not_phrase"


class BuilderKind(StrEnum):
    PHRASE = "phrase"
    HOST = "host"
    DISCOVERY = "discovery"


def discover(source_root):
    """Follow the parser's actual tables, not all declared wrappers or imports."""
    words = {}

    def add(word, family, path, text, start, index=""):
        if word in words:
            assert family == Family.DIRECT, (word, family)
            return  # take_along_axis already belongs to the axis table
        words[word] = dict(flat=word, family=family, registration=
                           f"{path}:{text[:start].count(chr(10)) + 1}", index=index)

    for filename, constructor, family in (
        ("_predicate_words.mojo", "_PredicateEntry", Family.PREDICATE),
        ("_axis_reductions.mojo", "_ReductionEntry", Family.REDUCTION),
        ("_scientific_dyad_words.mojo", "_DyadEntry", Family.DYAD),
    ):
        path = "src/mojj/" + filename
        text = (source_root / path).read_text()
        for index, m in enumerate(re.finditer(constructor + r'\("((?:numpy|scipy)_\w+)"', text)):
            add(m[1], family, path, text, m.start(), index)
    path = "src/mojj/_syntax.mojo"
    syntax = (source_root / path).read_text()
    axis = syntax.split("comptime _AxisRegistry = _AxisWords[", 1)[1].split("]", 1)[0]
    for kind in re.findall(r"Kind\.(\w+)", axis):
        m = re.search(r'if self == Self\.' + kind + r':\s+return "(\w+)"', syntax)
        assert m, kind
        add(m[1], Family.AXIS, path, syntax, m.start(), kind)
    aliases = {}
    for source in sorted((source_root / "src/mojj").glob("*.mojo")):
        text = source.read_text()
        for m in re.finditer(r'comptime (\w+)\s*=\s*_UnaryWord\["((?:numpy|scipy)_\w+)"', text):
            aliases[m[1]] = (m[2], str(source.relative_to(source_root)), text, m.start())
    registry = (source_root / "src/mojj/numpy_unary.mojo").read_text().split(
        "comptime UnaryRegistry = _Registry[", 1)[1].split("]", 1)[0]
    for index, alias in enumerate(re.findall(r"_Word\w+", registry)):
        word, source, text, start = aliases[alias]
        add(word, Family.UNARY, source, text, start, index)
    for m in re.finditer(r'(?:if|elif) word == "((?:numpy|scipy)_\w+)":\s+kind = Kind\.(\w+)', syntax):
        add(m[1], Family.DIRECT, path, syntax, m.start(), m[2])
    exports = set()
    text = (source_root / "src/mojj/__init__.mojo").read_text()
    for m in re.finditer(r"^from \.\w+ import (\([\s\S]*?\)|[^\n]+)", text, re.M):
        exports.update(re.findall(r"\b(?:numpy|scipy)_\w+", m[1]))
    return words, exports - words.keys()


def upstream_inventory(source_root):
    # Invert documented public paths, keeping underscores *inside* identifiers.
    # This is evidence matching, never a parser's dots-to-underscores fallback.
    inventory = collections.defaultdict(list)
    path = "docs/inventory/scientific.csv"
    with (source_root / path).open() as stream:
        for line, row in enumerate(csv.DictReader(stream), 2):
            inventory[row["api"].replace(".", "_")].append((row["api"], f"{path}:{line}"))
    return inventory


def check_mapping(source_root, words, typed):
    with MAPPING.open() as stream:
        rows = list(csv.DictReader(stream))
    assert len(rows) == len({r["flat"] for r in rows}), "duplicate mapping rows"
    assert {r["flat"] for r in rows} == words.keys() | typed, "registry/export drift"
    inventory = upstream_inventory(source_root)
    names = (source_root / "src/mojj/_scientific_names.mojo").read_text()
    constants = dict(re.findall(r'comptime (\w+) = "([^"]+)"', names))
    aliases = {constants[key]: flat for key, flat in re.findall(
        r'if name == (\w+):\s+return "([^"]+)"', names)}
    assert set(aliases.values()) <= words.keys(), aliases
    for row in rows:
        flat = row["flat"]
        assert row["family"] == (words[flat]["family"] if flat in words else Family.TYPED)
        if flat == "scipy_sparse_csr_matvec":
            assert not row["qualified"] and not inventory[flat], "CSR has no identical public path"
        else:
            assert inventory[flat] == [(row["qualified"], row["upstream_evidence"])], row
        if flat in words:
            assert row["registration"] == words[flat]["registration"], row
            assert row["compiled_phrase"] == "yes", row
            assert row["prepared_named"] in {PreparedForm.MONAD, PreparedForm.DYAD, PreparedForm.BOTH}, row
        else:
            assert row["compiled_phrase"] == "no" and row["prepared_named"] == PreparedForm.NOT_PHRASE, row
        assert row["qualified_registered"] == ("yes" if aliases.get(row["qualified"]) == flat else "no"), row
    return rows


def lexical_spans(text, suffix):
    starts = [0] + [m.end() for m in re.finditer("\n", text)]
    if suffix in {".py", ".mojo"}:
        # tokenize is lexical: Mojo's grammar need not be valid Python.
        for token in tokenize.generate_tokens(io.StringIO(text).readline):
            if token.type in {tokenize.STRING, getattr(tokenize, "FSTRING_MIDDLE", -1), tokenize.COMMENT}:
                role = Role.COMMENT if token.type == tokenize.COMMENT else Role.LITERAL
                yield (starts[token.start[0] - 1] + token.start[1],
                       starts[token.end[0] - 1] + token.end[1], role)
    else:
        for m in re.finditer(r'//[^\n]*|/\*[\s\S]*?\*/|"(?:\\.|[^"\\])*"|\x27(?:\\.|[^\x27\\])*\x27|`(?:\\.|[^`\\])*`', text):
            yield m.start(), m.end(), Role.COMMENT if m[0].startswith(("//", "/*")) else Role.LITERAL


def area(path):
    for prefix in ("examples/", "tests/trials/primitive-basis/", "tests/trials/",
                   "tests/perf/", "tests/", "python/", "editors/", "bin/", "src/", "docs/"):
        if path.startswith(prefix):
            return prefix.rstrip("/")
    return "root/other"


def occurrences(source_root, words):
    """One row per (tracked file, byte offset), including repeated tokens on a line.

    Literal means a lexical source string: phrases, labels, expected descriptions,
    diagnostics, and registry names. It deliberately does not claim all strings
    are executable Mojj. Documentation stays separate from native code counts.
    """
    pattern = re.compile(r"(?<![A-Za-z0-9_])(?:" + "|".join(sorted(words, key=len, reverse=True)) + r")(?![A-Za-z0-9_])")
    # The caller checks out the pinned audit revision in a temporary directory.
    paths = subprocess.check_output(["git", "ls-tree", "-r", "--name-only", "-z", "HEAD"], cwd=source_root).decode().split("\0")
    for path in filter(None, paths):
        source = source_root / path
        text = source.read_text(errors="replace")
        matches = list(pattern.finditer(text))
        if not matches:
            continue
        suffix = source.suffix
        active_json = path in {"editors/vscode/vocabulary.json", "tests/numpy/fixtures.json"}
        frozen = ("/checked/" in path or suffix in {".csv", ".log", ".txt"}
                  or (suffix == ".json" and not active_json))
        generated = (text.startswith('"""Generated') or path == "tests/numpy/fixtures.json")
        origin = Origin.FROZEN if frozen else Origin.GENERATED if generated else Origin.AUTHORED
        code = suffix in {".py", ".mojo", ".js", ".c", ".h", ".sh"}
        spans = list(lexical_spans(text, suffix)) if code else []
        offsets = [s[0] for s in spans]
        for m in matches:
            role = (Role.FROZEN if frozen else Role.PHRASE if suffix == ".mojj"
                    else Role.DOC if suffix == ".md" else Role.NATIVE if code
                    else Role.LITERAL if active_json else Role.OTHER)
            if suffix == ".patch":
                line_start = text.rfind("\n", 0, m.start()) + 1
                if text[line_start:].startswith(("--- a/", "+++ b/")):
                    role = Role.PATH
            i = bisect.bisect_right(offsets, m.start()) - 1
            if not frozen and i >= 0 and spans[i][0] <= m.start() < spans[i][1]:
                role = spans[i][2]
            yield dict(path=path, offset=len(text[:m.start()].encode()),
                       line=text[:m.start()].count("\n") + 1, word=m[0],
                       area=area(path), role=role, origin=origin)


def probe_identity(source_root):
    sources = sorted((source_root / "src/mojj").glob("*.mojo")) + sorted((source_root / "python").glob("*.mojo"))
    sources.append(source_root / "tests/test_qualified_names.mojo")
    digest = hashlib.sha256()
    for source in sources:
        digest.update(str(source.relative_to(source_root)).encode() + b"\0" + source.read_bytes())
    return "PROBE-SOURCES " + digest.hexdigest()


def spelling_builders(source_root):
    """Separate construction sites from occurrences of complete registered words."""
    prefix = re.compile(r'\b(?:numpy|scipy)_(?:[A-Za-z0-9]+_)*(?=\{|[\x27"])')
    paths = subprocess.check_output(["git", "ls-tree", "-r", "--name-only", "HEAD"], cwd=source_root).decode().splitlines()
    for path in paths:
        if Path(path).suffix not in {".py", ".mojo", ".js"}:
            continue
        for number, line in enumerate((source_root / path).read_text().splitlines(), 1):
            if not prefix.search(line) and '.replace(".", "_")' not in line:
                continue
            if path in {"bin/mojj_prompt.py", "src/mojj/_syntax.mojo"}:
                kind = BuilderKind.DISCOVERY
            elif path in {"tests/numpy/signal/generate.py", "tests/numpy/unary/compare_backends.py"}:
                kind = BuilderKind.HOST
            else:
                kind = BuilderKind.PHRASE
            yield dict(path=path, line=number, kind=kind, source=line.strip())


def check_module_roots(source_root):
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(source_root / "bin"))
    from mojj_modules import BindingKind, Modules, Namespace

    modules = Modules(source_root)
    for root, message in {"numpy": "module name is reserved for scientific words: numpy",
                          "scipy": "module name is reserved for scientific words: scipy",
                          "i": "module name collides with J spelling: i.",
                          "o": "module name collides with J spelling: o."}.items():
        try:
            modules.import_into(root, modules.main, None, None)
        except ValueError as error:
            assert str(error) == message, error
        else:
            raise AssertionError("reserved root was imported: " + root)
    scope = Namespace("M1X", "stats")
    for root in ("numpy", "scipy"):
        modules.bind(scope, root, BindingKind.NOUN)
        assert modules.qualify(root, scope) == "M1X" + root
    source = "numpy.sum axis 0 scipy.special.entr .5"
    assert modules.qualify(source, scope) == source


def write_probe(source_root, words, typed, rows, output):
    lines = ["from std.collections import List", "from std.testing import assert_equal, assert_true",
             "from mojj import Expr, Noun", "from mojj._syntax import parse, Kind",
             "from mojj._session import Session, evaluate",
             "from mojj.numpy_unary import UnaryRegistry",
             "from mojj._axis_reductions import reduction_index",
             "from mojj._predicate_words import predicate_index",
             "from mojj._scientific_dyad_words import dyad_index",
             "from phrase_runtime import prepare_phrase",
             "from test_qualified_names import test_qualified_names", "", "def main() raises:",
             f'    print("{probe_identity(source_root)}")',
             "    test_qualified_names()",
             '    assert_equal(Expr["1 2 3(+/.*)4 5 6"].value().as_int(), 32)',
             '    assert_equal(Expr["scipy.special.entr.5"].value().as_float(), Expr["scipy_special_entr .5"].value().as_float())',
             '    for source in List[String](["1 2 3(numpy_sum.times)4 5 6", "1 2 3(numpy.sum.times)4 5 6",',
             '        "1 2 3(scipy_special_entr.times)4 5 6", "1 2 3(scipy.special.entr.times)4 5 6"]):',
             '        assert_true(parse(source).error != "")',
             '    var env = Session()',
             '    env.assign("numpy", Noun(99))', '    env.assign("scipy", Noun(88))',
             '    env.assign("P", Noun(List[Float64]([0.125, 0.25, 0.625])))',
             '    assert_equal(evaluate["numpy.sum P"](env).as_float(), 1.)',
             '    assert_equal(evaluate["scipy.special.entr P"](env).as_floats(), Expr["scipy_special_entr"].monad(Noun(List[Float64]([0.125, 0.25, 0.625]))).as_floats())',
             '    assert_equal(evaluate["numpy"](env).as_int(), 99)',
             '    assert_equal(evaluate["scipy"](env).as_int(), 88)',
             '    assert_equal(prepare_phrase("numpy.sum A"), prepare_phrase("numpy_sum A"))',
             '    assert_equal(prepare_phrase("scipy.special.entr A"), prepare_phrase("scipy_special_entr A"))']
    for row in rows:
        if not row["qualified"]:
            continue
        if row["qualified_registered"] == "yes":
            lines += [f'    assert_equal(parse("{row["qualified"]}").error, "")']
        else:
            lines += [f'    assert_equal(parse("{row["qualified"]}").error, "Mojj syntax at byte 0: unknown qualified word \'{row["qualified"]}\'")']
    lookups = {Family.UNARY: "UnaryRegistry.index", Family.REDUCTION: "reduction_index",
               Family.PREDICATE: "predicate_index", Family.DYAD: "dyad_index"}
    for word, entry in sorted(words.items()):
        lines += [f'    assert_equal(Expr["{word}"].describe(), "{word}")',
                  f'    assert_equal(parse("{word}").error, "")']
        if entry["family"] in lookups:
            lines += [f'    assert_equal({lookups[entry["family"]]}("{word}"), {entry["index"]})']
    lines += ["    var names = List[String](["] + [f'        "{w}",' for w in sorted(words)] + [
        "    ])", "    for name in names:",
        '        for source in List[String]([name, name + " A", "A " + name + " B"]):',
        "            try:", "                var program = prepare_phrase(source)",
        '                print("PREPARED\\t" + source + "\\t" + String(len(program)))',
        "            except e:", '                print("REJECTED\\t" + source + "\\t" + String(e))']
    for word in sorted(typed):
        lines += [f'    assert_true(parse("{word}").error != "")',
                  f'    var typed_{word} = parse("{word}", session=True)',
                  f'    assert_true(typed_{word}.nodes[typed_{word}.root].kind == Kind.NAME)']
    lines += [f'    print("PASS {len(words)} compiled descriptions/registrations, {len(typed)} typed-only exclusions, pilot/J checks")']
    output.write_text("\n".join(lines) + "\n")


def check_prepared(source_root, rows, log):
    assert probe_identity(source_root) in log.read_text(), "probe input source fingerprint mismatch"
    accepted = collections.defaultdict(set)
    for line in log.read_text().splitlines():
        if not line.startswith("PREPARED\t"):
            continue
        source = line.split("\t")[1]
        pieces = source.split()
        assert len(pieces) in {2, 3}, ("unexpected bare prepared verb", source)
        word = pieces[0] if len(pieces) == 2 else pieces[1]
        accepted[word].add(PreparedForm.MONAD if len(pieces) == 2 else PreparedForm.DYAD)
    for row in rows:
        if row["family"] == Family.TYPED:
            continue
        forms = accepted.pop(row["flat"])
        actual = PreparedForm.BOTH if len(forms) == 2 else next(iter(forms))
        assert actual == row["prepared_named"], row
    assert not accepted, accepted
    assert f"PASS {sum(r['family'] != Family.TYPED for r in rows)} compiled descriptions/registrations" in log.read_text()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--audit-dir", required=True, type=Path)
    probe = parser.add_mutually_exclusive_group()
    probe.add_argument("--verify-prepared", action="store_true", help="run the generated probe with mojo from PATH against the pinned sources")
    probe.add_argument("--probe-log", type=Path, help="verify declared preparation forms against a completed Mojo probe")
    args = parser.parse_args()
    output = args.audit_dir.expanduser().resolve()
    assert not output.is_relative_to(ROOT), "raw audit must stay outside the checkout"
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="mojj-word-audit-") as scratch:
        source_root = Path(scratch) / "source"
        subprocess.run(["git", "clone", "--quiet", "--shared", "--no-checkout",
                        str(ROOT), str(source_root)], check=True)
        subprocess.run(["git", "checkout", "--quiet", "--detach", AUDIT_REVISION],
                       cwd=source_root, check=True)
        audit(source_root, output, args.probe_log, args.verify_prepared)


def audit(source_root, output, probe_log, verify_prepared):
    words, typed = discover(source_root)
    rows = check_mapping(source_root, words, typed)
    check_module_roots(source_root)
    probe_path = output / "registration.mojo"
    write_probe(source_root, words, typed, rows, probe_path)
    if verify_prepared:
        probe_log = output / "registration.log"
        with probe_log.open("w") as stream:
            subprocess.run(["mojo", "run", "--fp-mode", "contract=off", "-I", "src",
                            "-I", "python", "-I", "tests", str(probe_path)],
                           cwd=source_root, stdout=stream, stderr=subprocess.STDOUT, check=True)
    if probe_log:
        check_prepared(source_root, rows, probe_log)
    hits = list(occurrences(source_root, words))
    assert len(hits) == len({(h["path"], h["offset"]) for h in hits})
    with (output / "occurrences.tsv").open("w") as stream:
        writer = csv.DictWriter(stream, fieldnames=list(hits[0]), delimiter="\t")
        writer.writeheader()
        writer.writerows(hits)
    builders = list(spelling_builders(source_root))
    with (output / "builders.tsv").open("w") as stream:
        writer = csv.DictWriter(stream, fieldnames=["path", "line", "kind", "source"], delimiter="\t")
        writer.writeheader()
        writer.writerows(builders)
    summary = dict(revision=AUDIT_REVISION,
                   families=dict(collections.Counter(e["family"] for e in words.values())),
                   phrase_words=len(words), typed_only=len(typed), occurrences=len(hits),
                   files=len({h["path"] for h in hits}),
                   roles=dict(collections.Counter(h["role"] for h in hits)),
                   origins={o: dict(collections.Counter(h["role"] for h in hits if h["origin"] == o))
                            for o in Origin},
                   prepared_verified=bool(probe_log),
                   builder_sites=dict(collections.Counter(b["kind"] for b in builders)),
                   areas={a: dict(collections.Counter(h["role"] for h in hits if h["area"] == a))
                          for a in sorted({h["area"] for h in hits})})
    (output / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
