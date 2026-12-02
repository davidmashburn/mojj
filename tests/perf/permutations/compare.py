"""Run a paired comparison of two builds of trial.mojo and verify their sinks."""

import argparse
import csv
from pathlib import Path
import statistics
import subprocess
import sys


CASES = (
    ("empty", "47,0,11", "2,0,1", 2048),
    ("identity", "17,31", "0,1", 256),
    ("small", "7,11", "1,0", 512),
    ("square", "127,127", "1,0", 8),
    ("rectangle", "257,509", "1,0", 3),
    ("three-axes", "11,17,29", "1,2,0", 32),
    ("singleton-axes", "7,1,1,3,17", "1,3,2,0,4", 128),
)


def measure(binary, dims, order, reps, seed):
    output = subprocess.check_output([binary, dims, order, str(reps), str(seed)], text=True)
    return [int(x) for x in output.split()]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    binaries = [args.baseline.resolve(), args.candidate.resolve()]
    with args.output.open("w", newline="") as file:
        rows = csv.writer(file, lineterminator="\n")
        rows.writerow(("case", "shape", "axis_order", "block", "reps", "seed", "base_ns", "candidate_ns", "sink"))
        for name, dims, order, reps in CASES:
            ratios = []
            for block in range(8):
                seed = 157 + 37 * block
                slots = (0, 1) if block % 2 == 0 else (1, 0)
                samples = {i: measure(binaries[i], dims, order, reps, seed) for i in slots}
                (before, sink), (after, other_sink) = samples[0], samples[1]
                if sink != other_sink or min(before, after) < 10_000:
                    sys.exit(f"invalid comparison for {name} block {block}: {samples}")
                rows.writerow((name, dims, order, block, reps, seed, before, after, sink))
                ratios.append(before / after)
            print(f"{name}: {statistics.median(ratios):.2f}x (range {min(ratios):.2f}–{max(ratios):.2f})")


if __name__ == "__main__":
    main()
