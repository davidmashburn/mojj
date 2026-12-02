"""Measure the same public broadcast operations through two compiled trial drivers."""

import argparse
import csv
import itertools
import math
from pathlib import Path
import random
import subprocess

CASES = [
    ("small", (3, 1), (1, 4)),
    ("outer", (192, 1), (1, 257)),
    ("row_vector", (256, 257), (257,)),
    ("row_left", (257,), (256, 257)),
    ("column", (256, 257), (256, 1)),
    ("shared_inner", (17, 1, 223), (1, 23, 223)),
    ("repeated_blocks", (7, 5, 1, 1, 23), (1, 1, 11, 13, 23)),
    ("alternating", (7, 1, 11, 1, 3), (1, 5, 1, 13, 1)),
    ("padded", (1,) * 20 + (7, 1, 19), (1, 11, 1)),
    ("stride_one", (1, 1, 1, 1), (1, 1)),
    ("same", (64, 127), (64, 127)),
    ("holdout_0", (97, 1, 5, 29), (1, 17, 1, 1)),
    ("holdout_1", (2, 1, 3, 1, 5, 1), (1, 3, 1, 5, 1, 7)),
    ("holdout_2", (1, 512, 127), (9, 1, 127)),
    ("holdout_3", (129, 1, 1), (17, 37)),
    ("holdout_4", (3, 4), (1,)),
]


def measure(binary, a, b, reps, seed, op):
    args = [binary, ",".join(map(str, a)), ",".join(map(str, b)), str(reps), str(seed), op]
    ns, sink = subprocess.check_output(args, text=True).splitlines()[-1].split()
    return int(ns), sink


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--seed", type=int, default=979283)
    args = parser.parse_args()
    rng = random.Random(args.seed)
    binaries = {"base": args.baseline.resolve(), "new": args.candidate.resolve()}
    with args.output.open("w", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(["block", "name", "op", "first", "base_ns", "new_ns", "sink"])
        for block in range(5):
            tasks = list(itertools.product(CASES, ("add", "log")))
            rng.shuffle(tasks)
            for (name, a, b), op in tasks:
                rank = max(len(a), len(b))
                left = (1,) * (rank - len(a)) + a
                right = (1,) * (rank - len(b)) + b
                atoms = math.prod(max(x, y) for x, y in zip(left, right))
                reps = max(2, min(6000, 300_000 // atoms))
                seed = rng.randrange(100000)
                order = list(binaries)
                rng.shuffle(order)
                samples = {key: measure(binaries[key], a, b, reps, seed, op) for key in order}
                baseline, candidate = samples["base"], samples["new"]
                if baseline[1] != candidate[1]:
                    raise ValueError(f"different sinks for {name}, {op}, seed {seed}")
                writer.writerow([block, name, op, order[0], baseline[0], candidate[0], baseline[1]])


if __name__ == "__main__":
    main()
