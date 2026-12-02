"""Record paired samples or summarize existing eager-to-fused timing ratios."""

import csv
import gzip
import statistics
import subprocess
import sys
from collections import defaultdict


def record(path, default, strict):
    with gzip.open(path, "wt", newline="") as file:
        writer = csv.writer(file)
        writer.writerow("mode seed case n block fused reps ns sink".split())
        for mode, exe, seed in (("default", default, 159), ("strict", strict, 862),
                                ("strict", strict, 159), ("default", default, 862)):
            output = subprocess.check_output([exe, str(seed)], text=True)
            rows = csv.reader(output.splitlines())
            assert next(rows) == "case n block fused reps ns sink".split()
            for row in rows:
                writer.writerow((mode, seed, *row))


def summarize(path):
    pairs = defaultdict(dict)
    with gzip.open(path, "rt", newline="") as file:
        for row in csv.DictReader(file):
            key = row["case"], int(row["n"]), row["mode"], int(row["seed"]), int(row["block"])
            assert row["fused"] not in pairs[key]
            pairs[key][row["fused"]] = row
    groups = defaultdict(list)
    for (case, n, mode, seed, _), arms in pairs.items():
        eager, fused = arms["False"], arms["True"]
        er, fr = int(eager["reps"]), int(fused["reps"])
        assert int(eager["sink"]) * fr == int(fused["sink"]) * er
        en, fn = int(eager["ns"]), int(fused["ns"])
        assert min(en, fn) >= 10000, "batch too short for the runtime clock"
        groups[case, n, mode, seed].append((en / er) / (fn / fr))
    ranges = defaultdict(list)
    for (case, n, _, _), ratios in groups.items():
        assert len(ratios) == 8
        ranges[case, n].append(statistics.median(ratios))
    print("case,n,min_paired_median,max_paired_median")
    for (case, n), medians in sorted(ranges.items()):
        assert len(medians) == 4
        print(f"{case},{n},{min(medians):.3f},{max(medians):.3f}")
    print(f"{len(pairs)} timing pairs", file=sys.stderr)


if __name__ == "__main__":
    if len(sys.argv) == 4:
        record(*sys.argv[1:])
    elif len(sys.argv) != 2:
        raise SystemExit("usage: samples.py FILE.csv.gz [DEFAULT_BINARY STRICT_BINARY]")
    summarize(sys.argv[1])
