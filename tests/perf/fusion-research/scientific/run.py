"""Run paired public-expression trials in serial and retain the raw CSV samples."""
import argparse
from collections import defaultdict
import csv
import gzip
import io
from itertools import product
import statistics
import subprocess
from pathlib import Path


SIZES = (31, 257, 4096, 32768)
PAIRED = {
    pattern.format(prefix + name)
    for pattern, prefix, name in product(
        ("numpy.diff of {}", "numpy.diff of (numpy.diff of {})"),
        ("numpy.", "scipy.special."),
        ("log1p", "cbrt", "i0"),
    )
}


def validate(rows, seed, sources, repetitions):
    paired = {}
    for row in rows:
        source, size, block = row["source"], int(row["n"]), int(row["block"])
        key = source, size, block
        schedules = paired.setdefault(key, {})
        schedule = int(row["schedule"])
        if schedule in schedules:
            raise ValueError(f"duplicate schedule in {key}")
        if (int(row["seed"]) != seed or size not in SIZES or block not in range(8)
                or int(row["reps"]) != max(24, repetitions // size)
                or int(row["total_ns"]) <= 0):
            raise ValueError(f"invalid measurement in {key}")
        schedules[schedule] = int(row["total_ns"]), int(row["sink"])
    if (len(paired) != sources * len(SIZES) * 8
            or len({k[0] for k in paired}) != sources
            or any(set(s) != set(range(4)) or len({sink for _, sink in s.values()}) != 1
                   for s in paired.values())):
        raise ValueError(f"incomplete pairs or unequal checksums for seed {seed}")
    return paired


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("seeds", type=int, nargs="+")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--sweep", action="store_true")
    mode.add_argument("--paired", action="store_true", help="use the paired.mojo driver")
    args = parser.parse_args()
    if len(set(args.seeds)) != len(args.seeds):
        parser.error("seeds must be distinct")
    binary = args.binary.resolve()
    ratios = defaultdict(list)
    with gzip.open(args.output, "wt") as output:
        writer = None
        for seed in args.seeds:
            command = [str(binary), str(seed)]
            if args.sweep:
                command.append("sweep")
            rows = csv.DictReader(io.StringIO(subprocess.check_output(command, text=True)))
            records = list(rows)
            if args.paired and {r["source"] for r in records} != PAIRED:
                raise ValueError("unexpected qualified word pairs")
            paired = validate(records, seed, 12 if args.paired else 16 if args.sweep else 6,
                              180000 if args.paired or args.sweep else 900000)
            if writer is None:
                writer = csv.DictWriter(output, fieldnames=rows.fieldnames)
                writer.writeheader()
            writer.writerows(records)
            for (source, size, _), schedules in paired.items():
                eager, expr, pull, rolling = (schedules[i][0] for i in range(4))
                ratios[source, size].append((eager / expr, pull / rolling))
    print("phrase,atoms,eager/expr,pull/rolling")
    for (source, size), pairs in ratios.items():
        public, reuse = (statistics.median(column) for column in zip(*pairs))
        print(f"{source},{size},{public:.3f},{reuse:.3f}")


if __name__ == "__main__":
    main()
