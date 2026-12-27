"""Check recorded result bits and summarize paired process timings."""

import csv
import gzip
import math
import sys
from itertools import product
from pathlib import Path
from statistics import median

REVISIONS = ("d5a2666", "becc4d1")
ROUNDS = range(5)
CASES = ("rms_halve", "sum_square_double", "sum_abs_reciprocal",
         "sum_square_control", "conflicting_nan_square_double")
LENGTHS = (16, 8192, 65536)


def records(directory):
    for run in ROUNDS:
        order = REVISIONS if run % 2 == 0 else REVISIONS[::-1]
        for revision in order:
            with (directory / revision / f"{run}.csv").open() as stream:
                for line in stream:
                    yield f"{revision},{run},{line}"


def summarize(lines):
    bits, times = {}, {}
    for revision, run, kind, case, size, slot, *data in csv.reader(lines):
        key = (revision, int(run), case, int(size), int(slot))
        if kind == "bits":
            value, = data
            if key in bits or not 0 <= int(value) < 2**64:
                raise ValueError(key)
            bits[key] = int(value)
        elif kind == "time":
            reps, ns = data
            if (key in times or int(reps) < 17 or int(reps) % 17
                    or not math.isfinite(float(ns)) or float(ns) <= 0):
                raise ValueError(key)
            times[key] = float(ns)
        else:
            raise ValueError(kind)

    for table, slots in ((bits, 17), (times, 9)):
        if table.keys() != set(product(REVISIONS, ROUNDS, CASES, LENGTHS, range(slots))):
            raise ValueError("Incomplete or unexpected sample set")
    for (rev, run, case, size, variant), value in bits.items():
        if value != bits[REVISIONS[0], 0, case, size, variant]:
            raise ValueError(("result mismatch", rev, run, case, size, variant))

    print("case,length,before_ns,after_ns,ratio,min_ratio,max_ratio")
    for size, case in product(LENGTHS, CASES):
        before, after = [
            [median(times[rev, run, case, size, i] for i in range(9)) for run in ROUNDS]
            for rev in REVISIONS
        ]
        ratios = [a / b for a, b in zip(before, after)]
        a, b = median(before), median(after)
        print(f"{case},{size},{a:.2f},{b:.2f},{a/b:.3f},{min(ratios):.3f},{max(ratios):.3f}")


if __name__ == "__main__":
    if len(sys.argv) == 1:
        with gzip.open(Path(__file__).with_suffix(".csv.gz"), "rt") as archive:
            summarize(archive)
    else:
        summarize(records(Path(sys.argv[1])))
