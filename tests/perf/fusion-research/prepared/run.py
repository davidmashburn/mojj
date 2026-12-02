"""Compare complete installed prepare calls, excluding one-time preparation."""
import argparse
import csv
from pathlib import Path
import statistics
import subprocess
import sys
from time import perf_counter_ns
from unittest.mock import patch

HERE = Path(__file__).resolve().parent
SOURCE = "numpy_sum axis 1 numpy_diff axis 1 A numpy_add offset"
CASES = [(2, 3, 1500), (128, 64, 240), (53, 137, 260), (257, 513, 24), (1024, 256, 12)]


def sample(install, method, rows, width, repeats):
    import numpy as np
    sys.path.insert(0, str(install))
    import mojj as jj
    assert Path(jj.__file__).resolve().is_relative_to(install.resolve())
    if method == "forced_eager":
        # Omit only the private prepare-time rewrite; run the same public call.
        hook = "_lower_axis_reduction" if hasattr(jj._arrays, "_lower_axis_reduction") else "_lower_row_reduction"
        with patch.object(jj._arrays, hook, lambda _: None):
            fn = jj.prepare(SOURCE)
    else:
        fn = jj.prepare(SOURCE)
    matrix = ((np.arange(rows * width) % 29 - 14) / 8).reshape(rows, width)
    offset = (np.arange(width) % 7 - 3) / 4
    expected = np.diff(matrix + offset, axis=1).sum(axis=1)
    np.testing.assert_array_equal(fn(A=matrix, offset=offset).view(np.uint64), expected.view(np.uint64))
    start = perf_counter_ns()
    checksum = 0.
    for index in range(repeats):
        checksum += fn(A=matrix, offset=offset)[index % rows]
    elapsed = perf_counter_ns() - start
    assert checksum == sum(expected[index % rows] for index in range(repeats))
    print(elapsed, checksum)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("installed", type=Path)
    parser.add_argument("--frozen-eager", type=Path)
    parser.add_argument("--sample", nargs=4, metavar=("METHOD", "ROWS", "WIDTH", "REPEATS"))
    args = parser.parse_args()
    if args.sample:
        method, *dimensions = args.sample
        sample(args.installed, method, *map(int, dimensions))
        return
    methods = [("region", args.installed), ("forced_eager", args.installed)]
    if args.frozen_eager:
        methods.append(("frozen_eager", args.frozen_eager))
    with (HERE / "samples.csv").open("w", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(("rows", "width", "repeats", "block", "method", "elapsed_ns", "checksum"))
        for rows, width, repeats in CASES:
            samples = {method: [] for method, _ in methods}
            for block in range(7):
                k = block % len(methods)
                for method, install in methods[k:] + methods[:k]:
                    output = subprocess.check_output([
                        sys.executable, "-I", __file__, str(install.resolve()), "--sample",
                        method, str(rows), str(width), str(repeats),
                    ], text=True)
                    elapsed, checksum = output.split()
                    writer.writerow((rows, width, repeats, block + 1, method, elapsed, checksum))
                    samples[method].append(int(elapsed) / repeats / 1000)
            print(rows, width, {method: round(statistics.median(values), 3)
                                for method, values in samples.items()}, flush=True)


if __name__ == "__main__":
    main()
