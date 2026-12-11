"""Verify actual prepared programs; time preparation only, not another call sweep."""
import argparse
from collections import defaultdict
import csv
import ctypes as ct
from dataclasses import asdict
import gc
import inspect
import json
from pathlib import Path
import random
import statistics
import sys
from time import perf_counter_ns, thread_time_ns
from types import SimpleNamespace
from unittest.mock import patch

import numpy as np

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from lowering import Status, load_library, lower_prepared, match, prepare
sys.path.insert(0, str(HERE.parent / "prepared-borrow"))
from timing import load_install

SOURCE = "numpy.sum axis 1 numpy.sqrt numpy.absolute A numpy.subtract offset"


def exact(a, b):
    return a.dtype == b.dtype and a.shape == b.shape and a.tobytes() == b.tobytes()


def capture(fn, arguments):
    try:
        return fn(**arguments)
    except (TypeError, ValueError) as error:
        return type(error).__name__, str(error)


def raw_parse(module, source):
    native = module._native
    buffer = (ct.c_uint8 * native.PROGRAM_CAPACITY)()
    written = ct.c_ssize_t()
    diagnostic = (ct.c_uint8 * native.DIAGNOSTIC_CAPACITY)()
    encoded = source.encode("ascii")
    status = native.library.mojj_python_prepare(encoded, len(encoded), buffer, len(buffer),
                                               ct.byref(written), diagnostic, len(diagnostic))
    native.check_status(status, diagnostic)
    return list(buffer[:written.value])


def native_route(module, library, code, names, arguments, expected=None):
    # Retain owners until after the synchronous call and result release.
    owners, views = module._arrays._inputs(np, names, arguments)
    result = module._native.ArrayResult()
    diagnostic = (ct.c_uint8 * module._native.DIAGNOSTIC_CAPACITY)()
    status = Status(library.lowered_run(code, len(code), views, len(views), ct.byref(result),
                                        diagnostic, len(diagnostic)))
    if status is Status.OK:
        try:
            if expected is not None:
                assert exact(module._arrays._output(np, result), expected)
        finally:
            library.lowered_release(result.owner)
    else:
        assert result.owner == 0, "A refused plan must not publish an owned result"
    assert len(owners) == len(names)
    return status


def verify(module, library, out):
    records, programs = [], []

    bridge_statuses = []
    eager_replays = []
    eager_entry = module._native.library.mojj_python_run_array

    def traced_run(*args):
        status = library.lowered_run(*args)
        bridge_statuses.append(Status(status))
        return status

    def traced_replay(*args):
        eager_replays.append(True)
        return eager_entry(*args)

    traced_library = SimpleNamespace(lowered_run=traced_run, lowered_release=library.lowered_release)

    def checked_call(fn, arguments, route):
        bridge_statuses.clear()
        eager_replays.clear()
        result = fn(**arguments)
        assert bridge_statuses == [route], (bridge_statuses, route)
        assert len(eager_replays) == int(route is Status.REPLAY), (eager_replays, route)
        return result

    def bind(label, source, expected_match):
        eager = module.prepare(source)
        with patch.object(module._native.library, "mojj_python_run_array", traced_replay):
            lowered, plan = lower_prepared(module, eager, traced_library)
        assert (plan is not None) == expected_match, label
        closure = inspect.getclosurevars(eager).nonlocals
        assert closure["program"] == inspect.getclosurevars(lowered).nonlocals["program"]
        if plan is None:
            assert lowered is eager, "Refusal must preserve the original callable"
        else:
            assert plan.original is closure["program"]
        programs.append(dict(case=label, source=source, parsed=raw_parse(module, source),
                             bound=list(closure["program"]), names=closure["names"],
                             matched=expected_match, emitted=list(plan.code) if plan else None))
        records.append(dict(case="match-" + label, status="pass", matched=expected_match))
        return eager, lowered, plan

    eager, lowered, plan = bind("original", SOURCE, True)
    # Independent wire literals pin our private registry/axis assumptions.
    assert plan.original == bytes([17, 0, 17, 1, 25, 32, 5, 32, 4, 21, 3])
    assert plan.code == bytes([1, 0, 1, 3])

    def check(label, a, b, route=Status.OK, functions=None, names=("A", "offset"), axis=1):
        control, trial, _ = functions or (eager, lowered, plan)
        arguments = dict(zip(names, (a, b)))
        before = (a.tobytes(), b.tobytes())
        expected = control(**arguments)
        actual = checked_call(trial, arguments, route)
        assert exact(expected, actual), (label, expected.view(np.uint64), actual.view(np.uint64))
        with np.errstate(all="ignore"):
            oracle = np.sum(np.sqrt(np.abs(np.subtract(a, b))), axis=axis)
        assert expected.dtype == oracle.dtype and expected.shape == oracle.shape, label
        assert np.array_equal(np.isnan(expected), np.isnan(oracle)), label
        finite_or_inf = ~np.isnan(oracle)
        assert exact(expected[finite_or_inf], oracle[finite_or_inf]), label
        assert before == (a.tobytes(), b.tobytes()), label
        records.append(dict(case=label, status="pass", route=route.name,
                            shape=list(actual.shape), dtype=str(actual.dtype),
                            nan_count=int(np.isnan(actual).sum())))
        return actual

    a = np.array([[-4., 3., 26.], [0., 8., -8.]])
    b = np.array([0., -1., 1.])
    check("original-caller", a, b)
    for label, left, right, axis in (("renamed", "observations", "bias", 1),
                                      ("swapped-symbol-spellings", "offset", "A", 1),
                                      ("signed-axis", "samples2", "center3", -1)):
        axis_literal = str(axis).replace("-", "_")
        source = f"numpy.sum axis {axis_literal} numpy.sqrt numpy.absolute {left} numpy.subtract {right}"
        functions = bind(label, source, True)
        check(label, a, b, functions=functions, names=(left, right), axis=axis)
    self_eager, self_trial, self_plan = bind("same-symbol", SOURCE.replace("offset", "A"), True)
    assert self_plan.left == self_plan.right == 0 and self_plan.names == ("A",)
    assert exact(self_eager(A=a), checked_call(self_trial, dict(A=a), Status.REPLAY))
    records.append(dict(case="same-symbol-shape-replay", status="pass", route="REPLAY"))

    rng = np.random.default_rng(86123)
    for rows, width in ((2, 3), (53, 137), (257, 513), (1024, 32), (4, 8193),
                         (0, 0), (0, 5), (3, 0), (1, 0),
                         *((3, n) for n in (1, 7, 8, 9, 127, 128, 129))):
        values = rng.normal(size=(rows, width)) * np.exp2(rng.integers(-500, 500, size=(rows, width)))
        check(f"finite-{rows}x{width}", values, rng.normal(size=width))
    check("signed-zero", np.array([[0., -0., 0., -0.]]), np.array([0., 0., -0., -0.]))
    check("finite-subnormal-and-overflow", np.array([[np.nextafter(0., 1.), np.finfo(float).max]]),
          np.array([0., -np.finfo(float).max]))
    payloads = np.array([0x7ff8000000000011, 0xfff8000000000022,
                         0x7ff0000000000033, 0xfff0000000000044], dtype=np.uint64).view(np.float64)
    for width in (3, 9, 129):
        values, offsets = np.ones((4, width)), np.zeros(width)
        values[:, -1] = payloads
        check(f"nan-matrix-{width}", values, offsets, Status.REPLAY)
        offsets[-1] = payloads[2]
        check(f"nan-conflict-{width}", values, offsets, Status.REPLAY)
        check(f"nan-offset-{width}", np.ones_like(values), offsets, Status.REPLAY)
    check("infinity", np.array([[np.inf, -np.inf, 1.]]), np.zeros(3), Status.REPLAY)
    check("infinity-minus-infinity", np.array([[np.inf, -np.inf, 1.]]),
          np.array([np.inf, -np.inf, 0.]), Status.REPLAY)
    check("empty-rows-nonfinite-offset", np.empty((0, 3)), payloads[:3], Status.REPLAY)

    values, offsets = rng.normal(size=(3, 5)), rng.normal(size=5)
    for label, x, y in (("scalar", values, np.array(2.)),
                         ("length-one", values, np.array([2.])),
                         ("row", values, offsets[None, :]),
                         ("column", values, np.ones((3, 1))),
                         ("matrix", values, np.ones_like(values)),
                         ("promoted-a", offsets, values),
                         ("empty-width-broadcast", np.empty((3, 0)), np.ones(1))):
        check("broadcast-" + label, x, y, Status.REPLAY)
    check("strided", values[::-1, ::-1], offsets[::-1])
    check("fortran", np.asfortranarray(values), offsets)
    check("aliased", values, values[0])
    unaligned = np.ndarray(values.shape, dtype=np.float64, buffer=bytearray(values.nbytes + 1), offset=1)
    unaligned[...] = values
    check("unaligned-normalized", unaligned, offsets)

    bad = [("missing", dict(A=values)), ("extra", dict(A=values, offset=offsets, spare=offsets)),
           ("dtype", dict(A=values.astype(np.float32), offset=offsets)),
           ("not-ndarray", dict(A=values.tolist(), offset=offsets)),
           ("rank-three", dict(A=values[None], offset=offsets)),
           ("invalid-broadcast", dict(A=values, offset=np.zeros(4))),
           ("empty-guard", dict(A=np.empty((0, 5)), offset=np.zeros(4))),
           ("rank-one-axis", dict(A=offsets, offset=offsets)),
           ("scalar-axis", dict(A=np.array(2.), offset=np.array(1.)))]
    for label, arguments in bad:
        expected, actual = capture(eager, arguments), capture(lowered, arguments)
        assert isinstance(expected, tuple) and actual == expected, (label, expected, actual)
        records.append(dict(case="guard-" + label, status="pass", error=list(actual)))

    negatives = {
        "operation-order": SOURCE.replace("numpy.sqrt numpy.absolute", "numpy.absolute numpy.sqrt"),
        "axis-zero": SOURCE.replace("axis 1", "axis 0"),
        "axis-minus-two": SOURCE.replace("axis 1", "axis _2"),
        "invalid-axis": SOURCE.replace("axis 1", "axis 2"),
        "different-reducer": SOURCE.replace("numpy.sum", "numpy.mean"),
        "different-dyad": SOURCE.replace("numpy.subtract", "numpy.multiply"),
        "missing-map": SOURCE.replace("numpy.sqrt ", ""),
        "extra-map": SOURCE.replace("numpy.absolute", "numpy.absolute numpy.absolute"),
        "computed-operand": SOURCE.replace("numpy.subtract offset", "numpy.subtract numpy.absolute offset"),
    }
    for label, source in negatives.items():
        control, trial, _ = bind(label, source, False)
        expected = capture(control, dict(A=a, offset=b))
        actual = capture(trial, dict(A=a, offset=b))
        assert actual == expected if isinstance(expected, tuple) else exact(actual, expected), label
        records.append(dict(case="refused-" + label, status="pass", route="ORIGINAL",
                            error=list(actual) if isinstance(actual, tuple) else None))
        if label == "operation-order":
            assert np.isnan(actual[0]) and np.isfinite(eager(A=a, offset=b)[0])
        if label == "axis-zero":
            assert actual.shape == (3,) and eager(A=a, offset=b).shape == (2,)

    # The native entry must consume the emitted plan, not silently run a fixed
    # sentence irrespective of the supplied code. Refusals publish no owner.
    for label, code in (("empty", b""), ("trailing", plan.code + b"\0"),
                         ("opcode", bytes([255, 0, 1, 3])),
                         ("slot", bytes([1, 2, 1, 3])), ("axis", bytes([1, 0, 1, 2]))):
        assert native_route(module, library, code, plan.names, dict(A=a, offset=b)) is Status.REPLAY
        records.append(dict(case="plan-refusal-" + label, status="pass", route="REPLAY"))

    # Permute the descriptor table, preserving the expression's operand identities.
    # An implementation hard-coding slots 0 and 1 would see the vector first and refuse.
    swapped = bytearray(plan.original)
    swapped[1], swapped[3] = swapped[3], swapped[1]
    slots = tuple(reversed(plan.names))
    step = module._arrays.Step
    permuted = match(bytes(swapped), slots, (step.NAME, step.NAME), step)
    assert permuted.code == bytes([1, 1, 0, 3])
    assert native_route(module, library, permuted.code, slots, dict(A=a, offset=b),
                        expected=eager(A=a, offset=b)) is Status.OK
    records.append(dict(case="permuted-descriptor-slots", status="pass", route="OK"))

    # Reuse ONE prepared callable while changing values, owners and route.
    retained = lowered(A=a, offset=b)
    retained_bits = retained.tobytes()
    rebound_a, rebound_b = a.copy(), b.copy()
    for label, delta in (("fresh-owners", 3.), ("mutated-in-place", -7.)):
        rebound_a += delta
        check("rebind-" + label, rebound_a, rebound_b)
    check("rebind-broadcast", rebound_a, rebound_b[None, :], Status.REPLAY)
    rebound_b[0] = np.nan
    check("rebind-nonfinite", rebound_a, rebound_b, Status.REPLAY)
    rebound_b[0] = 1.
    check("rebind-return-to-finite", rebound_a, rebound_b)
    del rebound_a, rebound_b
    gc.collect()
    assert retained.tobytes() == retained_bits
    records.append(dict(case="retained-output-after-rebinding", status="pass"))

    # Output-construction failure must release either image's owner once.
    for label, arguments in (("fused", dict(A=a, offset=b)),
                             ("replay", dict(A=a, offset=b[None, :]))):
        proxy = lowered.__globals__["_native"].library
        releases = []
        release = proxy.mojj_python_release_array

        def count_release(owner):
            releases.append(owner)
            release(owner)

        def failed_output(*args):
            raise RuntimeError("synthetic output failure")

        with patch.object(proxy, "mojj_python_release_array", count_release), \
                patch.dict(lowered.__globals__, _output=failed_output):
            try:
                lowered(**arguments)
                raise AssertionError("Expected output failure")
            except RuntimeError as error:
                assert str(error) == "synthetic output failure"
        assert len(releases) == 1 and releases[0]
        records.append(dict(case="release-on-output-error-" + label, status="pass", releases=1))

    # Malformed native descriptors go back to the exact original evaluator.
    for label, field, value in (("negative", "first", -1), ("count", "count", 99),
                                 ("rank", "rank", 3), ("null", "data", None)):
        owners, views = module._arrays._inputs(np, plan.names, dict(A=a, offset=b))
        setattr(views[0], field, value)
        result = module._native.ArrayResult()
        diagnostic = (ct.c_uint8 * module._native.DIAGNOSTIC_CAPACITY)()
        assert library.lowered_run(plan.code, len(plan.code), views, len(views), ct.byref(result),
                                   diagnostic, len(diagnostic)) == Status.REPLAY
        status = module._native.library.mojj_python_run_array(
            plan.original, len(plan.original), views, len(views), ct.byref(result), diagnostic, len(diagnostic))
        assert status != Status.OK and result.owner == 0
        records.append(dict(case="descriptor-" + label, status="pass", route="REPLAY",
                            eager_status=status, diagnostic=bytes(diagnostic).split(b"\0", 1)[0].decode()))

    (out / "checks.json").write_text(json.dumps(records, indent=2) + "\n")
    (out / "programs.json").write_text(json.dumps(programs, indent=2) + "\n")
    return records


def measure_preparation(module, library, out):
    rng = random.Random(4771)
    rows = []
    repeats, blocks = 100, 7
    sources = {"matched": SOURCE,
               "renamed": SOURCE.replace("A ", "observations ").replace("offset", "bias"),
               "axis-miss": SOURCE.replace("axis 1", "axis 0")}
    enabled = gc.isenabled()
    gc.disable()
    try:
        for label, source in sources.items():
            eager = module.prepare(source)
            methods = {"original": lambda: module.prepare(source),
                       "prepare-and-lower": lambda: prepare(module, library, source),
                       "lower-existing": lambda: lower_prepared(module, eager, library)}
            for fn in methods.values():
                fn()  # Warm Python/native code, not a process-start measurement.
            for block in range(blocks):
                pair = ["original", "prepare-and-lower"]
                rng.shuffle(pair)
                order = [*pair, *reversed(pair), "lower-existing"]
                for ordinal, method in enumerate(order):
                    fn = methods[method]
                    cpu_start, start = thread_time_ns(), perf_counter_ns()
                    for _ in range(repeats):
                        result = fn()
                    elapsed, cpu_elapsed = perf_counter_ns() - start, thread_time_ns() - cpu_start
                    assert result is not None
                    rows.append(dict(case=label, block=block, ordinal=ordinal, method=method,
                                     repeats=repeats, wall_ns_per_prepare=elapsed / repeats,
                                     cpu_ns_per_prepare=cpu_elapsed / repeats))
    finally:
        if enabled:
            gc.enable()
    with (out / "preparation.csv").open("w", newline="") as file:
        writer = csv.DictWriter(file, fieldnames=list(rows[0]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    summary = {}
    for label in sources:
        medians = {method: statistics.median(row["wall_ns_per_prepare"] for row in rows
                                            if row["case"] == label and row["method"] == method)
                   for method in methods}
        differences = []
        for block in range(blocks):
            block_rows = [row for row in rows if row["case"] == label and row["block"] == block]
            means = {method: statistics.mean(row["wall_ns_per_prepare"] for row in block_rows
                                            if row["method"] == method) for method in methods}
            differences.append(means["prepare-and-lower"] - means["original"])
        summary[label] = dict(median_wall_ns=medians,
                              median_block_added_ns=statistics.median(differences),
                              min_block_added_ns=min(differences), max_block_added_ns=max(differences))
    return summary


def prior_context():
    # Reuse the original adjacent-pair samples. No new evaluation-time sweep.
    path = HERE.parent / "prepared-residual/results/samples.csv"
    grouped = defaultdict(list)
    with path.open() as file:
        for row in csv.DictReader(file):
            if row["layer"] == "end-to-end":
                grouped[row["case"]].append(row)
    return {label: dict(pairs=len(rows),
                        public_median_us=statistics.median(float(r["public_wall_ns"]) for r in rows) / 1000,
                        handwritten_trial_median_us=statistics.median(float(r["trial_wall_ns"]) for r in rows) / 1000,
                        median_paired_ratio=statistics.median(float(r["public_wall_ns"]) /
                                                              float(r["trial_wall_ns"]) for r in rows))
            for label, rows in grouped.items()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("installation", type=Path)
    parser.add_argument("library", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    module = load_install(args.installation, "_mojj_lowering_control")
    library = load_library(module, args.library)
    checks = verify(module, library, args.output)
    preparation = measure_preparation(module, library, args.output)
    summary = dict(numpy=np.__version__, checks=len(checks),
                   preparation=preparation, prior_handwritten_context=prior_context(),
                   program_sizes_bytes=dict(original_bound=11, emitted=4, retained_total=15),
                   experiment_source_bytes={p.name: p.stat().st_size for p in
                                            (HERE / "lowering.py", HERE / "bridge.mojo")})
    (args.output / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(f"PASS: {len(checks)} checks; 105 preparation batches; no new call-time sweep")


if __name__ == "__main__":
    main()
