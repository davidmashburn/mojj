"""Pack trial CSVs and report median paired ratios from each geometry, seed and mode."""

import argparse
import csv
import gzip
from collections import defaultdict
from pathlib import Path
from statistics import median

COLUMNS = ("suite", "mode", "seed", "case", "outer", "extent", "inner", "block", "arm", "reps", "ns")
SUITES = {"small": (0, 1, 2), "large": (0, 1, 2), "stream": (0, 1, 5),
          "holdout": (0, 1, 4), "public": (7, 1, 6)}


def pack(target, files):
    with gzip.open(target, "wt", newline="") as output:
        writer = csv.DictWriter(output, fieldnames=COLUMNS)
        writer.writeheader()
        for path in files:
            suite, mode, seed = path.stem.split("-")[-3:]
            if suite not in SUITES or mode not in {"default", "strict"}:
                raise ValueError(f"expected SUITE-MODE-SEED.csv, found {path}")
            with path.open() as source:
                for row in csv.DictReader(source):
                    writer.writerow(dict(suite=suite, mode=mode, seed=int(seed), **row))


def summarize(source):
    trials = defaultdict(dict)
    with gzip.open(source, "rt") as stream:
        for row in csv.DictReader(stream):
            key = tuple(row[k] for k in ("suite", "mode", "seed", "case", "outer", "extent", "inner", "block"))
            arm = int(row["arm"])
            if arm in trials[key]:
                raise ValueError(f"duplicate arm {key}, {arm}")
            trials[key][arm] = int(row["ns"]) / int(row["reps"])
    groups = defaultdict(list)
    for key, samples in trials.items():
        suite, mode, seed, case, outer, extent, inner, _ = key
        control, direct, third = SUITES[suite]
        if case.endswith("constant") and suite in {"small", "large", "stream"}:
            third = 3
        assert set(samples) == {control, direct, third}
        groups[key[:-1]].append((samples[control] / samples[direct], samples[control] / samples[third]))
    print("suite,mode,seed,case,outer,extent,inner,eager/direct,eager/third")
    for key, samples in sorted(groups.items()):
        assert len(samples) == 6, key
        a, b = zip(*samples)
        print(*key, f"{median(a):.3f}", f"{median(b):.3f}", sep=",")


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("archive", type=Path)
    cli.add_argument("input", type=Path, nargs="*", help="pack files ending in SUITE-MODE-SEED.csv")
    args = cli.parse_args()
    if args.input:
        pack(args.archive, args.input)
    summarize(args.archive)
