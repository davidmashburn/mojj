#!/usr/bin/env python3
"""Rebuild a real package and retain paired whole-call solve measurements."""

import argparse
import csv
import hashlib
import json
import os
from pathlib import Path
import platform
import random
import statistics
import subprocess
import tempfile
from datetime import datetime, timezone


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
BACKENDS = ("native", "accelerate", "auto")
SHAPES = [(n, rhs) for rhs in (1, 8) for n in (4, 8, 16, 24, 32, 48, 64, 96, 128)]


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=HERE / "results")
    parser.add_argument("--blocks", type=int, default=7)
    parser.add_argument("--target-ms", type=float, default=15.0)
    args = parser.parse_args()
    if args.blocks < 1 or args.target_ms <= 0:
        parser.error("blocks and target-ms must be positive")
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, VECLIB_MAXIMUM_THREADS="1", OMP_NUM_THREADS="1")
    build_log = output / "build.log"
    build_log.write_text("")
    raw_log = output / "observations.jsonl"
    raw_log.write_text("")

    def capture(command, *, build=False):
        completed = subprocess.run(command, cwd=ROOT, env=env, text=True, capture_output=True)
        if build:
            with build_log.open("a") as log:
                log.write("$ " + " ".join(map(str, command)) + "\n")
                log.write(completed.stdout + completed.stderr)
                log.write(f"exit={completed.returncode}\n")
        completed.check_returncode()
        return completed.stdout

    rows = []
    checks = []
    with tempfile.TemporaryDirectory(prefix="mojj-packaged-solve-") as temp:
        directory = Path(temp)
        package = directory / "mojj.mojoc"
        binary = directory / "bench"
        capture(["pixi", "run", "mojo", "precompile", "src/mojj", "-o", str(package)], build=True)
        capture(["pixi", "run", "mojo", "build", "--fp-mode", "contract=off", "-I", str(directory), str(HERE / "bench.mojo"), "-o", str(binary)], build=True)
        capture(["pixi", "run", "mojo", "run", "--fp-mode", "contract=off", "-I", str(directory), str(ROOT / "tests/test_solve_backend.mojo")], build=True)
        metadata = {
            "captured_at": datetime.now(timezone.utc).isoformat(),
            "revision": capture(["git", "rev-parse", "HEAD"]).strip(),
            "dirty_status": capture(["git", "status", "--short"]),
            "platform": platform.platform(),
            "machine": platform.machine(),
            "processor": capture(["sysctl", "-n", "machdep.cpu.brand_string"]).strip() if platform.system() == "Darwin" else platform.processor(),
            "mojo": capture(["pixi", "run", "mojo", "--version"]).strip(),
            "thread_environment": {key: env[key] for key in ("VECLIB_MAXIMUM_THREADS", "OMP_NUM_THREADS")},
            "blocks": args.blocks,
            "target_ms": args.target_ms,
            "seed": 271828,
            "package_sha256": sha256(package),
            "executable_sha256": sha256(binary),
            "source_sha256": {str(path.relative_to(ROOT)): sha256(path) for path in [*sorted((ROOT / "src/mojj").glob("*.mojo")), ROOT / "tests/test_solve_backend.mojo", HERE / "bench.mojo", Path(__file__).resolve()]},
            "timing_includes": "package boundary, validation, finite/range scans, packing, allocation, factorization, solution, result packing, library/symbol lookup when selected, ownership cleanup",
            "timing_excludes": "compilation, process startup, fixture generation, correctness preflight, warmup",
        }

        def trial(backend, n, rhs, reps, block):
            text = capture([str(binary), backend, str(n), str(rhs), str(reps), "1"])
            with raw_log.open("a") as stream:
                stream.write(json.dumps({"n": n, "rhs": rhs, "backend": backend, "block": block, "stdout": text}) + "\n")
            check = next(line.split(",") for line in text.splitlines() if line.startswith("check,"))
            sample = next(line.split(",") for line in text.splitlines() if line.startswith("sample,"))
            if backend == "accelerate" and check[3] != "True":
                raise RuntimeError("Accelerate DGESV unavailable; this comparison cannot select a crossover")
            error, residual = map(float, check[1:3])
            if error > 2e-12 or residual > 5e-14:
                raise RuntimeError("Accuracy preflight failed")
            sink = float(sample[4])
            known = [((row * 3 + column * 7) % 23 - 11) / 8 for row in range(n) for column in range(rhs)]
            complete, remainder = divmod(reps, len(known))
            expected_sink = complete * sum(known) + sum(known[:remainder])
            if abs(sink - expected_sink) > 2e-8:
                raise RuntimeError("Measured-call checksum failed")
            checks.append({"n": n, "rhs": rhs, "backend": backend, "block": block, "max_error_known_x": error, "scaled_residual": residual, "accelerate_solve_available": check[3] == "True", "measured_sink_error": abs(sink - expected_sink)})
            return int(sample[3]) / reps, sink

        rng = random.Random(metadata["seed"])
        for n, rhs in SHAPES:
            repetitions = {}
            for backend in BACKENDS:
                ns, _ = trial(backend, n, rhs, 8, "calibration")
                repetitions[backend] = max(1, min(200000, int(args.target_ms * 1e6 / max(ns, 1))))
            for block in range(args.blocks):
                order = list(BACKENDS)
                rng.shuffle(order)
                for backend in order:
                    reps = repetitions[backend]
                    ns, sink = trial(backend, n, rhs, reps, block)
                    rows.append({"n": n, "rhs": rhs, "block": block, "backend": backend, "reps": reps, "ns_per_call": ns, "sink": sink})
    summary = []
    for n, rhs in SHAPES:
        observations = [row for row in rows if (row["n"], row["rhs"]) == (n, rhs)]
        by_backend = {backend: {row["block"]: row["ns_per_call"] for row in observations if row["backend"] == backend} for backend in BACKENDS}
        ratios = [by_backend["native"][block] / by_backend["accelerate"][block] for block in range(args.blocks)]
        summary.append({"n": n, "rhs": rhs, **{backend + "_median_us": statistics.median(by_backend[backend].values()) / 1000 for backend in BACKENDS}, "native_over_accelerate_paired_median": statistics.median(ratios), "paired_min": min(ratios), "paired_max": max(ratios)})
    with (output / "timings.csv").open("w", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=rows[0].keys())
        writer.writeheader()
        writer.writerows(rows)
    (output / "metadata.json").write_text(json.dumps(metadata, indent=2) + "\n")
    (output / "correctness.json").write_text(json.dumps(checks, indent=2) + "\n")
    (output / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    for row in summary:
        print(f"n={row['n']:3}, rhs={row['rhs']}, native={row['native_median_us']:.3f} us, accelerate={row['accelerate_median_us']:.3f} us, auto={row['auto_median_us']:.3f} us, ratio={row['native_over_accelerate_paired_median']:.3f} [{row['paired_min']:.3f},{row['paired_max']:.3f}]")


if __name__ == "__main__":
    main()
