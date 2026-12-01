#!/usr/bin/env python3
"""Measure the packaged public matrix-product dispatch, retaining raw evidence."""

import argparse
import csv
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import platform
import statistics
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
SHAPES = [(n, n, n) for n in (1, 2, 3, 4, 5, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48, 64, 128, 256, 512, 1024)]
SHAPES += [(128, 32, 64), (32, 128, 64), (1, 1024, 1), (1024, 1, 16), (1, 16, 1024), (4, 1024, 4),
           (1, 64, 1024), (1024, 64, 1), (2, 32768, 1)]
METHODS = ("public_auto", "public_native", "forced_accelerate")


def capture(command, **kwargs):
    return subprocess.run(command, cwd=ROOT, text=True, check=True, capture_output=True, **kwargs)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=HERE / "results")
    parser.add_argument("--shapes", help="Optional semicolon-separated MxKxN cases")
    args = parser.parse_args()
    if platform.system() != "Darwin":
        raise SystemExit("This comparison requires macOS Accelerate.")
    shapes = SHAPES if args.shapes is None else [tuple(map(int, shape.split("x"))) for shape in args.shapes.split(";")]
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, VECLIB_MAXIMUM_THREADS="1", OMP_NUM_THREADS="1", OPENBLAS_NUM_THREADS="1")
    with tempfile.TemporaryDirectory(prefix="mojj-dispatch-matmul-") as temp:
        build = Path(temp)
        package = build / "mojj.mojoc"
        binary = build / "trial"
        commands = [
            ["pixi", "run", "mojo", "precompile", "src/mojj", "-o", str(package)],
            ["pixi", "run", "mojo", "build", "--fp-mode", "contract=off", "-I", str(build), str(HERE / "trial.mojo"), "-o", str(binary)],
        ]
        with (output / "build.log").open("w") as log:
            for command in commands:
                proc = subprocess.run(command, cwd=ROOT, text=True, stdout=log, stderr=subprocess.STDOUT)
                if proc.returncode:
                    raise SystemExit(f"Build failed; see {output / 'build.log'}")
        metadata = {
            "captured_at": datetime.now(timezone.utc).isoformat(),
            "platform": platform.platform(),
            "hardware": capture(["sysctl", "-n", "machdep.cpu.brand_string"]).stdout.strip(),
            "mojo": capture(["pixi", "run", "mojo", "--version"]).stdout.strip(),
            "head": capture(["git", "rev-parse", "HEAD"]).stdout.strip(),
            "dirty_status": capture(["git", "status", "--short"]).stdout,
            "source_sha256": {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest()
                              for p in [HERE / "run.py", HERE / "trial.mojo", *sorted((ROOT / "src/mojj").glob("*.mojo"))]},
            "package_sha256": hashlib.sha256(package.read_bytes()).hexdigest(),
            "commands": commands,
            "thread_environment": {key: env[key] for key in ("VECLIB_MAXIMUM_THREADS", "OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS")},
            "shapes_m_k_n": shapes,
            "samples_per_case": 12,
            "target_batch_ns": 5_000_000,
            "scope": "allocating public Noun API, 7 input variants, complete validation outside timers",
        }
        (output / "environment.json").write_text(json.dumps(metadata, indent=2) + "\n")
        with (output / "samples.csv").open("w") as file, (output / "runtime-stderr.log").open("w") as errors:
            file.write("m,k,n,sample,position,method,reps,elapsed_ns,ns_per_call\n")
            for shape in shapes:
                proc = capture([str(binary), *map(str, shape)], env=env)
                file.write(proc.stdout)
                file.flush()
                errors.write(proc.stderr)
        rows = list(csv.DictReader((output / "samples.csv").open()))
        with (output / "summary.csv").open("w") as file:
            writer = csv.writer(file)
            writer.writerow(["m", "k", "n", "method", "samples", "median_ns", "min_ns", "max_ns", "median_paired_speedup_over_native"])
            for shape in shapes:
                group = [row for row in rows if tuple(int(row[key]) for key in ("m", "k", "n")) == shape]
                native = {row["sample"]: float(row["ns_per_call"]) for row in group if row["method"] == "public_native"}
                for method in METHODS:
                    current = [row for row in group if row["method"] == method]
                    values = [float(row["ns_per_call"]) for row in current]
                    speedups = [native[row["sample"]] / float(row["ns_per_call"]) for row in current]
                    writer.writerow([*shape, method, len(values), statistics.median(values), min(values), max(values), statistics.median(speedups)])
    print(f"Packaged matmul comparison complete: {output}")


if __name__ == "__main__":
    main()
