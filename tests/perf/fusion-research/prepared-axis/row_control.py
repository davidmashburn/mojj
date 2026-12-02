"""Compare the prior installed row kernel with the current wheel in adjacent CPU-time samples."""
import csv
from pathlib import Path
import statistics
import sys
from time import perf_counter_ns, thread_time_ns

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from timing import PRODUCERS, SHAPES, load_frozen, operands, sentence


def compare(current, prior, output):
    sys.path.insert(0, str(current))
    import mojj

    frozen = load_frozen(prior)
    assert Path(mojj.__file__).resolve().is_relative_to(current)
    assert mojj._native.library._handle != frozen._native.library._handle
    with output.open("w", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(("rows", "width", "producer", "block", "method", "repeats",
                         "elapsed_ns", "thread_cpu_ns", "checksum"))
        for r, c, n in SHAPES:
            for producer in PRODUCERS:
                source = sentence(np.sum, 1, producer)
                matrix, offset = operands((r, c), 1, producer)
                bindings = {"A": matrix}
                values = matrix
                if producer != "diff":
                    bindings["offset"] = offset
                    values = values + offset
                if producer != "add":
                    values = np.diff(values, axis=1)
                expected = np.sum(values, axis=1)
                calls = [(name, package.prepare(source)) for name, package in (("region", mojj), ("frozen", frozen))]
                for _, run in calls:
                    np.testing.assert_array_equal(run(**bindings).view(np.uint64), expected.view(np.uint64))
                indices = [i % r for i in range(n * 2)]
                target = sum(expected[i] for i in indices)
                ratios = []
                for block in range(32):
                    times = {}
                    for method, run in (calls if block % 2 == 0 else reversed(calls)):
                        checksum = 0.
                        start = perf_counter_ns()
                        cpu_start = thread_time_ns()
                        for index in indices:
                            checksum += run(**bindings)[index]
                        cpu = thread_time_ns() - cpu_start
                        wall = perf_counter_ns() - start
                        assert checksum == target
                        times[method] = cpu
                        writer.writerow((r, c, producer, block, method, len(indices), wall, cpu, checksum))
                    ratios.append(times["region"] / times["frozen"])
                print(r, c, producer, round(statistics.median(ratios), 3))


if __name__ == "__main__":
    compare(*(Path(p).resolve() for p in sys.argv[1:]))
