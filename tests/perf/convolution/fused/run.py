"""From the repository root, run with Python 3 and NumPy installed."""
import csv
import statistics
import subprocess
from pathlib import Path

import sys

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
BUILD = ROOT / "build/perf/convolution/fused"
TRIAL = BUILD / "trial"
CASES = [(n, k) for n in (32, 1024, 8192) for k in (3, 7, 15)]


def call(*args):
    return subprocess.check_output([TRIAL, *map(str, args)], text=True)


def check(n, k):
    data = ((np.arange(n) * 7 + 3) % 31 - 15) / 8
    kernel = ((np.arange(k) * 5 + 2) % 17 - 7) / 4
    # Signal-first windows have no placements if k > n. NumPy swaps inputs.
    expected = np.convolve(data, kernel, "valid") if n >= k else np.empty(0)
    values = iter(call("check", n, k).splitlines())
    for impl in ("phrase", "eager", "direct"):
        assert next(values) == f"1 {expected.size}", (impl, n, k)
        actual = [float(next(values)) for _ in expected]
        np.testing.assert_array_equal(actual, expected)
    assert next(values, None) is None


def check_sink(n, k, reps, observed):
    signal = ((np.arange(n) * 7 + 3) % 31 - 15) / 8
    kernel = ((np.arange(k) * 5 + 2) % 17 - 7) / 4
    first = np.convolve(signal[:k], kernel, "valid").item()
    cycles, tail = divmod(reps, 7)
    increments = cycles * 21 + tail * (tail - 1) // 2
    assert observed == reps * first + increments * kernel[-1], (n, k, reps, observed)


def main():
    BUILD.mkdir(parents=True, exist_ok=True)
    subprocess.run(["pixi", "run", "mojo", "build", "--fp-mode", "contract=off",
                    "-I", "src", HERE / "trial.mojo", "-o", TRIAL], cwd=ROOT, check=True)
    for n, k in [(0, 3), (2, 3), (3, 3), (8, 1), *CASES]:
        check(n, k)
    assert subprocess.run([TRIAL, "check", "4", "0"], capture_output=True).returncode != 0
    if "--check-only" in sys.argv:
        return
    rows = []
    for n, k in CASES:
        paths = ("eager", "phrase", "direct")
        elapsed = {path: [] for path in paths}
        for sample in range(7):
            for impl in paths[sample % 3:] + paths[:sample % 3]:
                reps = max(2, 20000 // n) if impl == "eager" else max(10, 8000000 // (n * k))
                duration, checksum = call(impl, n, k, reps).split(",")
                check_sink(n, k, reps, float(checksum))
                ns = int(duration) / reps
                elapsed[impl].append(ns)
                rows.append((n, k, sample + 1, impl, reps, duration, float(checksum)))
        print(n, k, *(round(statistics.median(v)) for v in elapsed.values()))
    with (HERE / "measurements.csv").open("w", newline="") as out:
        writer = csv.writer(out, lineterminator="\n")
        writer.writerow(("n", "k", "sample", "implementation", "reps", "total_ns", "checksum"))
        writer.writerows(rows)


if __name__ == "__main__":
    main()
