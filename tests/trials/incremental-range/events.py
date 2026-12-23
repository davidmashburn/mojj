"""Summarize paired publications, including snapshot and log construction."""
import argparse
import csv
import gzip
from collections import defaultdict
from math import ceil
from pathlib import Path
from statistics import median

from report import REPEATS, SAMPLES

FIELDS = "trial width n edits span sample repeats scan_ns compare_ns touched_ns setup_ns".split()


def cases():
    for trial in range(2):
        for edits in (1, 4):
            yield trial, 64, 5, edits, 5
        for width, n in ((64, 4096), (1024, 1048576)):
            yield trial, width, n, 1, n
            for divisor in (1024, 64, 4):
                edits = n // divisor
                for span in (n, edits // 2):
                    yield trial, width, n, edits, span


def read(stream):
    rows = csv.reader(stream)
    if next(rows, None) != FIELDS:
        raise ValueError("wrong publication header")
    groups = defaultdict(dict)
    expected = set(cases())
    for line, row in enumerate(rows, 2):
        trial, width, n, edits, span, sample, repeats, scan, compare, touched, setup = map(int, row)
        key = (trial, width, n, edits, span)
        if key not in expected or sample not in range(SAMPLES) or sample in groups[key]:
            raise ValueError(f"unexpected or duplicate sample at line {line}")
        if repeats != REPEATS[n] or min(scan, compare, touched, setup) <= 0:
            raise ValueError(f"wrong repeats or nonpositive measurement at line {line}")
        groups[key][sample] = (scan, compare, touched, setup)
    if expected != groups.keys() or any(len(group) != SAMPLES for group in groups.values()):
        raise ValueError("incomplete publication grid")
    return groups


def summarize(groups):
    for key in cases():
        rows = list(groups[key].values())
        for column, method in enumerate(("compare", "touched"), 1):
            saving = median((r[0] - r[column]) / REPEATS[key[2]] for r in rows)
            setup = median(r[-1] for r in rows)
            yield (*key, method, round(median(r[0] / r[column] for r in rows), 4),
                   sum(r[0] > r[column] for r in rows),
                   ceil(setup / saving) if saving > 0 else "-")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("file", type=Path)
    path = parser.parse_args().file
    opener = gzip.open if path.suffix == ".gz" else open
    with opener(path, "rt", newline="") as data:
        report = read(data)
    print("trial,width,n,edits,span,method,median_scan_over_method,wins,recover_setup")
    for result in summarize(report):
        print(*result, sep=",")
