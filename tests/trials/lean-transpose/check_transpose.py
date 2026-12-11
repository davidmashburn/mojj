"""Check the exact model, actual .mojj phrase, and native boundaries.

Run from the repository root with `pixi run python3 <this file> --record`.
Uses only Python's standard library and the already installed Lean pin.
"""
from __future__ import annotations

import argparse
import ast
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
TRIAL = ROOT / "tests/trials/primitive-basis/transpose.mojj"
MODEL = HERE / "Transpose.lean"
PIN = (HERE / "lean-toolchain").read_text().strip()
LEAN = ["elan", "run", PIN, "lean"]  # No --install: never download a toolchain.
CLAIMS = tuple("TransposeTrial." + name for name in (
    "swapped_shape", "trailing_width", "output_size", "shape_atom_count",
    "gathered_length", "zero_height", "zero_width", "positive_extents",
    "row_major_bound", "split_flat", "split_coordinate", "coordinate_transpose",
    "flat_transpose", "runtime_offset_if_exact", "representable_offsets",
))
ALLOWED_AXIOMS = {"propext", "Quot.sound", "Classical.choice"}

# Fail-closed source/model mapping. Changing operand order, any stage, or any
# display requires reviewing this mapping rather than silently checking a clone.
PREAMBLE = "swappedShape is reverse of shape"
PIPELINE = (
    "outShape is swappedShape source",
    "outWidth is tail outShape",
    "sites is iota times insert outShape",
    "outRow is floor sites divide outWidth",
    "outCol is outWidth residue sites",
    "srcWidth is tail shape source",
    "colPart is outCol times srcWidth",
    "sourceFlat is colPart plus outRow",
    "derived is outShape reshape sourceFlat gather ravel source",
)
SOURCES = (
    "source is 2 3 reshape 1 2 3 4 5 6",
    "source is 2 0 reshape 0",
    "source is 0 2 reshape 0",
)
DISPLAYS = ("derived", "|: source", "numpy_transpose source")
PROBES = ("outRow", "outCol", "sourceFlat", "shape derived", "ravel derived",
          "shape |: source", "ravel |: source",
          "shape numpy_transpose source", "ravel numpy_transpose source")


def run(command: list[str], *, cwd: Path = ROOT) -> str:
    with subprocess.Popen(command, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          text=True, start_new_session=True) as process:
        try:
            stdout, stderr = process.communicate(timeout=240)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            process.communicate()
            raise
        if process.returncode:
            raise ValueError(f"Command {command!r} exited {process.returncode}:\n{stdout}{stderr}")
        if stderr.strip():
            raise ValueError(f"Unexpected stderr from {command!r}:\n{stderr}")
        return stdout


def check_axioms(report: str, names: tuple[str, ...] = CLAIMS) -> dict[str, list[str]]:
    found: dict[str, list[str]] = {}
    for line in report.splitlines():
        match = re.fullmatch(r"'([\w.]+)' (?:does not depend on any axioms|depends on axioms: \[(.*)\])", line)
        if not match or match[1] not in names or match[1] in found:
            raise ValueError(f"Unexpected Lean report/diagnostic: {line}")
        axioms = match[2].split(", ") if match[2] else []
        if not set(axioms) <= ALLOWED_AXIOMS:
            raise ValueError(f"Unproved or unexpected axioms: {line}")
        found[match[1]] = axioms
    if set(found) != set(names):
        raise ValueError("Missing theorem axiom reports")
    return found


def normalized_lines(text: str) -> list[str]:
    return [" ".join(line.split()) for line in text.splitlines()
            if line.strip() and not line.lstrip().startswith("#")]


def check_correspondence(text: str) -> list[str]:
    lines = normalized_lines(text)
    expected = [PREAMBLE]
    for index, source in enumerate(SOURCES):
        expected.extend((source, *PIPELINE, *DISPLAYS[:3 if index == 0 else 2]))
    if lines != expected:
        raise ValueError("transpose.mojj no longer matches the reviewed rank-two model mapping")
    # Return the REAL source's stages; instrument these rather than PIPELINE.
    return lines[2:2 + len(PIPELINE)]


def check_displays(stdout: str, expected: list[tuple[list[int] | None, list[int]]]) -> None:
    lines = stdout.splitlines()
    if len(lines) != len(expected):
        raise ValueError(f"Expected {len(expected)} displays, received {len(lines)}")
    for index, (line, wanted) in enumerate(zip(lines, expected)):
        match = re.fullmatch(r"(?:shape (\[[^\]]*\]) )?(\[[^\]]*\])", line)
        if not match:
            raise ValueError(f"Unexpected display {index}: {line}")
        dims = ast.literal_eval(match[1]) if match[1] else None
        values = ast.literal_eval(match[2])
        if any(type(value) is not int for value in (dims or []) + values):
            raise ValueError(f"Noninteger display {index}: {line}")
        if (dims, values) != wanted:
            raise ValueError(f"Display {index}: got {(dims, values)!r}, expected {wanted!r}")


def rejected(action, label: str) -> None:
    try:
        action()
    except ValueError:
        print(f"PASS reject: {label}", flush=True)
        return
    raise ValueError(f"Negative control accepted: {label}")


def session_driver(text: str) -> str:
    # The CLI uses this exact expansion before assign_phrase/evaluate. This
    # bounded driver supports this trial's one verb alias, not a new .mojj CLI.
    sys.path.insert(0, str(ROOT / "bin"))
    try:
        from mojj_prompt import expand_verbs
    finally:
        sys.path.pop(0)
    lines = normalized_lines(text)
    if lines[0] != PREAMBLE:
        raise ValueError("Expected the reviewed shape verb")
    aliases = {"swappedShape": lines[0].split(" is ", 1)[1]}
    body = ["    var env = Session()",
            f"    assert_true(assign_phrase[{json.dumps(aliases['swappedShape'])}](env, \"swappedShape\"))"]
    for line in lines[1:]:
        if " is " in line:
            name, phrase = line.split(" is ", 1)
            if not name.isidentifier():
                raise ValueError("Invalid binding in bounded session driver")
            phrase = expand_verbs(phrase, aliases)
            body.append(f"    assert_true(not assign_phrase[{json.dumps(phrase)}](env, {json.dumps(name)}))")
        else:
            phrase = expand_verbs(line, aliases)
            body.append(f"    display(evaluate[{json.dumps(phrase)}](env))")
    return ("from std.testing import assert_true\n"
            "from mojj._session import Session, assign_phrase, evaluate, display\n\n"
            "def main() raises:\n" + "\n".join(body) + "\n")


def run_phrase(directory: Path, name: str, text: str) -> tuple[str, str]:
    driver = session_driver(text)
    path = directory / (name + ".mojo")
    path.write_text(driver)
    output = run(["mojo", "run", "--fp-mode", "contract=off", "-I", "src", str(path)])
    return output, driver


def negative_proof(directory: Path, law: str, label: str) -> str:
    # Compile a known-good copy before this call, so missing imports or a bad
    # environment cannot masquerade as rejection of the deliberately false law.
    path = directory / "Reject.lean"
    path.write_text(MODEL.read_text() + "\nexample : " + law + " := by decide\n")
    result = subprocess.run(LEAN + [str(path)], cwd=HERE, capture_output=True,
                            text=True, timeout=60)
    if result.returncode == 0 or "decide" not in result.stdout or "false" not in result.stdout:
        raise ValueError(f"False-law control failed unexpectedly: {result.stdout}{result.stderr}")
    print(f"PASS reject: {label}", flush=True)
    return result.stdout.replace(str(path), path.name)


def source_hashes() -> dict[str, str]:
    # All source files used by native compilation, the CLI, and this checker.
    paths = {TRIAL, MODEL, HERE / "lean-toolchain", HERE / "native_checks.mojo",
             Path(__file__).resolve(), ROOT / "pixi.toml", ROOT / "pixi.lock", ROOT / "bin/mojj"}
    paths.update((ROOT / "src/mojj").glob("*.mojo"))
    paths.update((ROOT / "bin").glob("*.py"))
    return {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest()
            for path in sorted(paths)}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--record", action="store_true", help="retain successful evidence in checked/")
    args = parser.parse_args()
    before = source_hashes()
    source_text = TRIAL.read_text()
    stages = check_correspondence(source_text)
    print("PASS source/model mapping: all three blocks of the real transpose.mojj", flush=True)

    version = run(LEAN + ["--version"], cwd=HERE).strip()
    if not version.startswith("Lean (version " + PIN.rsplit(":v", 1)[1] + ","):
        raise ValueError(f"Unexpected Lean version: {version}")
    lean_output = run(LEAN + [MODEL.name], cwd=HERE)
    axioms = check_axioms(lean_output)
    print(f"PASS Lean: {len(axioms)} laws, complete axiom reports", flush=True)

    # Check that mapping and report validation actually reject common drift.
    mutations = (
        ("outWidth residue sites", "sites residue outWidth", "residue operand order"),
        ("tail shape source", "tail outShape", "source width"),
        ("floor sites divide outWidth", "floor sites divide srcWidth", "quotient divisor"),
        (PREAMBLE, "swappedShape is shape", "missing shape reversal"),
    )
    for old, new, label in mutations:
        if old not in source_text:
            raise ValueError(f"Negative-control target absent: {label}")
        rejected(lambda old=old, new=new: check_correspondence(source_text.replace(old, new, 1)), label)
    rejected(lambda: check_axioms(lean_output.replace("[propext]", "[sorryAx]", 1)), "unfinished proof report")
    rejected(lambda: check_axioms("\n".join(lean_output.splitlines()[1:])), "missing axiom report")

    with tempfile.TemporaryDirectory(prefix="mojj-lean-transpose-") as scratch:
        directory = Path(scratch)
        negatives = {
            "wrong_multiplier": negative_proof(directory, "TransposeTrial.sourceFlat 2 3 1 = 2", "wrong source stride"),
            "wrong_empty_shape": negative_proof(directory, "TransposeTrial.outShape 0 2 = [0, 2]", "wrong empty shape"),
        }
        # Original authored fixtures, with every displayed value AND shape
        # compared to an independent coordinate oracle.
        actual_output, actual_driver = run_phrase(directory, "actual", source_text)
        expected_actual = [([3, 2], [1, 4, 2, 5, 3, 6])] * 3
        expected_actual += [([0, 2], [])] * 2 + [([2, 0], [])] * 2
        check_displays(actual_output, expected_actual)
        print("PASS actual transpose.mojj: seven displays, values and empty shapes", flush=True)

        # Instrument the validated source, including quotient/remainder and
        # source offsets, through the real parser/evaluator for 25 layouts.
        fixtures = [PREAMBLE]
        expected: list[tuple[list[int] | None, list[int]]] = []
        for h in range(5):
            for w in range(5):
                fixtures.extend((f"source is {h} {w} reshape iota {h * w}", *stages, *PROBES))
                coords = [(r, c) for r in range(w) for c in range(h)]
                offsets = [c * w + r for r, c in coords]
                expected.extend((
                    (None, [r for r, _ in coords]), (None, [c for _, c in coords]),
                    (None, offsets), (None, [w, h]), (None, offsets),
                    (None, [w, h]), (None, offsets), (None, [w, h]), (None, offsets),
                ))
        instrumented = "\n".join(fixtures) + "\n"
        instrumented_output, instrumented_driver = run_phrase(directory, "instrumented", instrumented)
        check_displays(instrumented_output, expected)
        print("PASS instrumented source: 25 layouts, 225 intermediate/result displays", flush=True)

        native_output = run(["mojo", "run", "--fp-mode", "contract=off", "-I", "src",
                             str(HERE / "native_checks.mojo")])
        print(native_output, end="", flush=True)
        if source_hashes() != before:
            raise ValueError("Sources changed during checking; rerun before retaining evidence")
        if args.record:
            destination = HERE / "checked"
            destination.mkdir(exist_ok=True)
            artifacts = {
                "lean-check.txt": lean_output,
                "actual-trial.txt": actual_output,
                "actual-driver.mojo": actual_driver,
                "instrumented.mojj": instrumented,
                "instrumented-driver.mojo": instrumented_driver,
                "instrumented-output.txt": instrumented_output,
                "native-check.txt": native_output,
            }
            for name, content in artifacts.items():
                (destination / name).write_text(content)
            report = {
                "checked_at_utc": datetime.now(timezone.utc).isoformat(),
                "git_head": run(["git", "rev-parse", "HEAD"]).strip(),
                "lean": version, "pin": PIN, "mojo": run(["mojo", "--version"]).strip(),
                "source_sha256": before, "axioms": axioms,
                "source_blocks": 3, "original_displays": 7,
                "instrumented_layouts": 25, "instrumented_displays": 225,
                "native_typed_shape_cases": 243, "negative_controls": 8,
                "execution": "Compiled mojj._session driver, using the CLI's expand_verbs; REPL transport not verified",
                "false_law_diagnostics": negatives,
                "scope": "Exact Nat model; runtime correspondence is conditional on exact row/column arithmetic. Native probes demonstrate two counterexamples.",
            }
            (destination / "results.json").write_text(json.dumps(report, indent=2) + "\n")
            print("Recorded successful evidence in tests/trials/lean-transpose/checked/", flush=True)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.TimeoutExpired) as error:
        sys.exit(str(error))
