"""Measure prepared named-input borrowing against the same axis kernel with owned inputs."""
import argparse
import csv
import gc
import importlib.util
import inspect
import random
import statistics
import sys
from pathlib import Path
from time import perf_counter_ns, thread_time_ns
from unittest.mock import patch

import numpy as np


def load_install(directory, name):
    package = directory.resolve() / "mojj"
    spec = importlib.util.spec_from_file_location(
        name, package / "__init__.py", submodule_search_locations=[str(package)]
    )
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    assert Path(module._native.library._name).resolve().parent == package
    return module


def owned_control(module, source):
    # Preserve the marker immediately before the arithmetic instructions.
    # Returning None prevents bind() from moving it before the input names.
    mark = module._arrays._lower_axis_reduction

    def mark_owned(instructions):
        mark(instructions)

    with patch.object(module._arrays, "_lower_axis_reduction", mark_owned):
        return module.prepare(source)


def make_cases(module, baseline, seed):
    rng = np.random.default_rng(seed)
    for layout, rows, columns in (("tiny", 2, 3), ("medium", 53, 137), ("large", 257, 513),
                                  ("strided", 257, 513), ("tall", 1024, 32)):
        for axis in (0, 1):
            for reducer, add, diff in (("sum", True, False), ("mean", False, True), ("prod", True, True)):
                shape = (rows, columns)
                values = rng.uniform(-.001, .001, shape)
                if reducer == "prod":
                    # Near-unit differences avoid early product underflow.
                    coordinates = np.arange(shape[axis], dtype=np.float64)
                    values += coordinates[None, :] if axis else coordinates[:, None]
                if layout == "strided":
                    storage = np.empty((rows, columns * 2), dtype=np.float64)
                    matrix = storage[::-1, ::2]
                    matrix[...] = values
                else:
                    matrix = values
                source = "A"
                arguments = {"A": matrix}
                if add:
                    source += " numpy.add v"
                    arguments["v"] = np.linspace(-.001, .001, columns)
                if diff:
                    source = f"numpy.diff axis {axis} {source}"
                source = f"numpy.{reducer} axis {axis} {source}"
                borrow = module.prepare(source)
                owned = baseline.prepare(source) if baseline else owned_control(module, source)
                # Check which entry point each prepared callable actually selects.
                for fn, step in ((owned, module._arrays.Step.NAME), (borrow, module._arrays.Step.AXIS_REGION)):
                    assert inspect.getclosurevars(fn).nonlocals["program"][0] == step
                expected = owned(**arguments)
                actual = borrow(**arguments)
                assert expected.dtype == actual.dtype and expected.shape == actual.shape
                assert expected.tobytes() == actual.tobytes() and np.all(np.isfinite(actual))
                start = perf_counter_ns()
                for fn in (borrow, owned, owned, borrow):
                    fn(**arguments)
                average = (perf_counter_ns() - start) / 4
                repeats = max(5, min(1200, int(4_000_000 / average)))
                indices = [i % expected.size for i in range(repeats)]
                checksum = 0.
                for index in indices:
                    checksum += float(expected[index])
                yield (layout, rows, columns, axis, reducer, source, arguments,
                       owned, borrow, indices, checksum)


def measure(function, arguments, indices, expected_checksum):
    checksum = 0.
    cpu_start = thread_time_ns()
    start = perf_counter_ns()
    for index in indices:
        checksum += float(function(**arguments)[index])
    elapsed = perf_counter_ns() - start
    cpu_elapsed = thread_time_ns() - cpu_start
    assert checksum == expected_checksum
    return elapsed / len(indices), cpu_elapsed / len(indices)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("installation", type=Path)
    parser.add_argument("--baseline-site", type=Path, help="Installed wheel with owned axis regions")
    parser.add_argument("--seed", type=int, default=4771)
    parser.add_argument("--blocks", type=int, default=9)
    args = parser.parse_args()
    if args.blocks < 1:
        parser.error("--blocks must be positive")
    module = load_install(args.installation, "_mojj_borrow")
    baseline = load_install(args.baseline_site, "_mojj_owned") if args.baseline_site else None
    if baseline:
        assert module._native.library._handle != baseline._native.library._handle
    cases = list(make_cases(module, baseline, args.seed))
    order = random.Random(args.seed)
    gc.disable()
    output = csv.writer(sys.stdout, lineterminator="\n")
    output.writerow(("seed", "block", "layout", "rows", "columns", "axis", "reducer", "source", "repeats",
                     "first", "owned_ns", "borrow_ns", "owned_cpu_ns", "borrow_cpu_ns"))
    for block in range(args.blocks):
        order.shuffle(cases)
        for layout, rows, columns, axis, reducer, source, arguments, owned, borrow, indices, checksum in cases:
            first_borrow = bool(order.randrange(2))
            pair = (borrow, owned) if first_borrow else (owned, borrow)
            samples = {owned: [], borrow: []}
            for fn in (*pair, *reversed(pair)):
                samples[fn].append(measure(fn, arguments, indices, checksum))
            owned_wall, owned_cpu = map(statistics.mean, zip(*samples[owned]))
            borrow_wall, borrow_cpu = map(statistics.mean, zip(*samples[borrow]))
            output.writerow((args.seed, block, layout, rows, columns, axis, reducer, source, len(indices),
                             "borrow" if first_borrow else "owned", owned_wall, borrow_wall, owned_cpu, borrow_cpu))


if __name__ == "__main__":
    main()
