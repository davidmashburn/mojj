"""Installed public caller versus a trial-local residual/reduction specialization."""
import argparse
import csv
import ctypes as ct
from enum import IntEnum
import gc
import inspect
import json
from pathlib import Path
import random
import sys
from time import perf_counter_ns, thread_time_ns
from types import FunctionType, SimpleNamespace
from unittest.mock import patch
import weakref

import numpy as np

sys.dont_write_bytecode = True
# Reuse the installed-wheel loader from the borrowing experiment, without edits.
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "prepared-borrow"))
from timing import load_install

SOURCE = "numpy.sum axis 1 numpy.sqrt numpy.absolute A numpy.subtract offset"


class TrialStatus(IntEnum):
    OK = 0
    REPLAY = 5


class KernelMode(IntEnum):
    EAGER = 0
    FUSED = 1
    INPUT_COPIES = 2


def bits(value):
    return value.view(np.uint64).tolist()


def exact(left, right):
    return (left.dtype == right.dtype and left.shape == right.shape
            and left.tobytes() == right.tobytes())


def oracle(a, offset):
    with np.errstate(all="ignore"):
        return np.sum(np.sqrt(np.abs(np.subtract(a, offset))), axis=1)


class Experiment:
    def __init__(self, installation, library):
        self.jj = load_install(installation, "_mojj_residual_installed")
        self.public = self.jj.prepare(SOURCE)
        closure = inspect.getclosurevars(self.public).nonlocals
        self.program = closure["program"]
        self.names = closure["names"]
        assert self.names == ["A", "offset"]
        assert self.jj._arrays.Step.AXIS_REGION not in self.program
        self.library = ct.PyDLL(str(library.resolve()))  # Same GIL policy as public.
        native = self.jj._native
        for symbol in ("trial_run_array", "trial_raw_array"):
            fn = getattr(self.library, symbol)
            fn.argtypes = native.library.mojj_python_run_array.argtypes
            fn.restype = ct.c_int32
        self.library.trial_release_array.argtypes = [ct.c_size_t]
        self.library.trial_release_array.restype = None
        self.library.trial_repeat.argtypes = [ct.POINTER(native.ArrayView), ct.c_ssize_t,
                                            ct.c_int32, native.DOUBLE_POINTER]
        self.library.trial_repeat.restype = ct.c_int64
        self.trial = self.adapt(self.library.trial_run_array)
        self.raw = self.adapt(self.library.trial_raw_array)

    def adapt(self, entry):
        # Clone only the binding's globals: keyword/dtype/layout validation,
        # result copy and finally-release are the exact installed Python code.
        # The extra Python dispatch below is part of the trial end-to-end time.
        def run(*args):
            status = entry(*args)
            if status == TrialStatus.REPLAY:
                return self.jj._native.library.mojj_python_run_array(*args)
            return status

        proxy = SimpleNamespace(mojj_python_run_array=run,
                                mojj_python_release_array=self.library.trial_release_array)
        shadow = SimpleNamespace(**{**vars(self.jj._native), "library": proxy})
        return FunctionType(self.public.__code__, {**self.public.__globals__, "_native": shadow},
                            closure=self.public.__closure__)

    def inputs(self, arguments):
        return self.jj._arrays._inputs(np, self.names, arguments)

    def invoke(self, entry, views):
        native = self.jj._native
        result = native.ArrayResult()
        diagnostic = (ct.c_uint8 * native.DIAGNOSTIC_CAPACITY)()
        status = entry(self.program, len(self.program), views, len(views), ct.byref(result),
                       diagnostic, len(diagnostic))
        return status, result, diagnostic

    def status(self, arguments, raw=False):
        owners, views = self.inputs(arguments)
        entry = self.library.trial_raw_array if raw else self.library.trial_run_array
        status, result, _ = self.invoke(entry, views)
        if status == TrialStatus.OK:
            self.library.trial_release_array(result.owner)
        return status

    def native_at(self, views, fused, index):
        entry = self.library.trial_run_array if fused else self.jj._native.library.mojj_python_run_array
        status, result, diagnostic = self.invoke(entry, views)
        if status == TrialStatus.REPLAY:
            status, result, diagnostic = self.invoke(self.jj._native.library.mojj_python_run_array, views)
        self.jj._native.check_status(status, diagnostic)
        try:
            return ct.cast(result.data, self.jj._native.DOUBLE_POINTER)[index]
        finally:
            self.library.trial_release_array(result.owner)


def verify(e):
    records = []
    raw_mismatches = []
    numpy_payload_differences = []

    def check(label, a, offset, replay=False):
        arguments = dict(A=a, offset=offset)
        before = (a.tobytes(), offset.tobytes())
        expected = oracle(a, offset)
        public = e.public(**arguments)
        trial = e.trial(**arguments)
        raw = e.raw(**arguments)
        assert exact(public, trial), (label, bits(public), bits(trial))
        assert public.dtype == expected.dtype and public.shape == expected.shape, label
        # NumPy is an independent value, shape and dtype oracle. Payload choice
        # is pinned instead to the actual installed Mojj result.
        assert np.array_equal(np.isnan(public), np.isnan(expected)), label
        mask = ~np.isnan(expected)
        assert exact(public[mask], expected[mask]), (label, bits(public), bits(expected))
        status = e.status(arguments)
        raw_status = e.status(arguments, raw=True)
        assert status == (TrialStatus.REPLAY if replay or np.isnan(public).any() else TrialStatus.OK), label
        if not exact(public, raw):
            raw_mismatches.append(dict(case=label, public_bits=bits(public), raw_bits=bits(raw)))
        if not exact(public, expected):
            numpy_payload_differences.append(dict(case=label, public_bits=bits(public), numpy_bits=bits(expected)))
        assert (a.tobytes(), offset.tobytes()) == before, label
        records.append(dict(case=label, status="pass", route=TrialStatus(status).name,
                            raw_route=TrialStatus(raw_status).name))

    check("existing-test-caller", np.array([[-4., 3., 26.], [0., 8., -8.]]), np.array([0., -1., 1.]))
    rng = np.random.default_rng(86123)
    for width in (0, 1, 3, 7, 8, 9, 15, 16, 31, 32, 127, 128, 129, 137, 255, 256, 513, 8193):
        a = rng.normal(size=(3, width)) * np.exp2(rng.integers(-500, 500, size=(3, width)))
        offset = rng.normal(size=width)
        check(f"finite-pairwise-{width}", a, offset)
    for rows, width in ((0, 0), (0, 3), (3, 0), (1, 0)):
        check(f"empty-{rows}-{width}", np.empty((rows, width)), np.zeros(width))
    check("signed-zeros", np.array([[0., -0., 0., -0.], [-0., 0., -0., 0.]]),
          np.array([0., 0., -0., -0.]))
    check("subnormal-overflow-inf", np.array([[np.nextafter(0., 1.), -np.nextafter(0., 1.),
          np.finfo(float).max, -np.finfo(float).max], [np.inf, -np.inf, 1., -1.]]),
          np.array([0., 0., -np.finfo(float).max, np.finfo(float).max]))
    payloads = np.array([0x7ff8000000000011, 0xfff8000000000022,
                         0x7ff0000000000033, 0xfff0000000000044], dtype=np.uint64).view(np.float64)
    for width in (1, 3, 7, 8, 9, 16, 127, 128, 129, 137, 256, 513):
        a = np.ones((4, width))
        offset = np.zeros(width)
        for row in range(4):
            for j, column in enumerate(sorted({0, width // 2, width - 1})):
                a[row, column] = payloads[(row + j) % 4]
        check(f"matrix-qnan-snan-{width}", a, offset)
        only_offset = np.zeros(width)
        for j, column in enumerate(sorted({0, width // 2, width - 1})):
            only_offset[column] = payloads[j]
        check(f"offset-qnan-snan-{width}", np.ones_like(a), only_offset)
        offset[-1] = payloads[-1]
        check(f"conflicting-qnan-snan-{width}", a, offset)
    check("inf-minus-inf", np.array([[np.inf, -np.inf, 1.], [1., 2., 3.]]),
          np.array([np.inf, -np.inf, 0.]))
    a, o = rng.normal(size=(3, 5)), rng.normal(size=5)
    for label, x, y in (("scalar-offset", a, np.array(2.)),
                         ("length-one-offset", a, np.array([2.])),
                         ("row-offset", a, o[None, :]),
                         ("column-offset", a, np.ones((3, 1))),
                         ("matrix-offset", a, np.ones_like(a)),
                         ("rank-one-a-broadcast-to-matrix", o, a),
                         ("scalar-a-broadcast-to-matrix", np.array(2.), a),
                         ("empty-row-broadcast", np.empty((0, 5)), np.zeros((1, 5))),
                         ("empty-column-broadcast", np.empty((3, 0)), np.zeros(1))):
        check(label, x, y, replay=True)
    check("strided-both", a[::-1, ::-1], o[::-1])
    check("fortran-input", np.asfortranarray(a), o)
    unaligned = np.ndarray(a.shape, dtype=np.float64, buffer=bytearray(a.nbytes + 1), offset=1)
    unaligned[...] = a
    check("unaligned-input", unaligned, o)
    a.setflags(write=False)
    o.setflags(write=False)
    check("readonly-inputs", a, o)
    check("aliased-operands", a, a[0])
    bad_cases = [
        ("rank-one-axis", dict(A=np.ones(3), offset=np.zeros(3)), ValueError),
        ("scalar-axis", dict(A=np.array(1.), offset=np.array(2.)), ValueError),
        ("rank-three", dict(A=np.ones((1, 1, 3)), offset=np.zeros(3)), ValueError),
        ("bad-shape", dict(A=np.ones((3, 5)), offset=np.zeros(4)), ValueError),
        ("empty-still-bad-shape", dict(A=np.empty((0, 5)), offset=np.zeros(4)), ValueError),
        ("zero-width-bad-shape", dict(A=np.empty((3, 0)), offset=np.zeros(2)), ValueError),
        ("float32", dict(A=np.ones((3, 5), dtype=np.float32), offset=o), TypeError),
        ("int64", dict(A=np.ones((3, 5), dtype=np.int64), offset=o), TypeError),
        ("non-native-endian", dict(A=np.ones((3, 5), dtype=">f8"), offset=o), TypeError),
        ("not-ndarray", dict(A=[[1.]], offset=o), TypeError),
        ("bad-offset-even-empty-output", dict(A=np.empty((0, 5)), offset=np.zeros(5, dtype=np.float32)), TypeError),
        ("missing-binding", dict(A=a), TypeError),
        ("extra-binding", dict(A=a, offset=o, extra=a), TypeError),
    ]
    for label, arguments, exception in bad_cases:
        messages = []
        for fn in (e.public, e.trial):
            try:
                fn(**arguments)
            except exception as error:
                messages.append(str(error))
            else:
                raise AssertionError(label)
        assert messages[0] == messages[1], (label, messages)
        records.append(dict(case=label, status="pass", route="same error and message"))

    # Check malformed borrowed descriptors directly, without fabricating data
    # that could be dereferenced. The second descriptor must be checked even
    # when the first matrix has no output rows.
    native = e.jj._native
    owners, views = e.inputs(dict(A=np.empty((0, 3)), offset=np.zeros(3)))
    bad_views = [("null-buffer", native.ArrayView(0, 3, 1, 3, 0)),
                 ("unaligned-buffer", native.ArrayView(1, 3, 1, 3, 0)),
                 ("negative-extent", native.ArrayView(0, 0, 1, -1, 0)),
                 ("count-mismatch", native.ArrayView(0, 0, 1, 3, 0)),
                 ("descriptor-rank", native.ArrayView(0, 0, 3, 0, 0))]
    for label, view in bad_views:
        views[1] = view
        statuses = [e.invoke(entry, views)[0] for entry in
                    (native.library.mojj_python_run_array, e.library.trial_run_array)]
        assert statuses[0] == statuses[1] == native.Status.DOMAIN_ERROR, (label, statuses)
        records.append(dict(case=label, status="pass", route="descriptor error"))

    # Ownership, rebinding, input exporter lifetime, and release on copy errors.
    for name, fn in (("public", e.public), ("trial", e.trial)):
        a = np.arange(15.).reshape(3, 5).copy()
        o = np.zeros(5)
        expected = oracle(a, o)
        first = fn(A=a, offset=o)
        second = fn(A=a, offset=o)
        assert first.flags.owndata and second.flags.owndata
        assert not np.shares_memory(first, second) and not np.shares_memory(first, a)
        first[0] = -123.
        assert exact(second, expected)
        a.fill(25.)
        assert exact(fn(A=a, offset=o), np.full(3, 25.))
        a_ref, o_ref = weakref.ref(a), weakref.ref(o)
        del a, o
        gc.collect()
        assert a_ref() is None and o_ref() is None and exact(second, expected)
        def fail_output(*args):
            raise RuntimeError("copy fixture")

        with patch.dict(fn.__globals__, {"_output": fail_output}):
            with patch.object(e.jj._native.library if name == "public" else
                              fn.__globals__["_native"].library, "mojj_python_release_array",
                              wraps=(e.jj._native.library.mojj_python_release_array if name == "public"
                                     else e.library.trial_release_array)) as released:
                try:
                    fn(A=np.ones((2, 3)), offset=np.zeros(3))
                except RuntimeError:
                    pass
                else:
                    raise AssertionError("output construction error not raised")
                assert released.call_count == 1
        records.append(dict(case=f"{name}-ownership-and-error-release", status="pass", route="checked"))
    return dict(source=SOURCE, names=e.names, program=list(e.program), cases=records,
                raw_payload_mismatches=raw_mismatches,
                numpy_payload_differences=numpy_payload_differences)


def timed(at, indices, checksum):
    value = 0.
    cpu_start = thread_time_ns()
    start = perf_counter_ns()
    for index in indices:
        value += float(at(index))
    elapsed, cpu = perf_counter_ns() - start, thread_time_ns() - cpu_start
    assert value == checksum, (value, checksum)
    return elapsed / len(indices), cpu / len(indices)


def ordered_checksum(expected, indices):
    # Python 3.12+ sum() uses compensated summation; the timed Python and
    # native sinks intentionally use ordinary, ordered Float64 additions.
    value = 0.
    for index in indices:
        value += float(expected[index])
    return value


def cases(seed):
    rng = np.random.default_rng(seed)
    for label, rows, width in (("tiny", 2, 3), ("medium", 53, 137),
                               ("large", 257, 513), ("short-rows", 1024, 32),
                               ("long-rows", 4, 8193), ("strided", 53, 137),
                               ("broadcast-replay", 53, 137), ("nan-replay", 53, 137)):
        a = rng.normal(size=(rows, width))
        offset = rng.normal(size=width)
        if label == "strided":
            storage = np.empty((rows, 2 * width))
            a = storage[::-1, ::2]
            a[...] = rng.normal(size=a.shape)
            offset = offset[::-1]
        if label == "broadcast-replay":
            offset = offset[None, :]
        if label == "nan-replay":
            # Keep the result read by timing finite; full NaN payloads checked
            # outside the timer, and native eligibility/guard checked below.
            a[-1, 0] = np.array([0x7ff8000000000011], dtype=np.uint64).view(np.float64)[0]
        yield label, a, offset


def measurements(e, out, blocks, seeds):
    fields = ("seed", "case", "rows", "width", "layer", "block", "pair", "repeats", "first",
              "public_wall_ns", "trial_wall_ns", "public_cpu_ns", "trial_cpu_ns")
    costs = []
    with (out / "samples.csv").open("w", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(fields)
        for seed in seeds:
            order = random.Random(seed)
            for label, a, offset in cases(seed):
                arguments = dict(A=a, offset=offset)
                expected = e.public(**arguments)
                independent = oracle(a, offset)
                finite = ~np.isnan(independent)
                assert np.array_equal(np.isnan(expected), np.isnan(independent))
                assert exact(expected[finite], independent[finite])
                assert exact(expected, e.trial(**arguments))
                expected_status = TrialStatus.REPLAY if "replay" in label else TrialStatus.OK
                assert e.status(arguments) == expected_status
                owners, views = e.inputs(arguments)
                # ABBA/BAAB blocks: adjacent, real samples of both methods.
                for layer in ("end-to-end", "native-call"):
                    if layer == "end-to-end":
                        public_at = lambda i: e.public(**arguments)[i]
                        trial_at = lambda i: e.trial(**arguments)[i]
                    else:
                        public_at = lambda i: e.native_at(views, False, i)
                        trial_at = lambda i: e.native_at(views, True, i)
                    start = perf_counter_ns()
                    for at in (public_at, trial_at, trial_at, public_at):
                        at(0)
                    average = (perf_counter_ns() - start) / 4
                    repeats = max(4, min(600, int(3_000_000 / average)))
                    size = expected.size - int(label == "nan-replay")
                    indices = [i % size for i in range(repeats)]
                    checksum = ordered_checksum(expected, indices)
                    for block in range(blocks):
                        first_public = bool(order.getrandbits(1))
                        methods = (public_at, trial_at) if first_public else (trial_at, public_at)
                        for pair, sequence in enumerate((methods, methods[::-1])):
                            first, second = [timed(at, indices, checksum) for at in sequence]
                            public_first = first_public != bool(pair)
                            public, trial = (first, second) if public_first else (second, first)
                            writer.writerow((seed, label, *a.shape, layer, block, pair, repeats,
                                             "public" if public_first else "trial", public[0], trial[0], public[1], trial[1]))
                if expected_status == TrialStatus.OK:
                    repeats = max(4, min(600, int(3_000_000 / average)))
                    checksum = ordered_checksum(expected, [i % expected.size for i in range(repeats)])
                    for block in range(blocks):
                        modes = [KernelMode.EAGER, KernelMode.FUSED]
                        order.shuffle(modes)
                        for pair, sequence in enumerate((modes, modes[::-1])):
                            observed = {}
                            for mode in sequence:
                                sink = ct.c_double()
                                elapsed = e.library.trial_repeat(views, repeats, mode, ct.byref(sink))
                                assert elapsed > 0 and sink.value == checksum
                                observed[mode] = elapsed / repeats
                            writer.writerow((seed, label, *a.shape, "kernel-owned-input", block, pair, repeats,
                                             sequence[0].name, observed[KernelMode.EAGER],
                                             observed[KernelMode.FUSED], "", ""))
                # Costs are directly observed components, not subtraction of
                # end-to-end medians. Layout conversion occurs in _inputs.
                status, result, diagnostic = e.invoke(e.jj._native.library.mojj_python_run_array, views)
                e.jj._native.check_status(status, diagnostic)
                try:
                    for block in range(blocks):
                        for component, action in (("python-input-boundary", lambda: e.inputs(arguments)),
                                                  ("python-output-copy", lambda: e.jj._arrays._output(np, result))):
                            cpu_start = thread_time_ns()
                            start = perf_counter_ns()
                            for _ in range(repeats):
                                action()
                            wall, cpu = perf_counter_ns() - start, thread_time_ns() - cpu_start
                            costs.append((seed, label, *a.shape, component, block, repeats, wall / repeats, cpu / repeats))
                        if expected_status == TrialStatus.OK:
                            sink = ct.c_double()
                            elapsed = e.library.trial_repeat(views, repeats, KernelMode.INPUT_COPIES, ct.byref(sink))
                            assert elapsed > 0 and sink.value == repeats * (a.size + offset.size)
                            costs.append((seed, label, *a.shape, "native-input-copies", block, repeats, elapsed / repeats, ""))
                finally:
                    e.library.trial_release_array(result.owner)
                assert exact(expected, e.public(**arguments)) and exact(expected, e.trial(**arguments))
    with (out / "costs.csv").open("w", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(("seed", "case", "rows", "width", "component", "block", "repeats", "wall_ns", "cpu_ns"))
        writer.writerows(costs)


def allocations(e, out, interposer):
    counter = ct.CDLL(str(interposer.resolve()))
    counter.start_measuring.restype = None
    counter.stop_measuring.argtypes = [ct.POINTER(ct.c_uint64), ct.POINTER(ct.c_uint64)]
    counter.stop_measuring.restype = None
    with (out / "allocations.csv").open("w", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(("case", "rows", "width", "method", "calls", "bytes"))
        for label, a, offset in cases(4771):
            arguments = dict(A=a, offset=offset)
            expected = e.public(**arguments)
            for method, function in (("public", e.public), ("trial", e.trial)):
                calls, nbytes = ct.c_uint64(), ct.c_uint64()
                counter.start_measuring()
                try:
                    result = function(**arguments)
                finally:
                    counter.stop_measuring(ct.byref(calls), ct.byref(nbytes))
                assert exact(expected, result) and calls.value > 0
                writer.writerow((label, *a.shape, method, calls.value, nbytes.value))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("installation", type=Path)
    parser.add_argument("library", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--interposer", type=Path)
    parser.add_argument("--blocks", type=int, default=7)
    parser.add_argument("--seeds", type=int, nargs="+", default=[4771, 9323])
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    e = Experiment(args.installation, args.library)
    if args.interposer:
        allocations(e, args.output, args.interposer)
        return
    report = verify(e)
    (args.output / "checks.json").write_text(json.dumps(report, indent=2) + "\n")
    was_enabled = gc.isenabled()
    gc.disable()
    try:
        measurements(e, args.output, args.blocks, args.seeds)
    finally:
        if was_enabled:
            gc.enable()
    print(f"PASS: {len(report['cases'])} correctness cases; "
          f"{len(report['raw_payload_mismatches'])} raw bit mismatches; "
          f"{blocks_label(args.blocks, args.seeds)}")


def blocks_label(blocks, seeds):
    return f"{blocks} paired blocks per case/layer, seeds {seeds}"


if __name__ == "__main__":
    main()
