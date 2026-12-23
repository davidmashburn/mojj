"""Summarize paired end-to-end times for unordered edits, in ns per revision."""

import csv
import gzip
import sys
from collections import defaultdict
from math import ceil
from pathlib import Path
from statistics import median

HEADER = "trial,n,edits,span,sample,repeats,batch_ns,normalized_ns,touched_ns,setup_ns"
REPEATS = {5: 128, 4096: 8, 1048576: 1}
SAMPLES = 41


def workloads():
    yield 5, 1, 5
    yield 5, 4, 5
    for n in (4096, 1048576):
        yield n, 1, n
        for d in (1024, 64, 4):
            edits = n // d
            yield n, edits, n
            yield n, edits, edits // 2


def read(stream):
    rows = csv.reader(stream)
    if next(rows, None) != HEADER.split(","):
        raise ValueError("unexpected columns")
    data = defaultdict(dict)
    for row in rows:
        trial, n, k, span, sample, repeats, batch, ordered, touched, setup = map(int, row)
        blocks = data[n, k, span, trial]
        if sample in blocks or REPEATS.get(n) != repeats or min(batch, ordered, touched, setup) <= 0:
            raise ValueError(f"duplicate or invalid block {row}")
        blocks[sample] = (batch, ordered, touched, setup)
    if data.keys() != {(*case, trial) for case in workloads() for trial in range(2)}:
        raise ValueError("unexpected workload set")
    if any(blocks.keys() != set(range(SAMPLES)) for blocks in data.values()):
        raise ValueError("unexpected block set")
    return data


def summarize(data):
    for key, blocks in sorted(data.items()):
        repeats = REPEATS[key[0]]
        batch, ordered, touched, setup = zip(*blocks.values())
        savings = [b - t for b, t in zip(batch, touched)]
        gain = median(savings)
        breakeven = ceil(median(setup) * repeats / gain) if gain > 0 else "-"
        yield (*key, *(median(v) / repeats for v in (batch, ordered, touched)),
               sorted(touched)[95 * SAMPLES // 100] / repeats,
               sum(s > 0 for s in savings), sum(o > t for o, t in zip(ordered, touched)),
               breakeven)


if __name__ == "__main__":
    path = Path(sys.argv[1])
    with (gzip.open if path.suffix == ".gz" else open)(path, "rt", newline="") as stream:
        data = read(stream)
    print("n edits span trial batch normalized touched touched_p95 wins_batch wins_normalized break_even")
    for row in summarize(data):
        print(*row)
