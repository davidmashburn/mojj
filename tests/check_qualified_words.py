#!/usr/bin/env python3
"""Reconcile the converted vocabulary and optionally run its native migration probe.

The inventory CSV and audit_qualified_words.py retain the pinned pre-conversion
census. This check reads the current worktree and writes only isolated build
artifacts. Full integration gates belong to the caller.
"""
from __future__ import annotations

import argparse
import collections
import csv
from enum import StrEnum
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "bin"))
sys.path.insert(0, str(ROOT / "tools"))
from mojj_prompt import AXIS_VERBS, QUALIFIED_VERBS, VERB_WORDS, completion_words
from audit_qualified_words import Family, Origin, PreparedForm, Role, occurrences, spelling_builders


class Purpose(StrEnum):
    FROZEN = "historical evidence"
    CENSUS = "pinned pre-conversion census"
    LOCAL = "retirement and local-binding controls"
    NATIVE = "native API, operation identity, diagnostic or typed display"
    DOCUMENTATION = "native API documentation"
    INSTRUCTIONS = "unchanged project instructions"


def retained_token_purpose(hit):
    path = hit["path"]
    if hit["origin"] == Origin.FROZEN or path.endswith("/RESULT.md"):
        return Purpose.FROZEN
    if path in {"tools/audit_qualified_words.py", "docs/inventory/qualified-words.md"}:
        return Purpose.CENSUS
    if path == "AGENTS.md":
        return Purpose.INSTRUCTIONS
    if path == "python/tests/test_api.py" and hit["role"] == Role.NATIVE:
        return Purpose.LOCAL
    if hit["role"] == Role.LITERAL and path in {
        "tests/test_qualified_names.mojo", "tests/test_cli.py", "tests/test_modules.py",
        "python/tests/test_api.py", "editors/vscode/test/completions.test.js",
    }:
        return Purpose.LOCAL
    if hit["role"] == Role.DOC:
        if path in {"docs/SYNTAX.md", "docs/CLI.md"}:
            line = (ROOT / path).read_text().splitlines()[hit["line"] - 1]
            if f"`{hit['word']}`" in line:
                return Purpose.LOCAL
        return Purpose.DOCUMENTATION
    assert hit["role"] in {Role.NATIVE, Role.LITERAL, Role.COMMENT, Role.PATH}, hit
    return Purpose.NATIVE


def reconcile():
    with (ROOT / "docs/inventory/qualified-words.csv").open() as stream:
        rows = list(csv.DictReader(stream))
    for row in rows:
        row["family"] = Family(row["family"])
        row["prepared_named"] = PreparedForm(row["prepared_named"])
    phrases = [r for r in rows if r["family"] != Family.TYPED]
    typed = [r for r in rows if r["family"] == Family.TYPED]
    expected = {r["qualified"]: r["flat"] for r in phrases}
    assert len(phrases) == len(expected) == len(set(expected.values())) == 121
    assert len(typed) == 13
    names = (ROOT / "src/mojj/_scientific_names.mojo").read_text()
    entries = re.findall(r'_ScientificName\("([^"]+)", "([^"]+)"\)', names)
    assert len(entries) == len(set(entries)) == len(expected)
    assert dict(entries) == expected, "exact phrase registry differs from mapped set"
    vocabulary = json.loads((ROOT / "editors/vscode/vocabulary.json").read_text())
    assert QUALIFIED_VERBS == expected.keys()
    assert {w for w in VERB_WORDS if w.startswith(("numpy.", "scipy."))} == expected.keys()
    assert set(expected.values()).isdisjoint(VERB_WORDS)
    assert set(vocabulary["verbs"]) == VERB_WORDS
    assert set(vocabulary["axisVerbs"]) == AXIS_VERBS
    assert all(words == sorted(set(words)) for words in vocabulary.values())
    assert set(completion_words("scipy.special.")) == {q for q in expected if q.startswith("scipy.special.")}
    assert set(completion_words("")).isdisjoint(expected)
    axis = {r["qualified"] for r in phrases if r["family"] in {Family.AXIS, Family.REDUCTION}}
    assert AXIS_VERBS == axis
    # Native tables carry stable serialized indices. Check each position against
    # the census rather than merely verifying equal list lengths.
    for filename, constructor, family in (
        ("_predicate_words.mojo", "_PredicateEntry", Family.PREDICATE),
        ("_axis_reductions.mojo", "_ReductionEntry", Family.REDUCTION),
        ("_scientific_dyad_words.mojo", "_DyadEntry", Family.DYAD),
    ):
        source = (ROOT / "src/mojj" / filename).read_text()
        actual = re.findall(constructor + r'\("([^"]+)"', source)
        original = subprocess.check_output(["git", "show", "f30ea6a:src/mojj/" + filename], cwd=ROOT, text=True)
        assert actual == re.findall(constructor + r'\("([^"]+)"', original), family
    syntax = (ROOT / "src/mojj/_syntax.mojo").read_text()
    original = subprocess.check_output(["git", "show", "f30ea6a:src/mojj/_syntax.mojo"], cwd=ROOT, text=True)
    assert syntax.split("struct Kind(", 1)[1].split("    def is_statistic", 1)[0] == original.split("struct Kind(", 1)[1].split("    def is_statistic", 1)[0]
    return phrases, typed


def retained_builder_purpose(builder):
    path, source = builder["path"], builder["source"]
    if path == "tools/audit_qualified_words.py":
        return "Pinned pre-conversion audit; constructs the historical census and probe."
    if path == "tests/numpy/signal/generate.py":
        return "Emits native Mojo API calls; no phrase lookup."
    if path == "tests/numpy/unary/compare_backends.py":
        return "Selects native backend expressions from the shared typed-operation keys."
    if path == "tests/numpy/unary/generate.py" and source.startswith('**{f"numpy_{name}"'):
        return "Native operation keys shared with compare_backends; phrases use a separate dotted builder."
    if path == "tests/numpy/reductions/generate.py" and source == "op = 'numpy_' + fun.__name__":
        return "Native Mojo call symbol; phrase is built separately with numpy."
    if path == "tests/numpy/scans/generate.py" and source == 'name = "numpy_" + op.__name__':
        return "Native Mojo call symbol; phrase is built separately with numpy."
    if path == "tests/test_cli.py" and source == 'if not word.startswith(("numpy_", "scipy_"))}':
        return "Excludes private operation IDs from the test's parser-discovery extraction."
    if path == "tests/test_cli.py" and source == 'self.assertEqual(completion_words("scipy_special_"), [])':
        return "Negative discovery control: a retired prefix offers no library completions."
    raise AssertionError(f"Unreconciled flat-name builder: {path}:{builder['line']}: {source}")


def write_probe(phrases, typed, path):
    lines = [
        "from std.collections import List",
        "from std.testing import assert_equal, assert_true, assert_raises",
        "from mojj import Expr, Noun",
        "from mojj._syntax import parse, Kind, Part",
        "from mojj._session import Session, validate_name",
        "from mojj._scientific_names import scientific_name",
        "from mojj.numpy_unary import UnaryRegistry",
        "from mojj._axis_reductions import reduction_index",
        "from mojj._predicate_words import predicate_index",
        "from mojj._scientific_dyad_words import dyad_index",
        "from phrase_runtime import prepare_phrase",
        "", "@fieldwise_init", "struct Case(ImplicitlyCopyable):",
        "    var qualified: StringSlice[ImmStaticOrigin]",
        "    var flat: StringSlice[ImmStaticOrigin]",
        "    var monad: Bool", "    var dyad: Bool",
        "", "def main() raises:", "    var env = Session()",
        "    var cases = List[Case]([",
    ]
    lookup = {Family.UNARY: "UnaryRegistry.index", Family.PREDICATE: "predicate_index",
              Family.REDUCTION: "reduction_index", Family.DYAD: "dyad_index"}
    for row in phrases:
        q, old = row["qualified"], row["flat"]
        monad = row["prepared_named"] in {PreparedForm.MONAD, PreparedForm.BOTH}
        dyad = row["prepared_named"] in {PreparedForm.DYAD, PreparedForm.BOTH}
        lines += [f'        Case("{q}", "{old}", {monad}, {dyad}),']
    lines += [
        "    ])",
        "    for i in range(len(cases)):",
        "        var q = String(cases[i].qualified)",
        "        var old = String(cases[i].flat)",
        "        assert_equal(scientific_name(q), old)",
        "        var accepted = parse(q)",
        '        assert_equal(accepted.error, "")',
        "        assert_true(accepted.part == Part.VERB)",
        "        assert_equal(accepted.name_at(accepted.nodes[accepted.root].position), q)",
        '        assert_true(parse(old + " 1").error != "")',
        "        var local = parse(old, session=True)",
        '        assert_equal(local.error, "")',
        "        assert_true(local.nodes[local.root].kind == Kind.NAME)",
        "        validate_name(old)",
        "        env.assign(old, Noun(i))",
        "        assert_equal(env.lookup(old).as_int(), i)",
        '        with assert_raises():', '            _ = prepare_phrase(old + " A")',
        "        if cases[i].monad:", '            _ = prepare_phrase(q + " A")',
        "        else:", "            with assert_raises():", '                _ = prepare_phrase(q + " A")',
        "        if cases[i].dyad:", '            _ = prepare_phrase("A " + q + " B")',
        "        else:", "            with assert_raises():", '                _ = prepare_phrase("A " + q + " B")',
    ]
    for row in phrases:
        q, old = row["qualified"], row["flat"]
        lines += [f'    assert_equal(Expr["{q}"].describe(), "{q}")']
        if row["family"] in lookup:
            # Preserve the operative registry position (unary order is pinned
            # separately by comparing its declaration below).
            function = lookup[row["family"]]
            lines += [f'    assert_equal({function}(scientific_name("{q}")), {function}("{old}"))']
    for row in typed:
        old, q = row["flat"], row["qualified"]
        lines += [f'    assert_true(parse("{old}").error != "")']
        if q:
            lines += [f'    assert_true(parse("{q}", session=True).error != "")']
    lines += ['    print("PASS 121 exact descriptions, retired names/local bindings, prepared valences; 13 typed exclusions")']
    path.write_text("\n".join(lines) + "\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, default=ROOT / "build/qualified-conversion")
    parser.add_argument("--run", action="store_true")
    args = parser.parse_args()
    output = args.output_dir.resolve()
    output.mkdir(parents=True, exist_ok=True)
    phrases, typed = reconcile()
    # Pin the unary registry order independently of phrase aliases.
    unary = (ROOT / "src/mojj/numpy_unary.mojo").read_text()
    original = subprocess.check_output(["git", "show", "f30ea6a:src/mojj/numpy_unary.mojo"], cwd=ROOT, text=True)
    assert unary.split("comptime UnaryRegistry =", 1)[1] == original.split("comptime UnaryRegistry =", 1)[1]
    hits = list(occurrences(ROOT, {r["flat"] for r in phrases}))
    assert not any(h["role"] == Role.PHRASE for h in hits), "active .mojj source retains old words"
    for hit in hits:
        hit["purpose"] = retained_token_purpose(hit)
    paths = subprocess.check_output(["git", "ls-tree", "-r", "--name-only", "HEAD"], cwd=ROOT, text=True).splitlines()
    active_json = {"editors/vscode/vocabulary.json", "tests/numpy/fixtures.json"}
    pinned_audit = {"docs/inventory/qualified-words.md", "tools/audit_qualified_words.py"}
    frozen = [p for p in paths if p in pinned_audit or "/checked/" in p or p.endswith("/RESULT.md")
              or Path(p).suffix in {".csv", ".log", ".txt"}
              or (Path(p).suffix == ".json" and p not in active_json)]
    for name in frozen:
        assert (ROOT / name).read_bytes() == subprocess.check_output(["git", "show", "HEAD:" + name], cwd=ROOT), name
    with (output / "remaining-old-tokens.tsv").open("w") as stream:
        writer = csv.DictWriter(stream, fieldnames=list(hits[0]), delimiter="\t")
        writer.writeheader()
        writer.writerows(hits)
    # This checker quotes retained builders as test data, rather than constructing
    # operation names for consumers. Exclude its own controls after it is tracked.
    builders = [b for b in spelling_builders(ROOT) if b["path"] != "tests/check_qualified_words.py"]
    for builder in builders:
        builder["purpose"] = retained_builder_purpose(builder)
    (output / "builders.json").write_text(json.dumps(builders, indent=2) + "\n")
    summary = dict(phrase_words=len(phrases), typed_exclusions=len(typed),
                   frozen_files_unchanged=len(frozen),
                   remaining_old_tokens=dict(collections.Counter(h["role"] for h in hits)),
                   remaining_token_purposes=dict(collections.Counter(h["purpose"] for h in hits)),
                   remaining_builders=builders,
                   frozen_sha256={p: hashlib.sha256((ROOT / p).read_bytes()).hexdigest() for p in frozen})
    (output / "reconciliation.json").write_text(json.dumps(summary, indent=2) + "\n")
    probe = output / "migration.mojo"
    write_probe(phrases, typed, probe)
    if args.run:
        with (output / "migration.log").open("w") as stream:
            binary = output / "migration"
            subprocess.run(["pixi", "run", "mojo", "build", "-O1", "-j2", "--fp-mode", "contract=off", "-I", "src",
                            "-I", "python", str(probe), "-o", str(binary)], cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT, check=True)
            subprocess.run([str(binary)], cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT, check=True)
    print(f"PASS exact 121-word set, discovery, stable registries, {len(frozen)} frozen files; artifacts: {output}")


if __name__ == "__main__":
    main()
