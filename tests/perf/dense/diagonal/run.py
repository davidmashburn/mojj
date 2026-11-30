#!/usr/bin/env python3
"""Build and run the macOS diagonal experiment; retain CSV and environment."""
import argparse
import csv
import hashlib
import itertools
import json
import os
from pathlib import Path
import platform
import statistics
import subprocess
import tempfile
from datetime import datetime, timezone

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
SHAPES = [(4, 4, 4), (16, 16, 16), (64, 64, 64), (128, 32, 64), (32, 128, 64)]
METHODS = ["mojj_generic", "direct_strict", "accelerate_gemm"]


def capture(command, **kwargs):
    return subprocess.run(command, text=True, check=True, capture_output=True, cwd=ROOT, **kwargs)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=HERE / "results")
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    if platform.system() != "Darwin" or platform.machine() != "arm64":
        raise SystemExit("This experiment requires macOS arm64 Accelerate.")
    env = dict(os.environ, VECLIB_MAXIMUM_THREADS="1", OMP_NUM_THREADS="1", OPENBLAS_NUM_THREADS="1")
    with tempfile.TemporaryDirectory(prefix="mojj-diagonal-") as build:
        build = Path(build)
        library = build / "libmojj_diagonal.dylib"
        binary = build / "trial"
        commands = [
            ["clang", "-O3", "-dynamiclib", "-framework", "Accelerate", str(HERE / "accelerate.c"), "-o", str(library)],
            ["pixi", "run", "mojo", "build", "--fp-mode", "contract=off", "-I", "src", "-Xlinker", str(library), str(HERE / "trial.mojo"), "-o", str(binary)],
        ]
        with (output / "build.log").open("w") as log:
            for command in commands:
                proc = capture(command)
                log.write(proc.stdout + proc.stderr)
        metadata = {
            "captured_at": datetime.now(timezone.utc).isoformat(),
            "platform": platform.platform(),
            "machine": platform.machine(),
            "hardware": capture(["sysctl", "-n", "machdep.cpu.brand_string"]).stdout.strip(),
            "mojo": capture(["pixi", "run", "mojo", "--version"]).stdout.strip(),
            "clang": capture(["clang", "--version"]).stdout.splitlines()[0],
            "head": capture(["git", "rev-parse", "HEAD"]).stdout.strip(),
            "dirty_status": capture(["git", "status", "--short"]).stdout,
            "working_diff_sha256": hashlib.sha256(capture(["git", "diff"]).stdout.encode()).hexdigest(),
            "source_sha256": {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest()
                              for p in [HERE / "trial.mojo", HERE / "accelerate.c", HERE / "run.py", *sorted((ROOT / "src/mojj").glob("*.mojo"))]},
            "commands": commands,
            "thread_environment": {k: env[k] for k in ["VECLIB_MAXIMUM_THREADS", "OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS"]},
            "shapes_m_k_n": SHAPES,
            "samples_per_case": 12,
            "target_batch_ns": 10_000_000,
        }
        (output / "environment.json").write_text(json.dumps(metadata, indent=2) + "\n")
        verification = capture([str(binary), "verify"], env=env)
        (output / "correctness.csv").write_text(verification.stdout)
        (output / "runtime-stderr.log").write_text(verification.stderr)
        if args.verify_only:
            print("Verification passed:", output)
            return
        with (output / "memory.csv").open("w") as file:
            file.write("method,m,k,n,baseline_maxrss_bytes,inputs_maxrss_bytes,operation_maxrss_bytes\n")
            for shape in SHAPES:
                for method in range(3):
                    proc = capture([str(binary), "memory", str(method), *map(str, shape)], env=env)
                    file.write(proc.stdout)
        with (output / "samples.csv").open("w") as file:
            file.write("scope,m,k,n,sample,position,method,reps,elapsed_ns,ns_per_call\n")
            for scope, shape in itertools.product(range(2), SHAPES):
                proc = capture([str(binary), "bench", *map(str, shape), str(scope)], env=env)
                file.write(proc.stdout)
                file.flush()
        rows = list(csv.DictReader((output / "samples.csv").open()))
        with (output / "summary.csv").open("w") as file:
            writer = csv.writer(file)
            writer.writerow(["scope", "m", "k", "n", "method", "samples", "median_ns", "min_ns", "max_ns", "median_paired_speedup_over_generic"])
            for scope, shape in itertools.product(["public", "prepared"], SHAPES):
                group = [r for r in rows if r["scope"] == scope and tuple(int(r[k]) for k in ["m", "k", "n"]) == shape]
                generic = {r["sample"]: float(r["ns_per_call"]) for r in group if r["method"] == METHODS[0]}
                for method in METHODS:
                    current = [r for r in group if r["method"] == method]
                    values = [float(r["ns_per_call"]) for r in current]
                    ratios = [generic[r["sample"]] / float(r["ns_per_call"]) for r in current]
                    writer.writerow([scope, *shape, method, len(values), statistics.median(values), min(values), max(values), statistics.median(ratios)])
        print("Experiment complete:", output)


if __name__ == "__main__":
    main()
