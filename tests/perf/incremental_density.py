"""Validate the matched density sweep and report paired savings by workload."""

import csv
import gzip
import sys
from collections import defaultdict
from itertools import product
from pathlib import Path
from statistics import median


def read(path):
    groups = defaultdict(dict)
    reader = csv.DictReader(path)
    batch, = set(reader.fieldnames or ()) & {"owned_ns", "borrowed_ns"}
    for row in reader:
        trial, n, k, scattered, sample, repeats, retained, elapsed, delta, setup = (
            int(row[key]) for key in (
                "trial", "n", "k", "scattered", "sample", "repeats",
                "retained_bytes", batch, "delta_ns", "setup_ns",
            )
        )
        blocks = groups[n, scattered, k, trial]
        if sample in blocks or min(elapsed, delta, setup, retained) <= 0:
            raise ValueError(f"duplicate sample or invalid measurement: {row}")
        if repeats != (16 if n == 4096 else 1):
            raise ValueError(f"unexpected revision count: {row}")
        blocks[sample] = (elapsed - delta, setup, repeats, retained)

    expected = {
        (n, scattered, n >> power, trial)
        for n, scattered, power, trial in product(
            (4096, 1048576), range(2), range(1, 7), range(2)
        )
    }
    if groups.keys() != expected:
        raise ValueError("incomplete or unexpected workload")
    for key, blocks in groups.items():
        if blocks.keys() != set(range(41)):
            raise ValueError(f"incomplete or unexpected samples for {key}")
    return groups


def report(groups):
    print("n scattered k trial retained_bytes delta_wins median_saved_ns/revision setup_revisions")
    for key, blocks in sorted(groups.items()):
        savings, setup, repeats, retained = zip(*blocks.values())
        if len(set(retained)) != 1:
            raise ValueError(f"retained size changed during {key}")
        gain = median(savings)
        cost = median(setup) * repeats[0]
        recovery = (cost + gain - 1) // gain if gain > 0 else "-"
        print(*key, retained[0], sum(s > 0 for s in savings), gain / repeats[0], recovery)


if __name__ == "__main__":
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).with_name(
        "incremental-density-m4.csv"
    )
    opener = gzip.open if path.suffix == ".gz" else open
    with opener(path, "rt", newline="") as stream:
        report(read(stream))
