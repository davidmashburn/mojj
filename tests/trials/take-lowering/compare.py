"""Run two compiled slices.mojo binaries in alternating order."""

import argparse
import csv
from pathlib import Path
from statistics import median
import subprocess
import sys


def sample(binary):
    outputs = {}
    result = subprocess.run([binary.resolve()], text=True, capture_output=True, check=True)
    for line in result.stdout.splitlines():
        case, width, ns = line.split()
        key = case, int(width)
        if key in outputs or int(ns) <= 0:
            raise ValueError(f"Invalid measurement: {line}")
        outputs[key] = int(ns)
    expected = {(f"{dtype}-{op}", width) for dtype in ("Bool", "Int64", "Float64")
                for op in ("take", "pad", "drop") for width in (4, 256)}
    if outputs.keys() != expected:
        raise ValueError(f"Unexpected cases: {outputs.keys() ^ expected}")
    return outputs


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    args = parser.parse_args()
    writer = csv.writer(sys.stdout, lineterminator="\n")
    writer.writerow(["pair", "case", "width", "before_ns", "after_ns"])
    pairs = []
    for index in range(12):
        order = [args.before, args.after]
        if index % 2:
            order.reverse()
        first, second = map(sample, order)
        before, after = (second, first) if index % 2 else (first, second)
        pairs.append((before, after))
        for key in sorted(before):
            writer.writerow([index + 1, *key, before[key], after[key]])
    for key in sorted(pairs[0][0]):
        old, new = zip(*[(a[key], b[key]) for a, b in pairs])
        wins = sum(b < a for a, b in zip(old, new))
        print(*key, median(old), median(new), wins, file=sys.stderr)


if __name__ == "__main__":
    main()
