#!/usr/bin/env python3
"""Reproduce the Float64 pivoted solve experiment (stdlib Python + pixi Mojo).

Default execution verifies only. Add --timing once exclusive machine time is
available. Every accuracy budget is fixed by fixtures() before observing output.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import math
import os
from pathlib import Path
import platform
import random
import statistics
import struct
import subprocess
import tempfile
import time
from dataclasses import dataclass
from decimal import Decimal, localcontext
from enum import Enum


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
PRECISION = 160
BUILD_SOURCES = ("solve.mojo", "accelerate_bridge.c", "subnormal_control.c")


def build_source_hashes() -> dict[str, str]:
    return {name: hashlib.sha256((HERE / name).read_bytes()).hexdigest() for name in BUILD_SOURCES}


class Backend(str, Enum):
    NATIVE = "native"
    ACCELERATE = "accelerate"


@dataclass
class Fixture:
    name: str
    a: list[list[float]]
    b: list[list[float]]
    residual_budget: float = 5e-14
    forward_budget: float = 1e-10
    singular: bool = False
    description: str = ""

    @property
    def n(self) -> int:
        return len(self.a)

    @property
    def nrhs(self) -> int:
        return len(self.b[0])


def rhs_from_known(a: list[list[float]], nrhs: int) -> list[list[float]]:
    """Round the high-precision A*x once, rather than accumulating in Float64."""
    x = [[Decimal(((r * 7 + c * 3) % 17) - 8) / 8 for c in range(nrhs)]
         for r in range(len(a))]
    return [[float(sum((Decimal.from_float(v) * x[k][j]
                       for k, v in enumerate(row)), Decimal(0)))
             for j in range(nrhs)] for row in a]


def well_conditioned(n: int) -> list[list[float]]:
    # Nonsymmetric dense, strictly row diagonally dominant, binary-exact entries.
    return [[float(2 * n + 3) if r == c
             else ((r * 17 + c * 29 + r * c * 3) % 31 - 15) / 32
             for c in range(n)] for r in range(n)]


def fixtures() -> list[Fixture]:
    result: list[Fixture] = []
    with localcontext() as ctx:
        ctx.prec = PRECISION
        for n in (4, 16, 64, 128, 256):
            a = well_conditioned(n)
            result.append(Fixture(f"well_{n}_rhs1", a, rhs_from_known(a, 1),
                                  description="dense nonsymmetric row-diagonal-dominant"))
        for n, nrhs in ((16, 8), (64, 8), (128, 16)):
            a = well_conditioned(n)
            result.append(Fixture(f"well_{n}_rhs{nrhs}", a, rhs_from_known(a, nrhs),
                                  description="shared factorization, multiple RHS"))
        a = list(reversed(well_conditioned(16)))
        result.append(Fixture("forced_swaps_16_rhs4", a, rhs_from_known(a, 4),
                              description="reversed rows force partial-pivot row swaps"))
        a = [[1.0, 2.0, 3.0], [2.0, 4.0, 6.0], [0.0, 1.0, 1.0]]
        result.append(Fixture("singular_consistent_3", a, rhs_from_known(a, 2),
                              singular=True, description="duplicate dependent row"))
        result.append(Fixture("singular_inconsistent_3", a, [[7.0], [15.0], [2.0]],
                              singular=True, description="dependent rows, inconsistent RHS"))
        a = well_conditioned(8)
        scales = [-400, -200, -20, 0, 20, 100, 250, 400]
        a = [[math.ldexp(v, scales[r]) for v in row] for r, row in enumerate(a)]
        result.append(Fixture("row_scaled_8_rhs3", a, rhs_from_known(a, 3),
                              forward_budget=1e-9,
                              description="row scales from 2^-400 through 2^400"))
        for n, budget in ((8, 1e-6), (12, 1e-4)):
            a = [[1.0 / (r + c + 1) for c in range(n)] for r in range(n)]
            result.append(Fixture(f"hilbert_{n}_rhs2", a, rhs_from_known(a, 2),
                                  forward_budget=budget,
                                  description="ill-conditioned Float64 Hilbert system"))
        scale = math.ldexp(1.0, -1030)
        a = [[scale, scale / 2], [scale / 2, scale]]
        result.append(Fixture("subnormal_pivots_2_rhs2", a, rhs_from_known(a, 2),
                              residual_budget=1e-11, forward_budget=1e-10,
                              description="uniform 2^-1030 scale; reciprocal would overflow"))
    return result


def decimal_solve(a: list[list[float]], b: list[list[float]],
                  precision: int = PRECISION) -> tuple[list[list[Decimal]], int]:
    """Independent 160-digit pivoted elimination of the exact Float64 inputs."""
    n, nrhs = len(a), len(b[0])
    aa = [[Decimal.from_float(v) for v in row] for row in a]
    bb = [[Decimal.from_float(v) for v in row] for row in b]
    swaps = 0
    with localcontext() as ctx:
        ctx.prec = precision
        for k in range(n):
            pivot = max(range(k, n), key=lambda i: abs(aa[i][k]))
            if aa[pivot][k] == 0:
                raise ArithmeticError(f"singular pivot {k + 1}")
            if pivot != k:
                aa[k], aa[pivot] = aa[pivot], aa[k]
                bb[k], bb[pivot] = bb[pivot], bb[k]
                swaps += 1
            row_k = aa[k]
            for i in range(k + 1, n):
                row_i = aa[i]
                factor = row_i[k] / row_k[k]
                for j in range(k + 1, n):
                    row_i[j] -= factor * row_k[j]
                for j in range(nrhs):
                    bb[i][j] -= factor * bb[k][j]
        for i in range(n - 1, -1, -1):
            for rhs in range(nrhs):
                bb[i][rhs] = (bb[i][rhs] - sum(
                    (aa[i][j] * bb[j][rhs] for j in range(i + 1, n)), Decimal(0)
                )) / aa[i][i]
    return bb, swaps


def condition_inf(a: list[list[float]]) -> float:
    n = len(a)
    inverse, _ = decimal_solve(a, [[float(r == c) for c in range(n)] for r in range(n)])
    with localcontext() as ctx:
        ctx.prec = PRECISION
        a_norm = max(sum((abs(Decimal.from_float(v)) for v in row), Decimal(0)) for row in a)
        inverse_norm = max(sum((abs(v) for v in row), Decimal(0)) for row in inverse)
        return float(a_norm * inverse_norm)


def write_fixture(fixture: Fixture, work: Path) -> tuple[Path, Path]:
    paths = []
    for label, values in (("a", fixture.a), ("b", fixture.b)):
        path = work / f"{fixture.name}-{label}.f64"
        flattened = [values[r][c] for c in range(len(values[0])) for r in range(len(values))]
        path.write_bytes(struct.pack(f"<{len(flattened)}d", *flattened))
        paths.append(path)
    return paths[0], paths[1]


def invoke(binary: Path, fixture: Fixture, paths: tuple[Path, Path], backend: Backend,
           reps: int = 0, samples: int = 1) -> dict:
    env = dict(os.environ, VECLIB_MAXIMUM_THREADS="1", OMP_NUM_THREADS="1")
    command = [str(binary), backend.value, str(fixture.n), str(fixture.nrhs),
               str(paths[0]), str(paths[1]), str(reps), str(samples)]
    completed = subprocess.run(command, text=True, capture_output=True, check=True, env=env)
    result: dict = {"x": [], "samples": [], "stdout": completed.stdout,
                    "stderr": completed.stderr}
    bits = {}
    for row in csv.reader(completed.stdout.splitlines()):
        if row[0] == "info":
            result["info"] = int(row[1])
        elif row[0] == "x_bits":
            bits[int(row[1])] = struct.unpack("<d", struct.pack("<Q", int(row[2])))[0]
        elif row[0] == "sample":
            result["samples"].append({"sample": int(row[1]), "reps": int(row[2]),
                                      "elapsed_ns": int(row[3]), "sink": row[4]})
        else:
            raise RuntimeError(f"unexpected output: {row}")
    result["x"] = [[bits[r + c * fixture.n] for c in range(fixture.nrhs)]
                   for r in range(fixture.n)]
    return result


def errors(fixture: Fixture, x: list[list[float]], reference: list[list[Decimal]]) -> dict:
    if not all(math.isfinite(v) for row in x for v in row):
        return {"scaled_residual": None, "forward_error": None, "finite": False}
    with localcontext() as ctx:
        ctx.prec = PRECISION
        aa = [[Decimal.from_float(v) for v in row] for row in fixture.a]
        bb = [[Decimal.from_float(v) for v in row] for row in fixture.b]
        xx = [[Decimal.from_float(v) for v in row] for row in x]
        a_norm = max(sum((abs(v) for v in row), Decimal(0)) for row in aa)
        # Max per-RHS infinity-norm errors, so a large RHS cannot hide another.
        residuals, forwards = [], []
        for rhs in range(fixture.nrhs):
            residual = max(abs(sum((aa[i][j] * xx[j][rhs]
                                   for j in range(fixture.n)), Decimal(0)) - bb[i][rhs])
                           for i in range(fixture.n))
            x_norm = max(abs(row[rhs]) for row in xx)
            b_norm = max(abs(row[rhs]) for row in bb)
            denominator = a_norm * x_norm + b_norm
            residuals.append(residual / denominator if denominator else residual)
            delta = max(abs(xx[i][rhs] - reference[i][rhs]) for i in range(fixture.n))
            reference_norm = max(abs(row[rhs]) for row in reference)
            forwards.append(delta / reference_norm if reference_norm else delta)
        return {"scaled_residual": float(max(residuals)),
                "forward_error": float(max(forwards)), "finite": True}


def check_output(fixture: Fixture, result: dict, reference: list[list[Decimal]] | None) -> dict:
    if fixture.singular:
        return {"info": result["info"], "pass": result["info"] > 0,
                "scaled_residual": None, "forward_error": None,
                "reason": "singularity must be reported; no solution is assessed"}
    assert reference is not None
    assessment = errors(fixture, result["x"], reference)
    assessment["info"] = result["info"]
    assessment["pass"] = (result["info"] == 0 and assessment["finite"]
                          and assessment["scaled_residual"] <= fixture.residual_budget
                          and assessment["forward_error"] <= fixture.forward_budget)
    assessment["reason"] = "within fixed budgets" if assessment["pass"] else "accuracy budget failed"
    return assessment


def capture(command: list[str]) -> str:
    return subprocess.run(command, cwd=ROOT, text=True, capture_output=True, check=True).stdout.strip()


def build(work: Path) -> Path:
    library = work / "libsolve_bridge.dylib"
    binary = work / "solve"
    commands = [
        ["clang", "-O3", "-dynamiclib", str(HERE / "accelerate_bridge.c"),
         "-framework", "Accelerate", "-o", str(library)],
        ["clang", "-O3", str(HERE / "subnormal_control.c"), "-framework", "Accelerate",
         "-o", str(work / "subnormal-control")],
        ["pixi", "run", "mojo", "build", "--fp-mode", "contract=off", str(HERE / "solve.mojo"),
         "-Xlinker", str(library), "-o", str(binary)],
    ]
    with (work / "build.log").open("w") as log:
        for command in commands:
            log.write(json.dumps(command) + "\n")
            log.flush()
            subprocess.run(command, cwd=ROOT, stdout=log, stderr=log, check=True)
    (work / "build-sources.json").write_text(json.dumps(build_source_hashes(), indent=2) + "\n")
    return binary


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=HERE / "results")
    parser.add_argument("--work", type=Path)
    parser.add_argument("--timing", action="store_true")
    parser.add_argument("--blocks", type=int, default=9)
    parser.add_argument("--target-ms", type=float, default=20.0)
    parser.add_argument("--reuse-build", action="store_true")
    args = parser.parse_args()
    if args.blocks < 3 or args.target_ms <= 0:
        parser.error("blocks must be >=3 and target-ms positive")
    work = args.work.resolve() if args.work else Path(tempfile.mkdtemp(prefix="mojj-dense-solve-"))
    work.mkdir(parents=True, exist_ok=True)
    args.output.mkdir(parents=True, exist_ok=True)
    if args.reuse_build:
        manifest = work / "build-sources.json"
        if not manifest.exists() or json.loads(manifest.read_text()) != build_source_hashes():
            parser.error("reused build is absent or source hashes changed; rebuild without --reuse-build")
        binary = work / "solve"
    else:
        binary = build(work)
    metadata = {
        "captured_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "platform": platform.platform(), "machine": platform.machine(),
        "cpu": capture(["sysctl", "-n", "machdep.cpu.brand_string"]),
        "mojo": capture(["pixi", "run", "mojo", "--version"]),
        "clang": capture(["clang", "--version"]).splitlines()[0],
        "revision": capture(["git", "rev-parse", "HEAD"]),
        "git_status": capture(["git", "status", "--short"]),
        "precision_decimal_digits": PRECISION,
        "thread_environment": {"VECLIB_MAXIMUM_THREADS": "1", "OMP_NUM_THREADS": "1"},
        "thread_limit_verified": False,
        "compiler_flags": ["-O3 (default)", "--fp-mode contract=off"],
        "accelerate_abi": "ACCELERATE_NEW_LAPACK, LP64 dgesv_",
        "linked_symbols": capture(["nm", "-u", str(work / "libsolve_bridge.dylib")]),
        "source_sha256": {name: hashlib.sha256((HERE / name).read_bytes()).hexdigest()
                          for name in ("solve.mojo", "accelerate_bridge.c", "subnormal_control.c", "run.py")},
        "binary_sha256": hashlib.sha256(binary.read_bytes()).hexdigest(),
        "bridge_sha256": hashlib.sha256((work / "libsolve_bridge.dylib").read_bytes()).hexdigest(),
        "timing_requested": args.timing, "blocks": args.blocks,
        "target_batch_ms": args.target_ms,
        "timing_scope": "copy A/B into preallocated workspace + pivoted solve, no allocation/packing",
        "work_directory": str(work),
    }
    (args.output / "metadata.json").write_text(json.dumps(metadata, indent=2) + "\n")
    (args.output / "build.log").write_text((work / "build.log").read_text())
    (args.output / "subnormal-control.csv").write_text(capture([str(work / "subnormal-control")]) + "\n")
    checks, data = [], []
    for fixture in fixtures():
        paths = write_fixture(fixture, work)
        reference, swaps, convergence, condition = None, None, None, None
        if not fixture.singular:
            reference, swaps = decimal_solve(fixture.a, fixture.b)
            if fixture.n <= 16:
                higher, _ = decimal_solve(fixture.a, fixture.b, PRECISION + 80)
                with localcontext() as ctx:
                    ctx.prec = PRECISION
                    convergence = float(max(abs(reference[r][c] - higher[r][c])
                                            for r in range(fixture.n) for c in range(fixture.nrhs)))
                if convergence > 1e-120:
                    raise AssertionError(f"reference failed precision convergence: {fixture.name}")
                condition = condition_inf(fixture.a)
        else:
            try:
                decimal_solve(fixture.a, fixture.b)
                raise AssertionError("declared singular fixture was nonsingular")
            except ArithmeticError:
                pass
        row = {"fixture": fixture.name, "n": fixture.n, "nrhs": fixture.nrhs,
               "description": fixture.description, "singular": fixture.singular,
               "residual_budget": fixture.residual_budget,
               "forward_budget": fixture.forward_budget, "reference_swaps": swaps,
               "reference_160_vs_240_max_absolute_difference": convergence,
               "condition_inf_160_digit_reference": condition,
               "fixture_sha256": [hashlib.sha256(p.read_bytes()).hexdigest() for p in paths],
               "backends": {}}
        for backend in Backend:
            observed = invoke(binary, fixture, paths, backend)
            row["backends"][backend.value] = check_output(fixture, observed, reference)
            (args.output / f"{fixture.name}-{backend.value}.txt").write_text(observed["stdout"])
        row["timing_eligible"] = not fixture.singular and all(v["pass"] for v in row["backends"].values())
        checks.append(row)
        data.append((fixture, paths, reference, row["timing_eligible"]))
        (args.output / "correctness.json").write_text(json.dumps(checks, indent=2) + "\n")
    timing_rows = []
    if args.timing:
        rng = random.Random(0x5A17)
        for fixture, paths, reference, eligible in data:
            if not eligible:
                continue
            repetitions = {}
            for backend in Backend:
                calibration = invoke(binary, fixture, paths, backend, reps=2)
                ns_per_call = calibration["samples"][0]["elapsed_ns"] / 2
                repetitions[backend] = max(2, min(200_000, math.ceil(args.target_ms * 1e6 / ns_per_call)))
            for block in range(args.blocks):
                order = list(Backend)
                rng.shuffle(order)
                for position, backend in enumerate(order):
                    observed = invoke(binary, fixture, paths, backend, reps=repetitions[backend])
                    # Independently reject a timed invocation whose output has regressed.
                    if not check_output(fixture, observed, reference)["pass"]:
                        raise AssertionError(f"timed verification failed: {fixture.name} {backend}")
                    sample = observed["samples"][0]
                    timing_rows.append({"fixture": fixture.name, "n": fixture.n, "nrhs": fixture.nrhs,
                                        "block": block, "order": position, "backend": backend.value,
                                        "reps": sample["reps"], "elapsed_ns": sample["elapsed_ns"],
                                        "ns_per_solve": sample["elapsed_ns"] / sample["reps"],
                                        "sink": sample["sink"]})
        with (args.output / "timings.csv").open("w", newline="") as output:
            writer = csv.DictWriter(output, fieldnames=list(timing_rows[0]))
            writer.writeheader()
            writer.writerows(timing_rows)
        summaries = []
        for fixture, _, _, eligible in data:
            if not eligible:
                continue
            values = {b: [r["ns_per_solve"] for r in timing_rows
                          if r["fixture"] == fixture.name and r["backend"] == b.value] for b in Backend}
            ratios = [next(r["ns_per_solve"] for r in timing_rows if r["fixture"] == fixture.name
                           and r["block"] == block and r["backend"] == Backend.NATIVE.value)
                      / next(r["ns_per_solve"] for r in timing_rows if r["fixture"] == fixture.name
                             and r["block"] == block and r["backend"] == Backend.ACCELERATE.value)
                      for block in range(args.blocks)]
            summaries.append({"fixture": fixture.name,
                              "median_ns": {b.value: statistics.median(values[b]) for b in Backend},
                              "median_native_over_accelerate": statistics.median(ratios),
                              "paired_ratio_min": min(ratios), "paired_ratio_max": max(ratios)})
        (args.output / "summary.json").write_text(json.dumps(summaries, indent=2) + "\n")
    print(json.dumps({"fixtures": len(checks), "eligible": sum(r["timing_eligible"] for r in checks),
                      "failed_accuracy": [r["fixture"] for r in checks
                                          if not all(v["pass"] for v in r["backends"].values())],
                      "timing_rows": len(timing_rows), "results": str(args.output), "work": str(work)}, indent=2))


if __name__ == "__main__":
    main()
