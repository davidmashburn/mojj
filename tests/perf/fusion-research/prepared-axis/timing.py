"""Time installed prepared calls with identical operands and checked live results."""
import argparse
import csv
import importlib.util
from itertools import permutations
from pathlib import Path
import statistics
import subprocess
import sys
from time import perf_counter_ns
from unittest.mock import patch

import numpy as np


SHAPES = ((2, 3, 450), (53, 137, 70), (257, 513, 8), (1024, 32, 16))
REDUCERS = (np.sum, np.mean, np.prod)
PRODUCERS = ("add", "diff", "both")


def operands(shape, axis, producer):
    rows, width = shape
    i, j = np.indices(shape, dtype=np.float64)
    matrix = 1. + ((3. * i + 7. * j) % 17. - 8.) / 512.
    if producer != "add":
        matrix += (i if axis == 0 else j)
    return matrix, ((np.arange(width) % 7) - 3.) / 512.


def sentence(reducer, axis, producer):
    operand = "A numpy_add offset" if producer != "diff" else "A"
    if producer != "add":
        operand = f"numpy_diff axis {axis} {operand}"
    return f"numpy_{reducer.__name__} axis {axis} {operand}"


def sample(jj, reducer, axis, producer, matrix, offset, repeats, eager):
    phrase = sentence(reducer, axis, producer)
    value = matrix if producer == "diff" else matrix + offset
    if producer != "add":
        value = np.diff(value, axis=axis)
    expected = reducer(value, axis=axis)
    bindings = {"A": matrix}
    if producer != "diff":
        bindings["offset"] = offset
    if eager:
        with patch.object(jj._arrays, "_lower_axis_reduction", lambda _: None):
            run = jj.prepare(phrase)
    else:
        run = jj.prepare(phrase)
    np.testing.assert_array_equal(run(**bindings).view(np.uint64), expected.view(np.uint64))
    checksum = 0.
    indices = [i % len(expected) for i in range(repeats)]
    start = perf_counter_ns()
    for i in indices:
        checksum += run(**bindings)[i]
    elapsed = perf_counter_ns() - start
    assert checksum == sum(expected[i] for i in indices)
    return elapsed, checksum


def load_frozen(installation):
    package = installation / "mojj"
    name = "_mojj_frozen_row"
    spec = importlib.util.spec_from_file_location(name, package / "__init__.py",
                                                  submodule_search_locations=[str(package)])
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    assert Path(module._native.library._name).resolve().is_relative_to(installation)
    return module


def sweep(install, block, prior_install):
    sys.path.insert(0, str(install))
    import mojj

    assert Path(mojj.__file__).resolve().is_relative_to(install)
    frozen = load_frozen(prior_install) if prior_install is not None else None
    if frozen:
        assert mojj._native.library._handle != frozen._native.library._handle
    writer = csv.writer(sys.stdout, lineterminator="\n")
    cases = [(r, c, n, axis, reducer, producer)
             for r, c, n in SHAPES for axis in (0, 1) for reducer in REDUCERS for producer in PRODUCERS]
    # Stable case IDs keep method order independent of case rotation.
    start = (block * 13) % len(cases)
    cases = list(enumerate(cases))
    for case_id, (r, c, n, axis, reducer, producer) in cases[start:] + cases[:start]:
        matrix, offset = operands((r, c), axis, producer)
        methods = ["region", "eager"]
        if frozen and reducer is np.sum and axis == 1:
            methods.append("frozen")
            n *= 3
        orders = list(permutations(methods))
        for method in orders[(case_id + block) % len(orders)]:
            library = frozen if method == "frozen" else mojj
            elapsed, checksum = sample(library, reducer, axis, producer, matrix, offset, n, method == "eager")
            writer.writerow((block, r, c, axis, reducer.__name__, producer, method, n, elapsed, checksum))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("installed", type=Path)
    parser.add_argument("--output", type=Path, default=Path(__file__).with_name("samples.csv"))
    parser.add_argument("--frozen-row-wheel", type=Path)
    parser.add_argument("--blocks", type=int, default=7)
    parser.add_argument("--worker", type=int)
    args = parser.parse_args()
    if args.worker is not None:
        sweep(args.installed.resolve(), args.worker, args.frozen_row_wheel.resolve() if args.frozen_row_wheel else None)
        return
    with args.output.open("w", newline="") as out:
        out.write("block,rows,width,axis,consumer,producer,method,repeats,elapsed_ns,checksum\n")
        out.flush()
        for block in range(args.blocks):
            command = [sys.executable, "-I", __file__, str(args.installed.resolve()), "--worker", str(block)]
            if args.frozen_row_wheel:
                command.extend(["--frozen-row-wheel", str(args.frozen_row_wheel.resolve())])
            subprocess.run(command, check=True, stdout=out)
    with args.output.open() as stream:
        records = list(csv.DictReader(stream))
    for r, c, _ in SHAPES:
        for axis in (0, 1):
            ratios = []
            for producer in PRODUCERS:
                for reducer in REDUCERS:
                    times = {}
                    for method in ("eager", "region"):
                        times[method] = statistics.median(
                            int(v["elapsed_ns"]) / int(v["repeats"]) for v in records
                            if v["rows"] == str(r) and v["width"] == str(c) and v["axis"] == str(axis)
                            and v["producer"] == producer and v["consumer"] == reducer.__name__
                            and v["method"] == method)
                    ratios.append(times["eager"] / times["region"])
            print((r, c), "axis", axis, "min/median/max eager over region",
                  *(f"{fn(ratios):.3f}" for fn in (min, statistics.median, max)))


if __name__ == "__main__":
    main()
