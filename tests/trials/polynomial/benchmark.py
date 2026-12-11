#!/usr/bin/env python3
"""Build once, run scalar timing samples, and retain CSV plus an honest summary."""

import argparse
import csv
from datetime import datetime, timezone
import hashlib
import io
from pathlib import Path
import platform
import statistics
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FLAGS = ("--fp-mode", "contract=off", "-O3", "-I", "src")


def summarize(rows):
    lines = ["Median ns/operation (extract/derivative include result consumption):"]
    for case in ("difference", "near-root"):
        groups = {}
        for row in rows:
            if row["case"] == case:
                groups.setdefault((row["arm"], int(row["count"])), []).append(int(row["total_ns"]))
        medians = {key: statistics.median(values) for key, values in groups.items()}
        preparation_key = next(key for key in medians if key[0] == "extract")
        preparation = medians[preparation_key] / preparation_key[1]
        derivative_key = next(key for key in medians if key[0] == "derivative")
        derivative = medians[derivative_key] / derivative_key[1]
        lines.append(f"{case}: cold_single_use_ns={medians['cold', 1]:.0f}; extraction_ns={preparation:.1f}; derivative_ns={derivative:.1f}")
        error = next(float(row["sink"]) for row in rows if row["case"] == case and row["arm"] == "horner_abs_error")
        lines.append(f"  maximum absolute Horner/source discrepancy over benchmark inputs: {error:.8g}; hand/source discrepancy: 0")
        break_even = None
        for count in sorted(count for arm, count in medians if arm == "source"):
            source, horner, hand = (medians[arm, count] for arm in ("source", "horner", "hand"))
            lines.append(f"  batch={count}: source={source/count:.2f}, horner={horner/count:.2f}, hand={hand/count:.2f}")
            if break_even is None and preparation + horner < source:
                break_even = count
        lines.append(f"  first sampled reuse count paying for extraction: {break_even or 'none'}")
    lines += ["Cold timing is one observation per case; short batches are timer-limited.",
              "Break-even compares median extraction + median Horner batch with median source batch; it is not an exact crossover.",
              "See the correctness trial for numerical errors: the near-root arms have different accuracy."]
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True, help="CSV evidence path; summary uses the same stem")
    parser.add_argument("--reps", type=int, default=200)
    parser.add_argument("--rounds", type=int, default=7)
    args = parser.parse_args()
    if args.reps < 1 or args.rounds < 1:
        parser.error("--reps and --rounds must be positive")
    with tempfile.TemporaryDirectory(prefix="mojj-polynomial-bench-") as scratch:
        binary = Path(scratch) / "benchmark"
        subprocess.run(["pixi", "run", "mojo", "build", *FLAGS, str(HERE / "benchmark.mojo"), "-o", str(binary)], cwd=ROOT, check=True)
        result = subprocess.run([str(binary), str(args.reps), str(args.rounds)], cwd=ROOT, capture_output=True, text=True, check=True)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(result.stdout)
    rows = list(csv.DictReader(io.StringIO(result.stdout)))
    version = subprocess.check_output(["pixi", "run", "mojo", "--version"], cwd=ROOT, text=True).strip()
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    sources = [ROOT / "src/mojj/polynomial.mojo", HERE / "cases.mojo", HERE / "benchmark.mojo"]
    hashes = "\n".join(f"sha256 {path.relative_to(ROOT)} {hashlib.sha256(path.read_bytes()).hexdigest()}" for path in sources)
    summary = f"captured={datetime.now(timezone.utc).isoformat()}\n{platform.platform()}\n{version}\nHEAD={head}; working-tree polynomial sources\nflags={' '.join(FLAGS)}; preparation_reps={args.reps}; rounds={args.rounds}\n{hashes}\n\n{summarize(rows)}\n"
    args.output.with_suffix(".txt").write_text(summary)
    print(summary, end="")
    print(f"CSV: {args.output}")


if __name__ == "__main__":
    main()
