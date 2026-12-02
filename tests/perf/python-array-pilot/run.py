"""Measure the installed Python array pilot against its native component loops."""
import csv
import io
from pathlib import Path
import statistics
import subprocess
import sys
import tempfile
from time import perf_counter_ns

import numpy as np


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SOURCE = "numpy_sum axis 1 numpy_diff axis 1 A numpy_add offset"
CASES = ((2, 3, 1000), (128, 64, 100), (1024, 256, 8))


def build(work):
    binary = work / "kernels"
    subprocess.run(["pixi", "run", "mojo", "build", "--fp-mode", "contract=off",
                    "-I", "python", "-I", "src", str(HERE / "kernels.mojo"),
                    "-o", str(binary)], cwd=ROOT, check=True)
    subprocess.run(["pixi", "run", "uv", "build", "--wheel", "--python", sys.executable,
                    "--out-dir", str(work), "python"], cwd=ROOT, check=True)
    wheel, = work.glob("*.whl")
    target = work / "installed"
    subprocess.run(["pixi", "run", "uv", "pip", "install", "--python", sys.executable,
                    "--target", str(target), str(wheel)], cwd=ROOT, check=True)
    sys.path.insert(0, str(target))
    return binary


def measure(binary):
    import mojj as jj
    from mojj import _arrays, _native

    results = []
    evaluate = jj.prepare(SOURCE)
    for rows, cols, repeats in CASES:
        a = ((np.arange(rows * cols) % 29 - 14) / 8).reshape(rows, cols)
        offset = (np.arange(cols) % 7 - 3) / 4
        expected = np.sum(np.diff(a + offset, axis=1), axis=1)
        expected_sink = sum(expected[sample % rows] for sample in range(repeats))
        import_sink = sum(a[sample % rows, 0] + offset[0] for sample in range(repeats))
        arguments = {"A": a, "offset": offset}
        # Measure the real Python input and output adapters in isolation. Keep
        # a valid stand-in for the native result alive throughout the sample.
        descriptor = _native.ArrayResult(0, expected.ctypes.data, 1, rows, 0, 0)

        def adapters():
            owners, views = _arrays._inputs(np, ("A", "offset"), arguments)
            return _arrays._output(np, descriptor)

        calls = [
            ("python_prepared", lambda: evaluate(**arguments)),
            ("numpy", lambda: np.sum(np.diff(a + offset, axis=1), axis=1)),
            ("python_adapters", adapters),
        ]
        for _, call in calls:
            np.testing.assert_array_equal(call(), expected)
        for block in range(1, 8):
            native = subprocess.check_output([binary, *map(str, (rows, cols, repeats, block))], text=True)
            records = list(csv.DictReader(io.StringIO(native)))
            assert [r["method"] for r in records] == ["mojo_kernels", "mojo_input_copy"]
            for record in records:
                sink = import_sink if record["method"] == "mojo_input_copy" else expected_sink
                assert float(record["checksum"]) == sink
                results.append(record)
            order = block % len(calls)
            for method, call in calls[order:] + calls[:order]:
                checksum = 0.
                start = perf_counter_ns()
                for sample in range(repeats):
                    checksum += call()[sample % rows]
                elapsed = perf_counter_ns() - start
                assert checksum == expected_sink
                results.append(dict(method=method, rows=rows, cols=cols,
                                    repeats=repeats, block=block, elapsed_ns=elapsed, checksum=checksum))
    for block in range(1, 8):
        start = perf_counter_ns()
        for _ in range(1000):
            prepared = jj.prepare(SOURCE)
        elapsed = perf_counter_ns() - start
        np.testing.assert_array_equal(prepared(A=a, offset=offset), expected)
        results.append(dict(method="prepare_only", rows="", cols="", repeats=1000,
                            block=block, elapsed_ns=elapsed, checksum=""))
    return results


def main():
    with tempfile.TemporaryDirectory(prefix="mojj-array-bench-") as work:
        results = measure(build(Path(work)))
    with (HERE / "measurements.csv").open("w", newline="") as out:
        writer = csv.DictWriter(out, fieldnames=results[0], lineterminator="\n")
        writer.writeheader()
        writer.writerows(results)
    groups = {}
    for row in results:
        key = (row["method"], str(row["rows"]), str(row["cols"]))
        groups.setdefault(key, []).append(int(row["elapsed_ns"]) / int(row["repeats"]) / 1000)
    for key, samples in groups.items():
        print(*key, f"{statistics.median(samples):.3f} us")


if __name__ == "__main__":
    main()
