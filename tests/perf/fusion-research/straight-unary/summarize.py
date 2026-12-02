"""Validate counterbalanced blocks and summarize paired CPU or wall times."""
import argparse
import csv
import gzip
from collections import defaultdict
from pathlib import Path
from statistics import median


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("samples", type=Path)
    parser.add_argument("--wall", action="store_true")
    args = parser.parse_args()
    metric = "total_ns" if args.wall else "cpu_ticks"
    by_block = defaultdict(dict)
    with gzip.open(args.samples, "rt") as samples:
        for row in csv.DictReader(samples):
            key = (row["source"], int(row["n"]), int(row["seed"]), int(row["domain"]), int(row["block"]))
            schedule = int(row["schedule"])
            assert schedule not in by_block[key]
            by_block[key][schedule] = row
    times = defaultdict(list)
    for (source, size, seed, domain, block), schedules in by_block.items():
        assert set(schedules) == set(range(6))
        assert len({r["sink"] for r in schedules.values()}) == 1
        assert len({r["reps"] for r in schedules.values()}) == 1
        for schedule, row in schedules.items():
            times[source, size, seed, domain, schedule].append(int(schedules[2][metric]) / int(row[metric]))
    print("source,n,seed,domain,schedule,checked_time_over_schedule")
    for (source, size, seed, domain, schedule), samples in sorted(times.items()):
        assert len(samples) == 12
        print(source, size, seed, domain, schedule, f"{median(samples):.4f}", sep=",")


if __name__ == "__main__":
    main()
