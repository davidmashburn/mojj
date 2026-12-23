"""Validate all matched samples, then print one row per trial and edit shape."""
import argparse
import csv
import gzip
from collections import defaultdict
from math import ceil
from pathlib import Path
from statistics import median

FIELDS = "trial width n k scattered sample repeats retained_bytes scan_ns index_ns setup_ns".split()
REPEATS = {5: 512, 4096: 16, 1048576: 1}
WIDTHS = (64, 256, 1024)
SAMPLES = 41


def cases():
    for trial in range(2):
        for width in WIDTHS:
            for n in REPEATS:
                yield trial, width, n, 1, 0
                if n != 5:
                    for k in (64, n // 16, n // 4):
                        for scattered in (0, 1):
                            yield trial, width, n, k, scattered
                yield trial, width, n, n, 0


def read(stream):
    rows = csv.reader(stream)
    if next(rows, None) != FIELDS:
        raise ValueError("wrong timing header")
    groups = defaultdict(dict)
    sizes = {}
    expected = set(cases())
    for line, row in enumerate(rows, 2):
        trial, width, n, k, scattered, sample, repeats, retained, scan, index, setup = map(int, row)
        key = (trial, width, n, k, scattered)
        if key not in expected or sample not in range(SAMPLES) or sample in groups[key]:
            raise ValueError(f"unexpected or duplicate sample at line {line}")
        if repeats != REPEATS[n] or min(retained, scan, index, setup) <= 0:
            raise ValueError(f"wrong repeats or nonpositive measurement at line {line}")
        if sizes.setdefault((width, n), retained) != retained:
            raise ValueError(f"inconsistent retained size at line {line}")
        groups[key][sample] = (scan, index, setup, retained)
    if expected != groups.keys() or any(len(group) != SAMPLES for group in groups.values()):
        raise ValueError("incomplete timing grid")
    return groups


def summarize(groups):
    for key in cases():
        _, _, n, _, _ = key
        rows = list(groups[key].values())
        repeats = REPEATS[n]
        saving = median((scan - index) / repeats for scan, index, _, _ in rows)
        setup = median(cold for _, _, cold, _ in rows)
        ratio = median(scan / index for scan, index, _, _ in rows)
        yield (*key, rows[0][-1], round(ratio, 4),
               sum(scan > index for scan, index, _, _ in rows),
               ceil(setup / saving) if saving > 0 else "-")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("file", type=Path)
    path = parser.parse_args().file
    opener = gzip.open if path.suffix == ".gz" else open
    with opener(path, "rt", newline="") as data:
        report = read(data)
    print("trial,width,n,k,scattered,bytes,median_scan_over_index,index_wins,recover_setup")
    for result in summarize(report):
        print(*result, sep=",")
