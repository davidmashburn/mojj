"""Read measured cases, or regenerate them from default and strict Mojo binaries."""
import argparse
import csv
import gzip
import io
import statistics
import subprocess
from collections import defaultdict
from pathlib import Path

SEEDS = (701, 788, 834, 923, 974, 1007, 1076, 1117, 1188)
LENGTHS = (5, 1024, 8190, 65536, 524288)
PHRASES = ("numpy_sum of numpy_absolute", "numpy_mean of numpy_absolute")
COLUMNS = ("mode", "phrase", "seed", "n", "block", "fused", "reps", "ns", "cpu_ticks", "sink")


def write_samples(path, runners):
    with gzip.open(path, "wt", newline="") as out:
        writer = csv.DictWriter(out, COLUMNS, lineterminator="\n")
        writer.writeheader()
        for mode, binary in zip(("default", "strict"), runners, strict=True):
            for seed in SEEDS:
                proc = subprocess.run([binary.resolve(), str(seed)], check=True,
                                      capture_output=True, text=True)
                for row in csv.DictReader(io.StringIO(proc.stdout)):
                    writer.writerow(dict(mode=mode, **row))


def summarize(path):
    pairs = defaultdict(dict)
    with gzip.open(path, "rt", newline="") as source:
        for row in csv.DictReader(source):
            key = (row["mode"], row["phrase"], int(row["seed"]), int(row["n"]), int(row["block"]))
            pair = pairs[key]
            assert row["fused"] in {"False", "True"} and row["fused"] not in pair
            pair[row["fused"]] = row
    grouped = defaultdict(list)
    for mode in ("default", "strict"):
        for phrase in PHRASES:
            for seed in SEEDS:
                for length in LENGTHS:
                    ratios = []
                    for block in range(9):
                        pair = pairs.pop((mode, phrase, seed, length, block))
                        eager, compiled = pair["False"], pair["True"]
                        assert eager["reps"] == compiled["reps"] and eager["sink"] == compiled["sink"]
                        ratios.append(int(eager["ns"]) / int(compiled["ns"]))
                    group = "finite" if seed < 900 else (
                        "single NaN" if seed < 1000 else
                        "equal NaNs" if seed < 1100 else "distinct NaNs")
                    grouped[group, length].append(statistics.median(ratios))
    assert not pairs
    for (group, length), medians in grouped.items():
        print(f"{group:14} {length:7d}   {min(medians):.2f}–{max(medians):.2f}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("samples", type=Path)
    parser.add_argument("runners", type=Path, nargs="*", metavar="BINARY")
    args = parser.parse_args()
    if args.runners:
        if len(args.runners) != 2:
            parser.error("provide both default and strict binaries")
        write_samples(args.samples, args.runners)
    summarize(args.samples)
