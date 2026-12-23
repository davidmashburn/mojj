"""Validate one complete timing run and report paired replay/eager ratios."""
from __future__ import annotations

import csv
from itertools import product
from pathlib import Path
from statistics import median
import sys


def summarize(path: Path) -> None:
    groups = tuple(product(("0", "1"), ("finite", "early", "late"), (128, 8192, 65536)))
    remaining = set(product(groups, range(12)))
    ratios = {key: {"ns": [], "cpu": []} for key in groups}
    with path.open(newline="") as source:
        reader = csv.DictReader(source)
        if reader.fieldnames != "mean,case,length,block,reps,eager_ns,replay_ns,eager_cpu,replay_cpu".split(","):
            raise ValueError("unexpected timing columns")
        for row in reader:
            key = row["mean"], row["case"], int(row["length"])
            cell = key, int(row["block"])
            if cell not in remaining or None in row or int(row["reps"]) * key[2] != 262144:
                raise ValueError(f"unexpected or duplicate measurement at line {reader.line_num}")
            remaining.remove(cell)
            for unit, samples in ratios[key].items():
                eager, replay = int(row["eager_" + unit]), int(row["replay_" + unit])
                if min(eager, replay) <= 0:
                    raise ValueError("nonpositive elapsed time")
                samples.append(replay / eager)
    if remaining:
        raise ValueError(f"{len(remaining)} missing pairs")
    print(path.name, "median replay/eager and range of 12 pairs")
    for (mean, case, length), series in ratios.items():
        for unit, samples in series.items():
            print("mean" if mean == "1" else "sum", case, length, unit,
                  f"{median(samples):.3f} [{min(samples):.3f}, {max(samples):.3f}]")


if __name__ == "__main__":
    paths = [Path(arg) for arg in sys.argv[1:]]
    if not paths:
        paths = [Path(__file__).with_name(name) for name in ("m4-default.csv", "m4-off.csv")]
    for path in paths:
        summarize(path)
