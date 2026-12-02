"""Regenerate or summarize paired native timings from both floating-point modes."""
import argparse
import csv
import gzip
import io
import statistics
import subprocess
from collections import defaultdict
from pathlib import Path

SEEDS = (641, 777, 856)
SHAPES = {(0, 1), (2, 6), (3, 595), (2, 32640), (4, 64923), (64, 32864), (64, 0)}
PHRASES = {
    "(numpy_subtract bind 1.0) of (10.0 bind numpy_multiply)": "affine",
    "numpy_absolute of (numpy_sqrt of numpy_absolute)": "roots",
    "numpy_cos of (numpy_absolute of numpy_sin)": "trig",
    "scipy_special_expit of (numpy_add bind 0.25)": "odds",
}
BLOCKS = 6
COLUMNS = ("mode", "phrase", "seed", "rank", "n", "block", "schedule", "reps", "ns", "cpu_ticks", "sink")


def measure(path, runners):
    with gzip.open(path, "wt", newline="") as out:
        writer = csv.DictWriter(out, COLUMNS, lineterminator="\n")
        writer.writeheader()
        for i, seed in enumerate(SEEDS):
            modes = list(zip(("default", "strict"), runners, strict=True))
            for mode, runner in modes[::1 if i % 2 == 0 else -1]:
                process = subprocess.run([runner.resolve(), str(seed), str(BLOCKS)], check=True,
                                         text=True, capture_output=True)
                for row in csv.DictReader(io.StringIO(process.stdout)):
                    writer.writerow(dict(mode=mode, **row))


def summarize(path):
    groups = defaultdict(dict)
    with gzip.open(path, "rt", newline="") as source:
        for row in csv.DictReader(source):
            key = (row["mode"], row["phrase"], int(row["rank"]), int(row["n"]),
                   int(row["seed"]), int(row["block"]))
            schedule = int(row["schedule"])
            assert schedule not in groups[key]
            groups[key][schedule] = row
    for phrase, label in PHRASES.items():
        for rank, n in sorted(SHAPES):
            speed, direct = [], []
            for mode in ("default", "strict"):
                for seed in SEEDS:
                    eager_ratios, direct_ratios = [], []
                    for block in range(BLOCKS):
                        sample = groups.pop((mode, phrase, rank, n, seed, block))
                        assert sample.keys() == {0, 1, 2}
                        assert len({r["sink"] for r in sample.values()}) == 1
                        assert len({r["reps"] for r in sample.values()}) == 1
                        eager, public, kernel = [int(sample[k]["ns"]) for k in range(3)]
                        eager_ratios.append(eager / public)
                        direct_ratios.append(public / kernel)
                    speed.append(statistics.median(eager_ratios))
                    direct.append(statistics.median(direct_ratios))
            print(f"{label:6} {rank:3d} {n:6d}  {min(speed):5.2f}–{max(speed):5.2f}  "
                  f"{min(direct):5.2f}–{max(direct):5.2f}")
    assert not groups


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("samples", type=Path)
    parser.add_argument("runners", type=Path, nargs="*")
    args = parser.parse_args()
    if args.runners:
        if len(args.runners) != 2:
            parser.error("pass both the default and strict Mojo binaries")
        measure(args.samples, args.runners)
    summarize(args.samples)
