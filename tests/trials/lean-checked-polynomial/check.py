"""Check one exported polynomial's checked-Int64 obligation (stdlib only)."""
from __future__ import annotations

import argparse
from dataclasses import dataclass
from datetime import datetime, timezone
from enum import Enum
import hashlib
import importlib.util
import json
import math
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
PILOT = HERE.parent / "lean-rewrite-checks"
# Reuse the reviewed exporter, schema decoder, mapping fixture, and Int model.
spec = importlib.util.spec_from_file_location("polynomial_pilot", PILOT / "check_polynomial.py")
pilot = importlib.util.module_from_spec(spec)
assert spec.loader is not None
spec.loader.exec_module(pilot)
PIN = (HERE / "lean-toolchain").read_text().strip()
LEAN = ["elan", "run", PIN, "lean"]  # No --install; only the installed pin.
INT_MIN, INT_MAX = -(1 << 63), (1 << 63) - 1
CLAIMS = tuple("CheckedPolynomialTrial." + name for name in (
    "integer_identity", "square_fits_iff", "source_bounds_iff", "source_success_iff",
    "horner_success_iff", "source_domain_machine_input", "source_domain_horner_domain",
    "successful_agreement_iff", "guarded_eq_source", "guard_preserves_failures",
    "endpoints", "unconditional_replacement_changes_success", "extrema_and_order",
))
PAIR_CLAIMS = ("checked_bind_assoc", "checked_ok_bind", "checked_bind_ok", "exported_integer_equation", "exported_tree_correspondence",
               "exported_coefficients_order", "exported_horner_correspondence",
               "exported_success_iff", "exported_guarded_equivalence")
ALLOWED_AXIOMS = {"propext", "Classical.choice", "Quot.sound"}


class Operation(Enum):
    ADD = "addition"
    SUBTRACT = "subtraction"
    MULTIPLY = "multiplication"


class PathKind(Enum):
    SOURCE = "source"
    HORNER = "horner"
    SIMPLIFIED = "simplified"
    GUARDED = "guarded"
    PLUS_ONE = "plus_one"
    LEFT_PRODUCT = "left_product"
    RIGHT_PRODUCT = "right_product"


@dataclass
class Overflow(Exception):
    operation: Operation
    path: str
    value: int


def fits(n: int) -> bool:
    return INT_MIN <= n <= INT_MAX


def checked(n: int, operation: Operation, path: str, trace: list[dict]) -> int:
    trace.append({"path": path, "operation": operation.value, "exact_value": n, "fits": fits(n)})
    if not fits(n):
        raise Overflow(operation, path, n)
    return n


def eval_tree(node: dict, x: int, trace: list[dict], path: str = "root") -> int:
    kind = pilot.Kind(node["kind"])
    if kind is pilot.Kind.VARIABLE:
        return x
    if kind is pilot.Kind.INTEGER:
        return node["value"]
    if kind is pilot.Kind.SQUARE:
        value = eval_tree(node["argument"], x, trace, path + ".argument")
        return checked(value * value, Operation.MULTIPLY, path, trace)
    left = eval_tree(node["left"], x, trace, path + ".left")
    right = eval_tree(node["right"], x, trace, path + ".right")
    if kind is pilot.Kind.ADD:
        return checked(left + right, Operation.ADD, path, trace)
    if kind is pilot.Kind.SUBTRACT:
        return checked(left - right, Operation.SUBTRACT, path, trace)
    if kind is pilot.Kind.MULTIPLY:
        return checked(left * right, Operation.MULTIPLY, path, trace)
    raise ValueError("Unsupported validated tree")


def run(command: list[str], *, cwd: Path = ROOT, allow_failure: bool = False) -> subprocess.CompletedProcess[str]:
    with subprocess.Popen(command, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          text=True, start_new_session=True) as process:
        try:
            stdout, stderr = process.communicate(timeout=180)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            process.communicate()
            raise
        result = subprocess.CompletedProcess(command, process.returncode, stdout, stderr)
    if not allow_failure and (result.returncode or result.stderr.strip()):
        raise ValueError(f"Command {command!r}: exit {result.returncode}\n{result.stdout}{result.stderr}")
    return result


def audit_axioms(report: str, names: tuple[str, ...]) -> dict[str, list[str]]:
    found = {}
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


def audit_source(text: str) -> None:
    code = re.sub(r"/-.*?-/|--[^\n]*", "", text, flags=re.S)
    if re.search(r"\b(sorry|admit|axiom|opaque|unsafe|native_decide)\b", code):
        raise ValueError("Unfinished proof, declaration, or unchecked proof mechanism")


def require_rejection(action, label: str) -> None:
    try:
        action()
    except ValueError:
        return
    raise ValueError(f"Negative control accepted: {label}")


def phrase_constants() -> tuple[str, str, int, int]:
    text = (HERE / "phrases.mojo").read_text()
    strings = dict(re.findall(r'^comptime (SOURCE|SIMPLIFIED) = "([^"\n]*)"$', text, re.M))
    limits = dict(re.findall(r"^comptime (SOURCE_LOW|SOURCE_HIGH) = (-?\d+)$", text, re.M))
    if set(strings) != {"SOURCE", "SIMPLIFIED"} or set(limits) != {"SOURCE_LOW", "SOURCE_HIGH"}:
        raise ValueError("Unexpected native fixture constants")
    return strings["SOURCE"], strings["SIMPLIFIED"], int(limits["SOURCE_LOW"]), int(limits["SOURCE_HIGH"])


def make_pair_proof(artifact: dict) -> str:
    _, tree = pilot.decode(artifact)
    coefficients = artifact["coefficients"]
    leading, *descending = reversed(coefficients)
    return (PILOT / "PolynomialModel.lean").read_text() + "\n" + (
        HERE / "CheckedPolynomial.lean").read_text().removeprefix("import Std\n") + "\n" + (
        HERE / "correspondence.inc").read_text() + f"""
def exportedTree : Tree := {tree}
def exportedCoefficients : List Int := {json.dumps(coefficients)}
def exportedLeading : Int := {leading}
def exportedTail : List Int := {json.dumps(descending)}

theorem exported_integer_equation (x : Int) :
    evalTree x exportedTree = evalCoefficients x exportedCoefficients := by
  simp [exportedTree, exportedCoefficients, evalTree, evalCoefficients] <;> grind
#print axioms exported_integer_equation

theorem exported_tree_correspondence (x : Int) :
    evalCheckedTree x exportedTree = source x := by
  simp only [exportedTree, evalCheckedTree, source, bind, checked_ok_bind, checked_bind_assoc]
#print axioms exported_tree_correspondence

theorem exported_coefficients_order :
    exportedLeading :: exportedTail = exportedCoefficients.reverse := by decide
#print axioms exported_coefficients_order

theorem exported_horner_correspondence (x : Int) :
    evalCheckedHorner x exportedLeading exportedTail = horner x := by
  simp only [exportedLeading, exportedTail, evalCheckedHorner, horner, bind, checked_bind_ok]
#print axioms exported_horner_correspondence

theorem exported_success_iff (x v : Int) :
    evalCheckedTree x exportedTree = .ok v ↔ SourceDomain x ∧ v = 2 * x + 1 := by
  rw [exported_tree_correspondence, source_success_iff]
#print axioms exported_success_iff

theorem exported_guarded_equivalence (x : Int) :
    (if SourceDomain x then evalCheckedHorner x exportedLeading exportedTail
     else evalCheckedTree x exportedTree) = evalCheckedTree x exportedTree := by
  simp only [exported_tree_correspondence, exported_horner_correspondence]
  exact guarded_eq_source x
#print axioms exported_guarded_equivalence
"""


def oracle(artifact: dict, coefficients: list[int], x: int, kind: PathKind,
           low: int, high: int) -> tuple[str, list[dict]]:
    trace: list[dict] = []
    is_horner = kind is PathKind.HORNER or (kind is PathKind.GUARDED and low <= x <= high)
    try:
        if is_horner:
            value = coefficients[-1]
            for degree in range(len(coefficients) - 2, -1, -1):
                product = checked(value * x, Operation.MULTIPLY, f"degree{degree}.multiply", trace)
                value = checked(product + coefficients[degree], Operation.ADD, f"degree{degree}.add", trace)
        elif kind is PathKind.SIMPLIFIED:
            product = checked(2 * x, Operation.MULTIPLY, "root.left", trace)
            value = checked(product + 1, Operation.ADD, "root", trace)
        else:
            tree = artifact["tree"]
            if kind is PathKind.PLUS_ONE:
                tree = tree["left"]["left"]
            elif kind is PathKind.LEFT_PRODUCT:
                tree = tree["left"]
            elif kind is PathKind.RIGHT_PRODUCT:
                tree = tree["right"]
            value = eval_tree(tree, x, trace)
        return f"ok:{value}", trace
    except Overflow as error:
        context = "polynomial integer Horner" if is_horner else error.operation.value
        return f"error:Int overflow in {context}", trace


def source_hashes() -> dict[str, str]:
    paths = [HERE / name for name in ("check.py", "CheckedPolynomial.lean", "correspondence.inc",
             "phrases.mojo", "native_checks.mojo", "lean-toolchain")]
    paths += [PILOT / name for name in ("PolynomialModel.lean", "export_polynomial.mojo", "check_polynomial.py")]
    paths += [ROOT / "pixi.toml", ROOT / "pixi.lock"]
    paths += sorted((ROOT / "src/mojj").rglob("*.mojo"))
    paths += [HERE.parent / "polynomial/test_polynomial.mojo", HERE.parent / "polynomial/cases.mojo"]
    return {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest() for p in paths}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--record", action="store_true", help="retain successful evidence under checked/")
    args = parser.parse_args()
    version = run(LEAN + ["--version"], cwd=HERE).stdout.strip()
    if not version.startswith(f"Lean (version {PIN.split(':v')[1]},"):
        raise ValueError(f"Unexpected Lean version: {version}")
    mojo_version = run(["pixi", "run", "mojo", "--version"]).stdout.strip()
    print(version, flush=True)
    print(mojo_version, flush=True)
    hashes = source_hashes()
    source, simplified, proposed_low, proposed_high = phrase_constants()
    expected_source, variable, expected_tree, expected_coefficients = pilot.FIXTURES[0]
    if source != expected_source or simplified != "(2 * x) + 1":
        raise ValueError("Native phrase no longer matches the independently reviewed fixture")
    # isqrt is independent of both the native guard constants and Lean's proof.
    radius = math.isqrt(INT_MAX)
    low, high = -radius, radius - 1
    if (proposed_low, proposed_high) != (low, high):
        raise ValueError("Proposed endpoints disagree with the independent isqrt calculation")
    if not radius * radius <= INT_MAX < (radius + 1) * (radius + 1):
        raise ValueError("Invalid square-root boundary")
    horner_low, horner_high = -(1 << 62), (1 << 62) - 1
    samples = set(range(-5, 6))
    for boundary in (low, high, horner_low, horner_high, INT_MIN + 1, INT_MAX - 1):
        samples.update(n for n in range(boundary - 2, boundary + 3) if fits(n))
    samples = sorted(samples)
    model = (HERE / "CheckedPolynomial.lean").read_text()
    audit_source(model)
    with tempfile.TemporaryDirectory(prefix="mojj-checked-polynomial-") as scratch:
        work = Path(scratch)
        fixture = work / "fixture.tsv"
        fixture.write_text(f"{source}\t{variable}\n")
        exported = run(["pixi", "run", "mojo", "run", "--fp-mode", "contract=off", "-I", "src",
                        str((PILOT / "export_polynomial.mojo").relative_to(ROOT)), str(fixture)]).stdout
        artifacts = [json.loads(line, object_pairs_hook=pilot.unique_object) for line in exported.splitlines()]
        if len(artifacts) != 1:
            raise ValueError("Expected exactly one exported pair")
        artifact = artifacts[0]
        shape, _ = pilot.decode(artifact)
        if (artifact["source"], artifact["variable"], shape, artifact["coefficients"]) != (
                source, variable, expected_tree, expected_coefficients):
            raise ValueError("Exporter disagrees with independently specified ordered tree/vector")
        pair_proof = make_pair_proof(artifact)
        audit_source(pair_proof)
        pair_path = work / "Checked.lean"
        pair_path.write_text(pair_proof)
        lean_output = run(LEAN + [str(pair_path)], cwd=HERE).stdout
        axioms = audit_axioms(lean_output, CLAIMS + PAIR_CLAIMS)
        print(f"PASS {len(axioms)} theorem axiom reports and actual exported pair", flush=True)

        # False specialization of the unrestricted replacement obligation. A
        # type/import error does not count: decide must establish it is false.
        false_proof = work / "Unrestricted.lean"
        false_proof.write_text(model + "\nopen CheckedPolynomialTrial\n" + """
-- An unconditional rewrite would require this equality too.
theorem unrestricted_at_adjacent : source 3037000499 = horner 3037000499 := by
  decide
""")
        false_result = run(LEAN + [str(false_proof)], cwd=HERE, allow_failure=True)
        if (not false_result.returncode or false_result.stderr.strip() or
                "Tactic `decide` proved that the proposition" not in false_result.stdout or
                "is false" not in false_result.stdout):
            raise ValueError(f"Expected a false-proposition rejection:\n{false_result.stdout}{false_result.stderr}")
        rejected_proof = false_result.stdout.replace(str(false_proof), false_proof.name)

        controls = {}
        for label, text, name, unexpected in (
            ("unfinished", "theorem unfinished : False := by sorry", "unfinished", "sorryAx"),
            ("custom_axiom", "axiom unproved : False\ntheorem counterfeit : False := unproved", "counterfeit", "unproved"),
        ):
            path = work / f"{name}.lean"
            path.write_text(f"import Std\n{text}\n#print axioms {name}\n")
            result = run(LEAN + [str(path)], cwd=HERE, allow_failure=True)
            report = "\n".join(line for line in result.stdout.splitlines() if line.startswith(f"'{name}'"))
            if result.returncode or result.stderr.strip() or unexpected not in report:
                raise ValueError(f"Did not observe expected axiom control: {label}")
            require_rejection(lambda: audit_axioms(report, (name,)), label)
            require_rejection(lambda: audit_source(text), f"source scan {label}")
            controls[label] = report
        require_rejection(lambda: audit_axioms("", CLAIMS), "missing report")
        print("PASS false-law, unfinished, custom-axiom, and missing-report controls", flush=True)

        inputs = work / "inputs.txt"
        inputs.write_text("".join(f"{x}\n" for x in samples))
        native_output = run(["pixi", "run", "mojo", "run", "--fp-mode", "contract=off", "-I", "src",
                             str((HERE / "native_checks.mojo").relative_to(ROOT)), str(inputs)]).stdout
        lines = native_output.splitlines()
        if len(lines) != len(samples) + 1 or lines[-1] != "PASS native checked polynomial paths":
            raise ValueError("Unexpected native report shape")
        columns = tuple(PathKind)
        oracle_rows = []
        for x, line in zip(samples, lines[:-1]):
            fields = line.split("\t")
            if len(fields) != len(columns) + 1 or fields[0] != str(x):
                raise ValueError(f"Malformed native row: {line}")
            expected = {kind: oracle(artifact, artifact["coefficients"], x, kind, low, high) for kind in columns}
            for kind, actual in zip(columns, fields[1:]):
                if actual != expected[kind][0]:
                    raise ValueError(f"Native/oracle mismatch at {x}, {kind.value}: {actual!r} != {expected[kind][0]!r}")
            source_ok = expected[PathKind.SOURCE][0].startswith("ok:")
            horner_ok = expected[PathKind.HORNER][0].startswith("ok:")
            if source_ok != (low <= x <= high) or horner_ok != (horner_low <= x <= horner_high):
                raise ValueError("Computed success domain disagrees with independent bounds")
            if expected[PathKind.SOURCE][0] != expected[PathKind.GUARDED][0]:
                raise ValueError("Guard fallback changed native values or diagnostics")
            oracle_rows.append({"x": x, "expected": {kind.value: result[0] for kind, result in expected.items()},
                                "source_trace": expected[PathKind.SOURCE][1]})
        print(f"PASS {len(samples)} Int64 inputs × {len(columns)} native paths/probes, including exact diagnostics", flush=True)

        regression = run(["pixi", "run", "mojo", "run", "--fp-mode", "contract=off", "-I", "src",
                          "tests/trials/polynomial/test_polynomial.mojo"], allow_failure=True)
        if regression.returncode or not regression.stdout.rstrip().endswith("PASS checked polynomial trial"):
            raise ValueError(f"Existing polynomial native checks failed:\n{regression.stdout}{regression.stderr}")
        # Existing compile-time paths emit known unreachable-code warnings. Keep
        # them in the evidence instead of hiding or treating them as proof output.
        warnings = regression.stderr
        if warnings.strip() and (warnings.count("warning: unreachable code") != 3 or "error:" in warnings):
            raise ValueError(f"Unexpected existing native diagnostics:\n{warnings}")
        print("PASS existing polynomial acceptance/overflow/diagnostic/rounding trial", flush=True)
        if source_hashes() != hashes:
            raise ValueError("Relevant source files changed during verification; rerun")
        report = {
            "checked_at_utc": datetime.now(timezone.utc).isoformat(),
            "mojj_head": run(["git", "rev-parse", "HEAD"]).stdout.strip(),
            "lean": version, "mojo": mojo_version, "lean_pin": PIN,
            "source": source, "coefficients": artifact["coefficients"],
            "source_interval": [low, high], "horner_interval": [horner_low, horner_high],
            "independent_math": {"isqrt_Int64_max": radius, "radius_squared": radius * radius,
                                 "next_squared": (radius + 1) * (radius + 1)},
            "native_inputs": len(samples), "native_paths_per_input": len(columns),
            "native_columns": [kind.value for kind in columns],
            "commands": [
                "pixi run python tests/trials/lean-checked-polynomial/check.py --record",
                "cd tests/trials/lean-checked-polynomial && lean CheckedPolynomial.lean",
                "cd tests/trials/lean-checked-polynomial && lean checked/Checked.lean",
                "pixi run mojo run --fp-mode contract=off -I src tests/trials/lean-rewrite-checks/export_polynomial.mojo tests/trials/lean-checked-polynomial/checked/fixture.tsv",
                "pixi run mojo run --fp-mode contract=off -I src tests/trials/lean-checked-polynomial/native_checks.mojo tests/trials/lean-checked-polynomial/checked/inputs.txt",
                "pixi run mojo run --fp-mode contract=off -I src tests/trials/polynomial/test_polynomial.mojo",
            ],
            "axioms": axioms, "rejection_controls": {"false_specialization": "decide proved false", **controls,
                                                         "missing_report": "rejected"},
            "source_sha256": hashes, "generated_proof_sha256": hashlib.sha256(pair_proof.encode()).hexdigest(),
            "artifact_sha256": hashlib.sha256(exported.encode()).hexdigest(),
            "skipped": ["full core/demo/package-smoke: trial-only changes", "Float64 proof", "performance"],
        }
        if args.record:
            record = HERE / "checked"
            record.mkdir(exist_ok=True)
            for name, text in {"Checked.lean": pair_proof, "artifact.jsonl": exported,
                               "fixture.tsv": fixture.read_text(), "inputs.txt": inputs.read_text(),
                               "lean-check.txt": lean_output, "native-check.tsv": native_output,
                               "unrestricted-rejection.txt": rejected_proof,
                               "polynomial-check.txt": regression.stdout + warnings.replace(str(ROOT) + "/", ""),
                               "oracle.json": json.dumps(oracle_rows, indent=2) + "\n",
                               "results.json": json.dumps(report, indent=2) + "\n"}.items():
                (record / name).write_text(text)
            print(f"Recorded evidence in {record.relative_to(ROOT)}", flush=True)
    print("PASS checked polynomial trial; scratch resources removed", flush=True)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.TimeoutExpired) as exc:
        sys.exit(f"FAIL: {exc}")
