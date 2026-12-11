"""Installed grammar probe, independent oracles, ownership/errors, bounded timings."""
from array import array
import ast
import csv
import ctypes
from datetime import datetime, timezone
from enum import Enum
import gc
import json
import os
from pathlib import Path
import platform
import resource
import statistics
import subprocess
import sys
from time import perf_counter_ns
from unittest.mock import patch


HERE = Path(__file__).resolve().parent
INSTALL, LIBRARY, DIRECT, BUILD = map(Path, sys.argv[1:5])
sys.path.insert(0, str(INSTALL))
sys.path.insert(1, str(HERE))
import mojj as jj
from mojj import _native
import prepared
from prepared import Buffer, prepare_billable_rows


class Method(Enum):
    PYTHON = "python_compiled"
    DIRECT = "direct_native"
    DIRECT_COPY = "direct_with_input_copies"


def buffer(values, shape):
    return Buffer(array("d", values), tuple(shape))


def expect_error(function, kind, contains=None):
    try:
        function()
    except kind as error:
        message = str(error)
        if contains is not None:
            assert contains in message, (contains, message)
        return {"type": type(error).__name__, "message": message}
    raise AssertionError(f"expected {kind.__name__}")


def oracle(mask, sales):
    rows, cols = sales.shape
    assert len(mask.values) == rows
    values = [v for row, selected in enumerate(mask.values) if selected == 1
              for v in sales.values[row * cols:(row + 1) * cols]]
    return buffer(values, (sum(v == 1 for v in mask.values), cols))


def equal(actual, expected):
    assert actual.shape == expected.shape, (actual.shape, expected.shape)
    assert actual.values.tobytes() == expected.values.tobytes(), (actual, expected)


def grammar_probe():
    # This must be an actual installed wheel, with no source-package import.
    assert Path(jj.__file__).resolve().is_relative_to(INSTALL)
    assert not Path(jj.__file__).resolve().is_relative_to(HERE.parents[2] / "python")
    assert jj.prepare("square")([1., 2., 3.]) == [1., 4., 9.]
    assert callable(jj.prepare("sales numpy.add offset"))
    rejected = {}
    for source in ("billable # sales", "billable copy sales"):
        rejected[source] = expect_error(lambda: jj.prepare(source), ValueError)
    # A bare # can be a supported monadic tally without being a prepared dyad.
    tally = jj.prepare("#")
    assert tally([0., 1., 1.]) == 3.0
    rejected["# called with two positional inputs"] = expect_error(
        lambda: tally([0., 1.], [[1., 2.], [3., 4.]]), TypeError)
    return rejected


def correctness(call):
    sales = [1001, 3, 1200, 1002, 2, 299, 1003, 1, -300, 1004, 0, 500, 1005, 4, 42]
    cases = [
        ("billable_sales", [1, 0, 1, 0, 1], (5, 3), sales),
        ("all_rows", [1, 1, 1, 1, 1], (5, 3), sales),
        ("empty_selection", [0, 0, 0, 0, 0], (5, 3), sales),
        ("empty_input", [], (0, 3), []),
        ("zero_width", [1, 0, 1], (3, 0), []),
        ("one_row", [1], (1, 3), [7, 2, 900]),
        ("one_column", [0, 1, 1], (3, 1), [11, 22, 33]),
        ("duplicate_rows", [0, 1, 1], (3, 2), [4, 5, 4, 5, 4, 5]),
    ]
    verified = []
    for name, bits, shape, values in cases:
        mask, rows = buffer(bits, (len(bits),)), buffer(values, shape)
        expected = oracle(mask, rows)
        if name == "billable_sales":
            assert list(expected.values) == [1001, 3, 1200, 1003, 1, -300, 1005, 4, 42]
            assert expected.shape == (3, 3)
        original_mask, original_rows = mask.values.tobytes(), rows.values.tobytes()
        equal(call(mask, rows), expected)
        # A separate native executable never crosses the Python/ctypes boundary.
        output = subprocess.check_output([
            str(DIRECT), "check", *map(str, shape), " ".join(map(str, bits)),
            " ".join(map(str, values)),
        ], text=True, timeout=30).splitlines()
        direct = buffer(ast.literal_eval(output[1]), ast.literal_eval(output[0]))
        equal(direct, expected)
        assert mask.values.tobytes() == original_mask and rows.values.tobytes() == original_rows
        verified.append({"case": name, "shape": list(expected.shape), "values": list(expected.values),
                         "python": "pass", "direct": "pass", "independent": "pass"})

    mask, rows = buffer([1, 0, 1], (3,)), buffer([1, 2, 3, 4, 5, 6], (3, 2))
    expected = oracle(mask, rows)
    first, second = call(mask, rows), call(mask, rows)
    assert first.values is not second.values and first.values is not rows.values
    rows.values[0], mask.values[0] = 888, 0
    equal(first, expected)
    first.values[0] = -999
    equal(second, expected)
    equal(call(mask, rows), oracle(mask, rows))
    # Observable snapshot isolation in the reused Python input converter.
    owner, _ = prepared._view(rows)
    snapshot = bytes(owner)
    rows.values[0] = 777
    assert bytes(owner) == snapshot
    reversed_rows = Buffer(memoryview(rows.values)[::-1], rows.shape)
    equal(call(mask, reversed_rows), oracle(mask, buffer(list(reversed(rows.values)), rows.shape)))

    # Exact selected Float64 bits, including signed zero and a quiet NaN payload.
    payload = bytes.fromhex("0000000000000080 341200000000f87f".replace(" ", ""))
    if sys.byteorder != "little":
        payload = b"".join(payload[i:i + 8][::-1] for i in range(0, len(payload), 8))
    atoms = array("d")
    atoms.frombytes(payload)
    equal(call(buffer([1], (1,)), Buffer(atoms, (1, 2))), Buffer(atoms, (1, 2)))
    # Output must survive native owner release, prepared-callable destruction,
    # input destruction and collection. Calls themselves cannot launch a process.
    with patch.object(subprocess, "Popen", side_effect=AssertionError("process launch during call")):
        transient = prepare_billable_rows(LIBRARY)
        retained = transient(buffer([1], (1,)), buffer([41, 42], (1, 2)))
        del transient
        gc.collect()
        equal(retained, buffer([41, 42], (1, 2)))
    return verified


def recovery(call):
    mask, sales = buffer([1, 0], (2,)), buffer([11, 22, 33, 44], (2, 2))
    expected = oracle(mask, sales)
    failures = [
        ("length_mismatch", buffer([1], (1,)), sales, ValueError, "lengths disagree"),
        ("mask_rank_zero", buffer([1], ()), sales, ValueError, "rank one"),
        ("mask_rank_two", buffer([1, 0], (1, 2)), sales, ValueError, "rank one"),
        ("sales_rank_one", mask, buffer([11, 22], (2,)), ValueError, "rank two"),
        ("rank_three", mask, buffer([11, 22], (1, 1, 2)), ValueError, "ranks zero through two"),
        ("shape_storage_mismatch", mask, buffer([11, 22], (2, 2)), ValueError, "shape"),
        ("negative_dimension", mask, buffer([], (-1, 2)), ValueError, "nonnegative"),
        ("overflow_shape", mask, buffer([], (sys.maxsize, 2)), ValueError, None),
        ("oversized_rows", mask, Buffer(sales.values, (2 * (sys.maxsize + 1) + 2, 2)),
         ValueError, "native signed index"),
        ("oversized_columns", mask, Buffer(sales.values, (2, sys.maxsize + 1)),
         ValueError, "native signed index"),
        ("nonbinary_mask", buffer([1, 2], (2,)), sales, ValueError, "zero or one"),
        ("negative_mask", buffer([1, -1], (2,)), sales, ValueError, "zero or one"),
        ("nan_mask", buffer([1, float("nan")], (2,)), sales, ValueError, "zero or one"),
        ("infinite_mask", buffer([1, float("inf")], (2,)), sales, ValueError, "zero or one"),
        ("wrong_dtype", mask, Buffer(array("i", [1, 2, 3, 4]), (2, 2)), TypeError, "Float64"),
    ]
    observed = {}
    for name, bad_mask, bad_sales, kind, message in failures:
        observed[name] = expect_error(lambda: call(bad_mask, bad_sales), kind, message)
        equal(call(mask, sales), expected)
    # Native failure publishes no owner; malformed descriptors do not poison reuse.
    result = _native.ArrayResult()
    diagnostic = (ctypes.c_uint8 * _native.DIAGNOSTIC_CAPACITY)()
    code = call.library.trial_billable_rows(None, 0, ctypes.byref(result), diagnostic, len(diagnostic))
    assert _native.Status(code) is _native.Status.INVALID_ARGUMENT and result.owner == 0
    observed["missing_descriptors"] = expect_error(lambda: _native.check_status(code, diagnostic), ValueError)
    equal(call(mask, sales), expected)
    # Force Python output allocation/conversion failure: native release still runs.
    releases = []
    release = call.library.trial_release
    def tracked_release(owner):
        releases.append(owner)
        release(owner)
    with patch.object(call.library, "trial_release", tracked_release):
        with patch.object(prepared, "_copy_output", side_effect=MemoryError("fixture allocation failure")):
            observed["output_allocation_failure"] = expect_error(lambda: call(mask, sales), MemoryError)
        assert len(releases) == 1 and releases[0] != 0
        equal(call(mask, sales), expected)
        assert len(releases) == 2
    assert subprocess.check_output([str(DIRECT), "recover"], text=True, timeout=30).strip() == "direct recovery passed"
    return observed


def contention():
    # Aggregate only: no process names, command lines, usernames or host paths.
    cpu = [float(x) for x in subprocess.check_output(["ps", "-A", "-o", "%cpu="], text=True).split()]
    return {"load_average": list(os.getloadavg()), "process_cpu_percent_sum": round(sum(cpu), 1),
            "processes_at_least_50_percent_cpu": sum(x >= 50 for x in cpu)}


def timings(call):
    samples = []
    methods = list(Method)
    for rows in (5, 128, 2048):
        cols = 3
        reps = min(200, max(5, 16000 // (rows * cols)))
        bits = [int(row % 3 != 1) for row in range(rows)]
        mask = buffer(bits, (rows,))
        sales = buffer(range(1, rows * cols + 1), (rows, cols))
        wanted = list(oracle(mask, sales).values)
        expected_checksum = sum((i % 7 + 1) if i % len(wanted) == 0 else wanted[i % len(wanted)]
                                for i in range(reps))
        equal(call(mask, sales), oracle(mask, sales))
        for block in range(5):
            order = methods[block % len(methods):] + methods[:block % len(methods)]
            if block % 2:
                order = list(reversed(order))
            for position, method in enumerate(order):
                before = contention()
                if method is Method.PYTHON:
                    checksum = 0.
                    started = perf_counter_ns()
                    for i in range(reps):
                        sales.values[0] = i % 7 + 1
                        result = call(mask, sales)
                        checksum += result.values[i % len(result.values)]
                        del result  # Include final Python result destruction too.
                    elapsed = perf_counter_ns() - started
                else:
                    elapsed, checksum = subprocess.check_output([
                        str(DIRECT), "bench", str(rows), str(cols), str(reps),
                        str(int(method is Method.DIRECT_COPY)),
                    ], text=True, timeout=30).split()
                    elapsed, checksum = int(elapsed), float(checksum)
                assert checksum == expected_checksum, (method, checksum, expected_checksum)
                samples.append({"rows": rows, "cols": cols, "block": block, "position": position,
                                "method": method.value, "reps": reps, "total_ns": elapsed,
                                "ns_per_call": elapsed / reps, "checksum": checksum,
                                "contention_before": before})
    return samples


def main():
    start_usage = resource.getrusage(resource.RUSAGE_SELF)
    start_wall = perf_counter_ns()
    report = json.loads(BUILD.read_text())
    report.update({"captured_utc": datetime.now(timezone.utc).isoformat(),
                   "python": platform.python_version(), "platform": platform.system(),
                   "platform_release": platform.release(), "architecture": platform.machine(),
                   "logical_cpus": os.cpu_count(), "numpy_imported": "numpy" in sys.modules,
                   "contention_start": contention()})
    report["installed_grammar"] = grammar_probe()
    started = perf_counter_ns()
    call = prepare_billable_rows(LIBRARY)
    report["preparation_first_ns"] = perf_counter_ns() - started
    report["correctness"] = correctness(call)
    report["recovery"] = recovery(call)
    report["ownership_checks"] = [
        "inputs unchanged", "independent repeated outputs", "input mutation after return",
        "output mutation isolated", "Python input snapshot", "strided input snapshot",
        "signed-zero/NaN output bits", "result retained after callable/inputs/GC",
        "no subprocess during preparation/call", "release on output allocation failure",
        "native failure publishes no owner", "direct native result isolation",
    ]
    if "--check-only" not in sys.argv:
        prep = []
        for block in range(5):
            started = perf_counter_ns()
            for _ in range(200):
                last = prepare_billable_rows(LIBRARY)
                del last
            prep.append({"block": block, "reps": 200, "total_ns": perf_counter_ns() - started})
        report["preparation_repeated"] = prep
        samples = timings(call)
        with (HERE / "samples.csv").open("w", newline="") as stream:
            fields = [k for k in samples[0] if k != "contention_before"]
            writer = csv.DictWriter(stream, fieldnames=fields, lineterminator="\n")
            writer.writeheader()
            writer.writerows({k: s[k] for k in fields} for s in samples)
        report["timing_contention"] = [{k: s[k] for k in ("rows", "block", "method", "contention_before")}
                                       for s in samples]
        report["median_ns_per_call"] = {
            str(rows): {method.value: statistics.median(s["ns_per_call"] for s in samples
                         if s["rows"] == rows and s["method"] == method.value) for method in Method}
            for rows in (5, 128, 2048)}
    report["contention_end"] = contention()
    end_usage = resource.getrusage(resource.RUSAGE_SELF)
    report["driver_wall_ns"] = perf_counter_ns() - start_wall
    report["driver_self_cpu_seconds"] = ((end_usage.ru_utime + end_usage.ru_stime)
                                         - (start_usage.ru_utime + start_usage.ru_stime))
    assert "numpy" not in sys.modules
    destination = HERE / ("verification.json" if "--check-only" in sys.argv else "results.json")
    destination.write_text(json.dumps(report, indent=2) + "\n")
    print(f"PASS: {len(report['correctness'])} three-way value/shape cases; "
          f"{len(report['recovery'])} errors with recovery; ownership controls.")
    print(f"Evidence: tests/trials/general-prepared/{destination.name}")
    if "median_ns_per_call" in report:
        print(json.dumps(report["median_ns_per_call"], indent=2))


if __name__ == "__main__":
    main()
