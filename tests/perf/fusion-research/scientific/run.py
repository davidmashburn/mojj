"""Run paired public-expression trials in serial and retain the raw CSV samples."""
import argparse
from collections import defaultdict
import csv
import gzip
import io
import statistics
import subprocess
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("seeds", type=int, nargs="+")
    parser.add_argument("--sweep", action="store_true")
    args = parser.parse_args()
    binary = args.binary.resolve()
    ratios = defaultdict(list)
    with gzip.open(args.output, "wt") as output:
        writer = None
        for seed in args.seeds:
            command = [str(binary), str(seed)]
            if args.sweep:
                command.append("sweep")
            rows = csv.DictReader(io.StringIO(subprocess.check_output(command, text=True)))
            paired = {}
            for row in rows:
                key = row["source"], row["n"], row["block"]
                schedules = paired.setdefault(key, {})
                schedule = int(row["schedule"])
                if schedule in schedules:
                    raise ValueError(f"duplicate schedule in {key}")
                schedules[schedule] = int(row["total_ns"]), row["sink"]
                if writer is None:
                    writer = csv.DictWriter(output, fieldnames=rows.fieldnames)
                    writer.writeheader()
                writer.writerow(row)
            expected_pairs = (16 if args.sweep else 6) * 4 * 8
            if len(paired) != expected_pairs or any(
                set(s) != set(range(4)) or len({sink for _, sink in s.values()}) != 1
                for s in paired.values()
            ):
                raise ValueError(f"incomplete pairs or unequal checksums for seed {seed}")
            for (source, size, _), schedules in paired.items():
                eager, expr, pull, rolling = (schedules[i][0] for i in range(4))
                ratios[source, size].append((eager / expr, pull / rolling))
    print("phrase,atoms,eager/expr,pull/rolling")
    for (source, size), pairs in ratios.items():
        public, reuse = (statistics.median(column) for column in zip(*pairs))
        print(f"{source},{size},{public:.3f},{reuse:.3f}")


if __name__ == "__main__":
    main()
