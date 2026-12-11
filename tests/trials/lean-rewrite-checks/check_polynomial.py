"""Check actual Mojj extractor artifacts with Lean; no third-party Python deps."""
from __future__ import annotations

import argparse
from copy import deepcopy
from datetime import datetime, timezone
from enum import Enum
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
MODEL = HERE / "PolynomialModel.lean"
EXPORTER = HERE / "export_polynomial.mojo"
ALLOWED_AXIOMS = {"propext", "Quot.sound", "Classical.choice"}
INT_MIN, INT_MAX = -(1 << 63), (1 << 63) - 1
MAX_NODES, MAX_DEPTH = 512, 32


class Kind(Enum):
    VARIABLE = "variable"
    INTEGER = "integer"
    ADD = "add"
    SUBTRACT = "subtract"
    MULTIPLY = "multiply"
    SQUARE = "square"


# Independent mapping fixtures. These are not constructed from extractor output.
X = (Kind.VARIABLE, "x")
ONE = (Kind.INTEGER, 1)
PLUS_ONE = (Kind.ADD, X, ONE)
FIXTURES = (
    ("((x + 1) * (x + 1)) - (x * x)", "x",
     (Kind.SUBTRACT, (Kind.MULTIPLY, PLUS_ONE, PLUS_ONE), (Kind.MULTIPLY, X, X)), [1, 2]),
    ("7 - (3 * x)", "x", (Kind.SUBTRACT, (Kind.INTEGER, 7), (Kind.MULTIPLY, (Kind.INTEGER, 3), X)), [7, -3]),
    ("x - 7", "x", (Kind.SUBTRACT, X, (Kind.INTEGER, 7)), [-7, 1]),
    ("7 - x", "x", (Kind.SUBTRACT, (Kind.INTEGER, 7), X), [7, -1]),
    ("square (x + 1)", "x", (Kind.SQUARE, PLUS_ONE), [1, 2, 1]),
    ("3 + ((2 * x) + (5 * (x * x)))", "x",
     (Kind.ADD, (Kind.INTEGER, 3), (Kind.ADD, (Kind.MULTIPLY, (Kind.INTEGER, 2), X),
      (Kind.MULTIPLY, (Kind.INTEGER, 5), (Kind.MULTIPLY, X, X)))), [3, 2, 5]),
    ("x - x", "x", (Kind.SUBTRACT, X, X), [0]),
    ("0", "x", (Kind.INTEGER, 0), [0]),
    ("_7", "x", (Kind.INTEGER, -7), [-7]),
    ("z + 1", "z", (Kind.ADD, (Kind.VARIABLE, "z"), ONE), [1, 1]),
)


def run(command: list[str], *, cwd: Path = HERE) -> subprocess.CompletedProcess[str]:
    return subprocess.run(command, cwd=cwd, capture_output=True, text=True, timeout=180)


def require_success(result: subprocess.CompletedProcess[str]) -> str:
    if result.returncode or result.stderr.strip():
        raise ValueError(f"Command {result.args!r}: exit {result.returncode}\n{result.stdout}{result.stderr}")
    return result.stdout


def unique_object(pairs: list[tuple[str, object]]) -> dict:
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"Duplicate artifact field: {key}")
        result[key] = value
    return result


def exact_keys(value: object, keys: set[str]) -> None:
    if type(value) is not dict or set(value) != keys:
        raise ValueError(f"Expected exactly fields {sorted(keys)}")


def integer(value: object, low: int = INT_MIN, high: int = INT_MAX) -> int:
    if type(value) is not int or not low <= value <= high:
        raise ValueError("Expected a bounded integer (not bool or float)")
    return value


def decode(artifact: object) -> tuple[tuple, str]:
    exact_keys(artifact, {"source", "variable", "tree", "coefficients"})
    source, variable = artifact["source"], artifact["variable"]
    if type(source) is not str or not source or len(source) > 4096:
        raise ValueError("Invalid source phrase")
    if type(variable) is not str or not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*", variable):
        raise ValueError("Invalid variable identity")
    coefficients = artifact["coefficients"]
    if type(coefficients) is not list or not 1 <= len(coefficients) <= 65:
        raise ValueError("Expected a nonempty bounded coefficient vector")
    for c in coefficients:
        integer(c)
    if len(coefficients) > 1 and coefficients[-1] == 0:
        raise ValueError("Noncanonical coefficient vector")
    remaining = MAX_NODES

    def node(value: object, depth: int = 0) -> tuple[tuple, str]:
        nonlocal remaining
        remaining -= 1
        if remaining < 0 or depth > MAX_DEPTH or type(value) is not dict:
            raise ValueError("Malformed or excessive tree")
        try:
            kind = Kind(value.get("kind"))
        except (ValueError, TypeError) as exc:
            raise ValueError("Unknown tree node") from exc
        fields = {"position", "kind"}
        integer(value.get("position"), 0, len(source.encode()) - 1)
        if kind is Kind.VARIABLE:
            exact_keys(value, fields | {"name"})
            if value["name"] != variable:
                raise ValueError("Additional or mismatched variable")
            return (kind, variable), "Tree.variable"
        if kind is Kind.INTEGER:
            exact_keys(value, fields | {"value"})
            n = integer(value["value"])
            return (kind, n), f"(Tree.integer ({n}))"
        if kind is Kind.SQUARE:
            exact_keys(value, fields | {"argument"})
            shape, expr = node(value["argument"], depth + 1)
            return (kind, shape), f"(Tree.square {expr})"
        exact_keys(value, fields | {"left", "right"})
        left, left_expr = node(value["left"], depth + 1)
        right, right_expr = node(value["right"], depth + 1)
        return (kind, left, right), f"(Tree.{kind.value} {left_expr} {right_expr})"

    return node(artifact["tree"])


def theorem(artifact: object, name: str) -> str:
    _, tree = decode(artifact)
    coefficients = json.dumps(artifact["coefficients"])
    return f"""
def {name}_tree : Tree := {tree}
def {name}_coefficients : List Int := {coefficients}
theorem {name} (x : Int) :
    evalTree x {name}_tree = evalCoefficients x {name}_coefficients := by
  simp [{name}_tree, {name}_coefficients, evalTree, evalCoefficients] <;> grind
#print axioms {name}
"""


def check_axioms(stdout: str, names: list[str]) -> None:
    found: set[str] = set()
    for line in stdout.splitlines():
        match = re.fullmatch(r"'(\w+)' (does not depend on any axioms|depends on axioms: \[(.*)\])", line)
        if not match or match[1] not in names or match[1] in found:
            raise ValueError(f"Unexpected Lean report or diagnostic: {line}")
        found.add(match[1])
        axioms = set(match[3].split(", ")) if match[3] else set()
        if not axioms <= ALLOWED_AXIOMS:
            raise ValueError(f"Unproved or unexpected axioms: {line}")
    if found != set(names):
        raise ValueError("Missing theorem axiom report")


def lean_check(directory: Path, text: str, names: list[str]) -> str:
    path = directory / "Check.lean"
    path.write_text(text)
    stdout = require_success(run(["lean", str(path)]))
    check_axioms(stdout, names)
    return stdout


def rejected(action, label: str) -> None:
    try:
        action()
    except ValueError:
        print(f"PASS reject: {label}", flush=True)
        return
    raise ValueError(f"Negative control was accepted: {label}")


def reject_equation(directory: Path, text: str, label: str) -> str:
    path = directory / "Reject.lean"
    path.write_text(text)
    result = run(["lean", str(path)])
    # A syntax/import/tool failure is not evidence of rejecting a false law.
    if result.returncode == 0 or not any(message in result.stdout for message in ("`grind` failed", "unsolved goals")):
        raise ValueError(f"Expected a failed proof for {label}:\n{result.stdout}{result.stderr}")
    print(f"PASS reject: {label}", flush=True)
    return result.stdout.replace(str(path), path.name)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--record", type=Path, help="retain successful artifacts, theorem, and checker report")
    args = parser.parse_args()
    version = require_success(run(["lean", "--version"])).strip()
    pin = (HERE / "lean-toolchain").read_text().strip().split(":v")[1]
    if not version.startswith(f"Lean (version {pin},"):
        raise ValueError(f"Unexpected Lean toolchain: {version}")
    source_paths = (
        MODEL, EXPORTER, HERE / "check_polynomial.py", HERE / "lean-toolchain",
        ROOT / "src/mojj/_syntax.mojo", ROOT / "src/mojj/polynomial.mojo",
        ROOT / "pixi.toml", ROOT / "pixi.lock",
    )
    hashes = {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest() for p in source_paths}
    print(version, flush=True)
    with tempfile.TemporaryDirectory(prefix="mojj-polynomial-proof-") as scratch:
        directory = Path(scratch)
        cases = directory / "cases.tsv"
        cases.write_text("".join(f"{source}\t{variable}\n" for source, variable, *_ in FIXTURES))
        emitted = require_success(run([
            "pixi", "run", "mojo", "run", "--fp-mode", "contract=off", "-I", "src",
            str(EXPORTER), str(cases),
        ], cwd=ROOT))
        artifacts = [json.loads(line, object_pairs_hook=unique_object) for line in emitted.splitlines()]
        if len(artifacts) != len(FIXTURES):
            raise ValueError("Exporter did not return exactly the requested fixtures")
        for artifact, (source, variable, expected_tree, expected_coefficients) in zip(artifacts, FIXTURES):
            shape, _ = decode(artifact)
            if (artifact["source"], artifact["variable"], shape, artifact["coefficients"]) != (
                source, variable, expected_tree, expected_coefficients,
            ):
                raise ValueError(f"Exporter disagrees with independent mapping fixture: {source}")
        model = MODEL.read_text() + "\nopen PolynomialPilot\n"
        names = [f"fixture{i}" for i in range(len(artifacts))]
        checked = model + "".join(theorem(a, n) for a, n in zip(artifacts, names))
        report = lean_check(directory, checked, names)
        print(f"PASS: {len(artifacts)} actual Mojj tree/coefficient pairs, independently mapped and proved for every Int", flush=True)

        bad = deepcopy(artifacts[0])
        bad["coefficients"] = [1, 3]
        coefficient_failure = reject_equation(directory, model + theorem(bad, "wrongCoefficients"), "[1, 3] in place of [1, 2]")
        bad_order = deepcopy(artifacts[1])
        tree = bad_order["tree"]
        tree["left"], tree["right"] = tree["right"], tree["left"]
        order_failure = reject_equation(directory, model + theorem(bad_order, "swappedSubtraction"), "swapped subtraction operands")
        for label, field, replacement in (
            ("unknown node", "tree", {"kind": "divide"}),
            ("missing operand", "tree", {"kind": Kind.ADD.value, "position": 0}),
            ("empty coefficients", "coefficients", []),
            ("boolean coefficient", "coefficients", [True]),
            ("noninteger coefficient", "coefficients", [1.5]),
        ):
            malformed = deepcopy(artifacts[0])
            malformed[field] = replacement
            rejected(lambda: decode(malformed), label)
        mismatched = deepcopy(artifacts[-1])
        mismatched["variable"] = "x"
        rejected(lambda: decode(mismatched), "mismatched variable identity")
        rejected(lambda: json.loads('{"tree":0,"tree":1}', object_pairs_hook=unique_object), "duplicate artifact field")
        hole = model + "\ntheorem unfinished : True := by sorry\n#print axioms unfinished\n"
        hole_path = directory / "Unfinished.lean"
        hole_path.write_text(hole)
        hole_result = run(["lean", str(hole_path)])
        hole_report = "\n".join(line for line in hole_result.stdout.splitlines() if line.startswith("'unfinished'"))
        if hole_result.returncode or "sorryAx" not in hole_report:
            raise ValueError("Did not observe Lean accepting the unfinished control with sorryAx")
        rejected(lambda: check_axioms(hole_report, ["unfinished"]), "unfinished proof / sorryAx")
        current_hashes = {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest() for p in source_paths}
        if current_hashes != hashes:
            raise ValueError("Relevant sources changed during verification; rerun against a stable snapshot")
        if args.record:
            args.record.mkdir(parents=True, exist_ok=True)
            (args.record / "artifacts.jsonl").write_text(emitted)
            (args.record / "Checked.lean").write_text(checked)
            (args.record / "results.json").write_text(json.dumps({
                "checked_at_utc": datetime.now(timezone.utc).isoformat(),
                "mojo": require_success(run(["pixi", "run", "mojo", "--version"], cwd=ROOT)).strip(),
                "lean": version, "axiom_report": report.splitlines(), "positive_pairs": len(artifacts),
                "negative_controls": 10, "source_sha256": hashes,
                "artifact_sha256": hashlib.sha256(emitted.encode()).hexdigest(),
                "theorem_sha256": hashlib.sha256(checked.encode()).hexdigest(),
                "coefficient_rejection": coefficient_failure.splitlines(),
                "operand_order_rejection": order_failure.splitlines(),
                "unfinished_control_axioms": hole_report,
                "mojj_head": require_success(run(["git", "rev-parse", "HEAD"], cwd=ROOT)).strip(),
            }, indent=2) + "\n")
            print(f"Recorded artifacts, theorem, and report in {args.record}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.TimeoutExpired) as exc:
        sys.exit(f"FAIL: {exc}")
