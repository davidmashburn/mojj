#!/usr/bin/env python3
"""Retain original trial and add NaN-result guard plus larger public calls."""
import argparse
import csv
import hashlib
import json
import os
from pathlib import Path
import platform
import statistics
import tempfile
from datetime import datetime, timezone
from run import HERE, ROOT, SHAPES, capture

EXTENDED_SHAPES = SHAPES + [(n, n, n) for n in [256, 512, 1024]]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, default=HERE / "extended-results")
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, VECLIB_MAXIMUM_THREADS="1", OMP_NUM_THREADS="1", OPENBLAS_NUM_THREADS="1")
    with tempfile.TemporaryDirectory(prefix="mojj-diagonal-extended-") as build:
        build = Path(build)
        library = build / "libmojj_diagonal.dylib"
        binary = build / "trial"
        special = build / "special"
        commands = [["clang", "-O3", "-dynamiclib", "-framework", "Accelerate", str(HERE / "accelerate.c"), "-o", str(library)]]
        for source, executable in [("extended.mojo", binary), ("special.mojo", special)]:
            commands.append(["pixi", "run", "mojo", "build", "--fp-mode", "contract=off", "-I", "src", "-I", str(HERE), "-Xlinker", str(library), str(HERE / source), "-o", str(executable)])
        with (output / "build.log").open("w") as file:
            for command in commands:
                proc = capture(command)
                file.write(proc.stdout + proc.stderr)
        metadata = {
            "captured_at": datetime.now(timezone.utc).isoformat(),
            "platform": platform.platform(),
            "hardware": capture(["sysctl", "-n", "machdep.cpu.brand_string"]).stdout.strip(),
            "mojo": capture(["pixi", "run", "mojo", "--version"]).stdout.strip(),
            "head": capture(["git", "rev-parse", "HEAD"]).stdout.strip(),
            "dirty_status": capture(["git", "status", "--short"]).stdout,
            "source_sha256": {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest()
                              for p in [*sorted(HERE.glob("*.mojo")), HERE / "accelerate.c", HERE / "run_extended.py", *sorted((ROOT / "src/mojj").glob("*.mojo"))]},
            "commands": commands,
            "thread_environment": {k: env[k] for k in ["VECLIB_MAXIMUM_THREADS", "OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS"]},
            "shapes_m_k_n": EXTENDED_SHAPES,
            "samples_per_case": 12,
        }
        (output / "environment.json").write_text(json.dumps(metadata, indent=2) + "\n")
        proc = capture([str(special)], env=env)
        (output / "competing-exceptional.csv").write_text(proc.stdout)
        with (output / "correctness.csv").open("w") as file:
            for shape in EXTENDED_SHAPES:
                proc = capture([str(binary), "verify", *map(str, shape)], env=env)
                file.write(proc.stdout)
                file.flush()
        if args.verify_only:
            print("Extended correctness passed:", output)
            return
        with (output / "samples.csv").open("w") as file:
            file.write("scope,m,k,n,sample,position,method,reps,elapsed_ns,ns_per_call\n")
            for shape in EXTENDED_SHAPES:
                proc = capture([str(binary), "bench", *map(str, shape)], env=env)
                file.write(proc.stdout)
                file.flush()
        rows = list(csv.DictReader((output / "samples.csv").open()))
        with (output / "summary.csv").open("w") as file:
            writer = csv.writer(file)
            writer.writerow(["scope", "m", "k", "n", "method", "samples", "median_ns", "min_ns", "max_ns", "median_paired_direct_over_method"])
            for shape in EXTENDED_SHAPES:
                group = [r for r in rows if tuple(int(r[k]) for k in ["m", "k", "n"]) == shape]
                direct = {r["sample"]: float(r["ns_per_call"]) for r in group if r["method"] == "direct_strict"}
                for method in ["direct_strict", "direct_nan_guard", "accelerate_gemm"]:
                    current = [r for r in group if r["method"] == method]
                    values = [float(r["ns_per_call"]) for r in current]
                    ratios = [direct[r["sample"]] / float(r["ns_per_call"]) for r in current]
                    writer.writerow(["public", *shape, method, len(values), statistics.median(values), min(values), max(values), statistics.median(ratios)])
        print("Extended experiment complete:", output)


if __name__ == "__main__":
    main()
