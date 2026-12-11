"""Scoped, offline native + real CLI trial. Requires an existing NumPy 2.5.5.

No environment creation or dependency installation. Scratch stays below HERE
and is removed even on failure; result.json and verification.log are evidence.
"""
from __future__ import annotations

import argparse
import ast
from dataclasses import dataclass
from datetime import datetime, timezone
from enum import Enum
from fractions import Fraction
import json
import math
import hashlib
import os
from pathlib import Path
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile

import numpy as np


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]


class Kind(str, Enum):
    MATRIX = "matrix"
    INTERIOR = "interior"


@dataclass
class Case:
    name: str
    shape: tuple[int, ...]
    pattern: tuple[float, ...]
    kind: Kind = Kind.MATRIX

    def array(self):
        return np.resize(np.array(self.pattern, dtype=np.float64), self.shape)


CASES = [
    Case("recordings-2x3", (2, 3), (1., 2., 3., 10., 14., 18.)),
    Case("features-3x2", (3, 2), (2., 4., 10., 16., -8., -4.)),
    Case("square-trap", (2, 2), (1., 3., 10., 14.)),
    Case("one-recording", (1, 4), (1., 2., 3., 6.)),
    Case("one-sample", (3, 1), (2., 5., 11.)),
    Case("one-cell", (1, 1), (-0.,)),
    Case("zero-recordings", (0, 3), (0.,)),
    Case("zero-samples", (2, 0), (0.,)),
    Case("zero-both", (0, 0), (0.,)),
    Case("signed-zero", (2, 3), (-0., -0., -0., 0., -0., 0.)),
    Case("pairwise-8", (2, 8), (1e16, 1., -1e16, 1., 3., -2., .125, 0.)),
    Case("pairwise-257", (2, 257), (1e16, 1., -1e16, 1., 3., -2., .125)),
    Case("strided-257", (257, 2), (1e16, 1., -1e16, 1., 3., -2., .125)),
    Case("near-unit", (2, 17), (1. + 2.**-52, 1. - 2.**-43, -1.001, -.999, 1.01, 1./1.01)),
    Case("interior-2x3x4", (2, 3, 4), (1., 2., 4., -3., 8., -2.), Kind.INTERIOR),
    Case("interior-singleton", (2, 1, 3), (2., 4., 8.), Kind.INTERIOR),
    Case("interior-empty-lane", (2, 0, 3), (0.,), Kind.INTERIOR),
    Case("interior-empty-output", (0, 3, 2), (0.,), Kind.INTERIOR),
]


def run(command, *, env=None, cwd=ROOT, log, timeout=300, expected_exit=0):
    log.write("$ " + shlex.join(map(str, command)) + "\n")
    log.flush()
    with subprocess.Popen(command, cwd=cwd, env=env, text=True,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          start_new_session=True) as process:
        try:
            output, _ = process.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            # The CLI owns a Mojo REPL child. Stop the task-owned group too.
            os.killpg(process.pid, signal.SIGTERM)
            try:
                output, _ = process.communicate(timeout=5)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                output, _ = process.communicate()
            log.write(output + f"\nTIMEOUT={timeout}s\n")
            log.flush()
            raise RuntimeError(f"command timed out; see verification.log") from None
    log.write(output + f"\nEXIT={process.returncode}\n")
    log.flush()
    if process.returncode != expected_exit:
        raise RuntimeError(f"command failed ({process.returncode}); see verification.log")
    return output


def equal(actual, expected, label):
    assert actual.dtype == expected.dtype == np.dtype("float64"), (label, "dtype")
    assert actual.shape == expected.shape, (label, "shape", actual.shape, expected.shape)
    # NaN class is the empty-mean contract; sign and payload are not required.
    a, b = actual.ravel(), expected.ravel()
    assert np.array_equal(np.isnan(a), np.isnan(b)), (label, "NaN class")
    finite = ~np.isnan(b)
    assert np.array_equal(a[finite].view(np.uint64), b[finite].view(np.uint64)), (label, "bits", a, b)


def parse_records(output):
    records, errors = {}, {}
    for line in output.splitlines():
        if line.startswith("RESULT|"):
            _, case, path, dims, bits = line.split("|", 4)
            key = (case, path)
            assert key not in records and key not in errors, ("duplicate", key)
            data = np.array(ast.literal_eval(bits), dtype=np.uint64).view(np.float64)
            records[key] = data.reshape(ast.literal_eval(dims))
        elif line.startswith("ERROR|"):
            _, case, path, message = line.split("|", 3)
            key = (case, path)
            assert key not in records and key not in errors, ("duplicate", key)
            errors[key] = message
    return records, errors


def exact_rows(y, row_sums, row_means, center):
    """Independent real-arithmetic expectations, with a conservative error bound.

    Fraction.from_float uses exact binary64 inputs; no reduction from NumPy or
    Mojj supplies these expectations. gamma_n bounds any n-step sum here.
    This is an error envelope, not a bitwise oracle for an addition ordering.
    """
    width = y.shape[1]
    unit = Fraction(1, 2**53)
    gamma = width * unit / (1 - width * unit)
    exact_totals, errors = [], []
    max_mean_error, max_center_error = Fraction(), Fraction()
    for row in range(y.shape[0]):
        values = [Fraction.from_float(float(x)) for x in y[row]]
        total = sum(values, Fraction())
        bound = gamma * sum(map(abs, values), Fraction())
        error = abs(Fraction.from_float(float(row_sums[row, 0])) - total)
        assert error <= bound, ("exact sum envelope", error, bound)
        exact_totals.append(str(total))
        errors.append(float(error))
        if not width:
            assert math.isnan(float(row_means[row, 0]))
            continue
        mean = total / width
        got_mean = Fraction.from_float(float(row_means[row, 0]))
        mean_bound = bound / width + Fraction.from_float(math.ulp(float(row_means[row, 0]))) / 2
        mean_error = abs(got_mean - mean)
        assert mean_error <= mean_bound, ("exact mean envelope", mean_error, mean_bound)
        max_mean_error = max(max_mean_error, mean_error)
        for col, value in enumerate(values):
            got = Fraction.from_float(float(center[row, col]))
            centered_error = abs(got - (value - mean))
            centered_bound = mean_bound + Fraction.from_float(math.ulp(float(center[row, col]))) / 2
            assert centered_error <= centered_bound, ("exact center envelope", centered_error, centered_bound)
            max_center_error = max(max_center_error, centered_error)
    # Large strided case: all rows checked, but retain a compact evidence sample.
    return {"exact_row_totals_sample": exact_totals[:4],
            "max_sum_abs_error": max(errors, default=0.),
            "max_mean_abs_error": float(max_mean_error),
            "max_center_abs_error": float(max_center_error)}


def mojj_literal(y):
    def atom(value):
        if math.isnan(value):
            return "(0.0 divide 0.0)"
        return repr(float(value)).replace("-", "_")
    shape = " ".join(map(str, y.shape))
    values = " ".join(atom(float(v)) for v in y.ravel()) or "0.0"
    return f"({shape} reshape {values})" if y.ndim else atom(float(y))


def cli_script():
    # Representative real-CLI checks; native probes cover the full case set.
    lines = ["import phrases"]
    checks = 0
    for case in CASES:
        if case.name not in {"recordings-2x3", "zero-samples", "pairwise-8"}:
            continue
        y = case.array()
        with np.errstate(invalid="ignore", divide="ignore"):
            row = np.sum(y, axis=-1, keepdims=True)
            column = np.sum(y, axis=0, keepdims=True)
            means = row / y.shape[1]
            center = y - means
        lines += [f"source is {mojj_literal(y)}"]
        for phrase, expected in (("phrases.rowTotals", row), ("phrases.columnTotals", column),
                                 ("phrases.centerRows", center), ("phrases.centerPrefix", center),
                                 ("phrases.centerMean", center)):
            if case.name != "recordings-2x3" and phrase not in {"phrases.rowTotals", "phrases.centerRows"}:
                continue
            shape_check = f"(shape {phrase} source) match {' '.join(map(str, expected.shape))}"
            value_check = f"({phrase} source) match {mojj_literal(expected)}"
            lines.append(f"({shape_check}) times ({value_check})")
            checks += 1
        # Do not compare empty-lane means using match: NaN != NaN by design.
        if y.shape[1] and y.size:
            lines.append(f"(phrases.rowMean source) match {mojj_literal(means)}")
            checks += 1
    lines += ["source is 2 3 reshape 1.0 2.0 3.0 10.0 14.0 18.0",
              "source numpy_subtract numpy.sum axis _1 source",
              "source minus phrases.rowTotals source",
              "numpy.sum axis 2 source",
              "numpy.sum axis _1 keepdims True source"]
    return "\n".join(lines) + "\n", checks


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mojo", default=shutil.which("mojo"), required=not shutil.which("mojo"))
    args = parser.parse_args()
    mojo = Path(args.mojo).resolve()
    toolenv = os.environ.copy()
    # Mirror the already-installed conda activation without sourcing its
    # firstActivation side effect or creating a worktree Pixi environment.
    toolenv["MODULAR_HOME"] = str(mojo.parent.parent / "share/max")
    toolenv["PATH"] = str(mojo.parent) + os.pathsep + toolenv["PATH"]
    assert np.__version__ == "2.5.5", "use an existing pinned oracle; do not install dependencies"
    summary = {"captured_utc": datetime.now(timezone.utc).isoformat(),
               "revision": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
               "numpy": np.__version__, "python": sys.version.split()[0],
               "trial_sha256": {name: hashlib.sha256((HERE / name).read_bytes()).hexdigest()
                                for name in ("check.py", "trial.mojo", "phrases.mojj")},
               "cases": [], "rounding_witnesses": []}
    with (HERE / "verification.log").open("w") as log, tempfile.TemporaryDirectory(prefix=".scratch-", dir=HERE) as temporary:
        scratch = Path(temporary)
        summary["mojo"] = run([mojo, "--version"], env=toolenv, log=log).strip()
        assert summary["mojo"].startswith("Mojo 1.1.0 ")
        source = ["from trial import matrix, interior, contracts, noun", "", "def main() raises:"]
        for case in CASES:
            bits = ", ".join(hex(int(b)) for b in case.array().ravel().view(np.uint64))
            source.append(f'    {case.kind.value}("{case.name}", noun([{bits}], {list(case.shape)}))')
        source.append("    contracts()")
        native = scratch / "replay.mojo"
        native.write_text("\n".join(source) + "\n")
        output = run([mojo, "run", "--fp-mode", "contract=off", "-I", ROOT / "src",
                      "-I", HERE, native], env=toolenv, log=log)
        records, errors = parse_records(output)
        expected_keys = set()
        for case in CASES:
            y = case.array()
            expected = {}
            with np.errstate(invalid="ignore", divide="ignore"):
                if case.kind is Kind.MATRIX:
                    row = np.sum(y, axis=-1, keepdims=True)
                    column = np.sum(y, axis=0, keepdims=True)
                    expected = {"row-sum": row, "column-sum": column,
                                "row-mean": row / y.shape[1], "typed-mean": row / y.shape[1],
                                "center": y - row / y.shape[1],
                                "column-consumer": y - column,
                                "transpose-row-sum": np.sum(y.T.copy(), axis=0)[:, None]}
                    try:
                        expected["numpy-unkept-row"] = y - (np.sum(y, axis=-1) / y.shape[1])
                    except ValueError:
                        expected["numpy-unkept-row"] = None
                    expected["prefix-unkept-column"] = y - column.ravel()[:, None] if y.shape[0] == y.shape[1] else None
                    expected["prefix-kept-row"] = y - row if y.shape[1] == 1 else None
                else:
                    kept = np.sum(y, axis=1, keepdims=True)
                    unkept = np.sum(y, axis=1)
                    expected = {"interior-sum": kept, "interior-consumer": y - kept,
                                "interior-stitch": unkept.reshape((unkept.shape[0], math.prod(unkept.shape[1:])))}
            for path, want in expected.items():
                key = (case.name, path)
                expected_keys.add(key)
                if want is None:
                    assert key in errors, (key, "expected shape error")
                    assert "shape" in errors[key] or "broadcast" in errors[key], errors[key]
                else:
                    assert key in records, (key, "missing result")
                    equal(records[key], want, key)
            item = {"name": case.name, "shape": list(y.shape)}
            if case.kind is Kind.MATRIX:
                item.update(exact_rows(y, records[case.name, "row-sum"], records[case.name, "row-mean"], records[case.name, "center"]))
                if not y.shape[1]:
                    item["sum_divide_nan_bits"] = records[case.name, "row-mean"].view(np.uint64).ravel().tolist()
                    item["typed_mean_nan_bits"] = records[case.name, "typed-mean"].view(np.uint64).ravel().tolist()
                key = (case.name, "numpy-unkept-row")
                if key in errors:
                    item["unkept_numpy_row"] = errors[key]
                else:
                    got = records[key]
                    want = records[case.name, "center"]
                    item["unkept_numpy_row"] = {"shape": list(got.shape),
                        "correct_center": got.shape == want.shape and np.array_equal(got, want, equal_nan=True)}
                direct, transposed = records[case.name, "row-sum"], records[case.name, "transpose-row-sum"]
                if not np.array_equal(direct.view(np.uint64), transposed.view(np.uint64)):
                    summary["rounding_witnesses"].append({"name": case.name,
                        "direct_sample": direct.ravel()[:4].tolist(),
                        "owned_transpose_sample": transposed.ravel()[:4].tolist()})
            summary["cases"].append(item)
        for name, shape, value in (("scalar", (), 4.), ("vector", (1,), 6.)):
            expected_keys.update({(name, "typed-sum"), (name, "matrix-wrapper")})
            equal(records[name, "typed-sum"], np.full(shape, value), name)
            equal(records[name, "matrix-wrapper"], np.full((1, 1), value), name)
        assert set(records) | set(errors) == expected_keys, "missing or unexpected native probes"
        assert any(w["name"] == "pairwise-257" for w in summary["rounding_witnesses"])

        cli, checks = cli_script()
        (scratch / "caller.mojj").write_text(cli)
        # bin/mojj hardcodes `pixi run mojo repl`. Dispatch only that exact
        # command to the existing pinned toolchain, retaining the CLI's cwd
        # (this checkout/src). No shared environment or project file is changed.
        (scratch / "pixi").write_text(
            "#!" + sys.executable + "\nimport os, sys\n"
            "assert sys.argv[1:4] == ['run', 'mojo', 'repl'], sys.argv\n"
            f"os.execv({str(mojo)!r}, [{str(mojo)!r}, 'repl'])\n")
        (scratch / "pixi").chmod(0o755)
        env = toolenv.copy()
        env["PATH"] = str(scratch) + os.pathsep + env["PATH"]
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        env["PYTHONUNBUFFERED"] = "1"
        cli_output = run([sys.executable, ROOT / "bin/mojj", "--source-root", HERE,
                          "run", scratch / "caller.mojj"], env=env, log=log,
                         expected_exit=1, timeout=600)
        lines = [line.strip() for line in cli_output.splitlines() if line.strip()]
        assert len(lines) >= checks and all(line in {"1", "True"} for line in lines[:checks]), ("CLI expectations", checks, lines)
        diagnostics = lines[checks:]
        assert len(diagnostics) == 4, ("CLI diagnostic count", diagnostics)
        for line, message in zip(diagnostics, ("numpy broadcast shape mismatch",
                               "shape agreement failed", "axis out of range", "incomplete or unsupported J phrase")):
            assert message in line, ("CLI diagnostic", line, message)
        summary["cli_diagnostics"] = diagnostics
        summary.update(native_result_records=len(records), native_expected_shape_errors=len(errors),
                       cli_checks=checks, matrix_cases=sum(c.kind is Kind.MATRIX for c in CASES),
                       interior_cases=sum(c.kind is Kind.INTERIOR for c in CASES),
                       scratch_removed_on_exit=True)
    (HERE / "result.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(f"PASS: {len(CASES)} cases, {len(records)} native results, {len(errors)} expected shape errors, {checks} CLI checks")


if __name__ == "__main__":
    main()
