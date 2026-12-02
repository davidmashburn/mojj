"""Tests are launched against an installed package from a temporary directory."""
from array import array
import ctypes
import gc
import json
import math
import os
from pathlib import Path
import subprocess
import sys
from types import SimpleNamespace
import unittest
from unittest.mock import patch


INSTALL = Path(sys.argv.pop(1)).resolve()
REFERENCE = Path(sys.argv.pop(1))
sys.path.insert(0, str(INSTALL))


def _forbidden(*args, **kwargs):
    raise AssertionError("importing or evaluating Mojj must not launch a process")


# Cover import and every test call, not only one happy-path invocation.
for name in ("Popen", "run", "call", "check_call", "check_output"):
    setattr(subprocess, name, _forbidden)
for name in ("system", "popen", "fork", "forkpty", "posix_spawn", "posix_spawnp"):
    if hasattr(os, name):
        setattr(os, name, _forbidden)

import mojj as jj
from mojj import _native

try:
    import numpy as np
except ImportError:
    np = None


class PlainPythonTests(unittest.TestCase):
    def test_uses_installed_package(self):
        self.assertTrue(Path(jj.__file__).is_relative_to(INSTALL))
        self.assertFalse(Path.cwd().is_relative_to(Path(__file__).resolve().parents[2]))

    def test_scalar_and_flat_sequences(self):
        for _ in range(10):
            self.assertEqual(jj.square(-2.5), 6.25)
            self.assertEqual(jj.square(3), 9.0)
            self.assertIs(type(jj.square(3)), float)
            self.assertEqual(jj.square([1, -2, 3]), [1.0, 4.0, 9.0])
            self.assertEqual(jj.square((1.5,)), [2.25])
            self.assertEqual(jj.mean([1, 2, 3, 4]), 2.5)
            self.assertEqual(jj.mean(-2.5), -2.5)
            self.assertEqual(jj.mean((2,)), 2.0)

    def test_empty(self):
        self.assertEqual(jj.square([]), [])
        self.assertEqual(jj.square(array("d")), [])
        self.assertTrue(math.isnan(jj.mean([])))
        self.assertTrue(math.isnan(jj.mean(array("d"))))

    def test_buffers_and_logical_order(self):
        values = array("d", [0, 1, -2, 3, -4, 5])
        for view, expected in ((memoryview(values)[::2], [0, 4, 16]),
                               (memoryview(values)[::-2], [25, 9, 1]),
                               (memoryview(values)[1:1], [])):
            with view:
                self.assertEqual(jj.square(view), expected)
        self.assertEqual(jj.square(memoryview(values).toreadonly()), [0, 1, 4, 9, 16, 25])
        self.assertEqual(jj.mean(memoryview(values)[::-2]), 3.0)
        self.assertEqual(jj.square((ctypes.c_double * 2)(-2, 3)), [4, 9])

    def test_output_independence(self):
        values = array("d", [2, 3])
        result = jj.square(values)
        values[0] = 100
        del values
        gc.collect()
        self.assertEqual(result, [4, 9])
        result[0] = -1
        self.assertEqual(jj.square([2, 3]), [4, 9])

    def test_special_floats(self):
        for value in (float("inf"), float("-inf")):
            self.assertEqual(jj.square(value), float("inf"))
            self.assertEqual(jj.mean(value), value)
        self.assertTrue(math.isnan(jj.square(float("nan"))))
        self.assertTrue(math.isnan(jj.mean([float("nan")])))
        self.assertEqual(math.copysign(1, jj.square(-0.0)), 1)
        self.assertEqual(math.copysign(1, jj.mean(-0.0)), -1)
        self.assertEqual(jj.square(1e308), float("inf"))

    def test_invalid_types_and_shapes(self):
        for function in (jj.square, jj.mean):
            for value in (True, False, [True], ["1"], "2", None, {1: 2}, (x for x in [1]),
                          array("f", [1]), array("i", [1]), b"12345678"):
                with self.subTest(function=function.__name__, value=repr(value)):
                    with self.assertRaises(TypeError):
                        function(value)
            for value in ([[1]], [[1], [2, 3]], [1, (2,)]):
                with self.assertRaises(ValueError):
                    function(value)
            for value in (2**53 + 1, 10**400, [2**53 + 1]):
                with self.assertRaises(OverflowError):
                    function(value)
        self.assertEqual(jj.mean(2**54), float(2**54))
        self.assertEqual(jj.square(2), 4)


class PreparedTests(unittest.TestCase):
    def test_compiled_parity(self):
        prepared = {}
        rows = REFERENCE.read_text().splitlines()
        self.assertEqual(len(rows), 132)
        errors = 0
        for row in rows:
            phrase, source, expected = row.split("\t")
            if phrase not in prepared:
                prepared[phrase] = jj.prepare(phrase)
            with self.subTest(phrase=phrase, source=source):
                values = [float(x) for x in source[1:-1].split(",") if x.strip()]
                if expected.startswith("error "):
                    with self.assertRaisesRegex(ValueError, ".+") as native_error:
                        prepared[phrase](array("d", values))
                    self.assertEqual(str(native_error.exception), expected.removeprefix("error "))
                    errors += 1
                    with self.assertRaises(ValueError) as caught:
                        prepared[phrase](values)
                    self.assertEqual(str(caught.exception), expected.removeprefix("error "))
                    self.assertEqual(prepared[phrase]([]), 0.0)
                    continue
                if expected.startswith("["):
                    vector = [float(x) for x in expected[1:-1].split(",") if x.strip()]
                    for value in (values, array("d", values)):
                        self.assertEqual([x.hex() for x in prepared[phrase](value)],
                                         [x.hex() for x in vector])
                    continue
                observed = prepared[phrase](values)
                answer = float(expected)
                if math.isnan(answer):
                    self.assertTrue(math.isnan(observed))
                else:
                    self.assertEqual(observed.hex(), answer.hex())
        self.assertGreater(errors, 0)

    def test_prepared_vector_phrases(self):
        values = [-2., 0., 3.]
        for phrase, expected in [
            ("square", [4., 0., 9.]), ("minus", [2., -0., -3.]),
            ("minus of square", [-4., -0., -9.]), ("square of minus", [4., 0., 9.]),
            ("square of square of minus", [16., 0., 81.]),
            ("minus sum", [-3., -1., 2.]), ("square minus tally", [1., -3., 6.]),
        ]:
            fn = jj.prepare(phrase)
            for value in (values, tuple(values), array("d", values), memoryview(array("d", values))):
                with self.subTest(phrase=phrase, kind=type(value)):
                    result = fn(value=value)
                    self.assertIs(type(result), list)
                    self.assertEqual([x.hex() for x in result], [x.hex() for x in expected])
                    self.assertIsNot(result, fn(value))
            self.assertEqual(fn([]), [])
        with self.assertRaisesRegex(ValueError, "rank-one"):
            fn(1.)
        with self.assertRaises(TypeError):
            fn(array("f", values))
        self.assertEqual(fn(values), [1., -3., 6.])

    def test_prepare_diagnostics(self):
        for phrase, pattern in [
            ("sum of )", "Mojj syntax at byte"),
            ("sum of sqrt", "byte 7: 'sqrt'.*unsupported as a monad"),
            ("sum equal tally", "byte 4: 'equal'.*unsupported as a dyad"),
            ("minus insert", "byte 0: 'minus'.*unsupported as an insertion operand"),
            ("1 2", "noun sentence"),
            ("sum of café", "expected ASCII"), (" " * 513, "512 ASCII bytes"),
        ]:
            with self.subTest(phrase=phrase), self.assertRaisesRegex(ValueError, pattern):
                jj.prepare(phrase)
        with self.assertRaises(TypeError):
            jj.prepare(b"sum")

    def test_borrowed_buffer_lifetime(self):
        data = array("d", [3, 4])
        energy = jj.prepare("sum of square")
        with patch.object(jj, "_prepare", side_effect=AssertionError("unexpected copy")):
            self.assertEqual(energy(data), 25)
            with memoryview(data).toreadonly() as readonly:
                self.assertEqual(energy(value=readonly), 25)
        data.append(5)
        self.assertEqual(energy(data), 50)
        data[0] = 1
        self.assertEqual(energy(data), 42)
        data.append(6)

    def test_reuse_and_layout(self):
        reduction = jj.prepare("sum minus tally")
        other = jj.prepare("times insert")
        data = array("d", [8, 2, 4, -3])
        self.assertEqual(reduction(memoryview(data)[::-2]), -3.0)
        self.assertEqual(other([]), 1.0)
        with self.assertRaisesRegex(ValueError, "rank-one"):
            reduction(2.0)
        self.assertEqual(reduction([]), 0.0)
        self.assertEqual(other([3, 4]), 12.0)


class NativeContractTests(unittest.TestCase):
    def setUp(self):
        self.source = (ctypes.c_double * 2)(2, 3)
        self.output = (ctypes.c_double * 2)(123, 456)
        self.diagnostic = (ctypes.c_uint8 * 128)()
        self.function = _native.library.mojj_python_square_vector

    def test_wire_contract(self):
        self.assertEqual(_native.library.mojj_python_abi_version(), 4)
        for wire, member in ((0, _native.Status.OK), (1, _native.Status.INVALID_ARGUMENT),
                             (2, _native.Status.SIZE_OVERFLOW), (3, _native.Status.DOMAIN_ERROR),
                             (4, _native.Status.NATIVE_ERROR)):
            self.assertIs(_native.Status(wire), member)
            self.assertEqual(member.value, wire)

    def test_array_result_lifetime_and_errors(self):
        # Private wire program for the sum of the first input.
        program = bytes([17, 0, 20])
        address = ctypes.addressof(self.source)
        result = _native.ArrayResult(0, 0, -1, 0, 0)

        def evaluate(view):
            return _native.library.mojj_python_run_array(
                program, len(program), ctypes.byref(view), 1, ctypes.byref(result),
                self.diagnostic, len(self.diagnostic),
            )

        for pointer, count in ((None, 2), (address + 1, 2), (address, 1)):
            view = _native.ArrayView(pointer, count, 1, 2, 0)
            self.assertEqual(evaluate(view), _native.Status.DOMAIN_ERROR)
            self.assertEqual((result.owner, result.rank), (0, -1))
        self.assertEqual(evaluate(_native.ArrayView(address, 2, 1, 2, 0)), _native.Status.OK)
        try:
            self.assertEqual(result.rank, 0)
            self.assertEqual(ctypes.c_double.from_address(result.data).value, 5.)
        finally:
            _native.library.mojj_python_release_array(result.owner)

    def test_failures_preserve_output_and_next_call_works(self):
        max_count = sys.maxsize // 8
        cases = [
            (self.source, 2, self.output, 1, _native.Status.INVALID_ARGUMENT),
            (self.source, -1, self.output, 2, _native.Status.INVALID_ARGUMENT),
            (self.source, 2, self.output, -1, _native.Status.INVALID_ARGUMENT),
            (ctypes.cast(ctypes.c_void_p(-8), _native.DOUBLE_POINTER),
             2, self.output, 2, _native.Status.INVALID_ARGUMENT),
            (self.source, 2, ctypes.cast(ctypes.c_void_p(-8), _native.DOUBLE_POINTER),
             2, _native.Status.INVALID_ARGUMENT),
            (self.source, max_count + 1, self.output, 2, _native.Status.SIZE_OVERFLOW),
            (self.source, 2, self.output, max_count + 1, _native.Status.SIZE_OVERFLOW),
            (None, 1, self.output, 2, _native.Status.INVALID_ARGUMENT),
            (self.source, 1, None, 1, _native.Status.INVALID_ARGUMENT),
            (ctypes.cast(ctypes.c_void_p(ctypes.addressof(self.source) + 1), _native.DOUBLE_POINTER),
             1, self.output, 2, _native.Status.INVALID_ARGUMENT),
        ]
        for source, count, output, capacity, expected in cases:
            with self.subTest(count=count, capacity=capacity, status=expected):
                status = self.function(source, count, output, capacity, self.diagnostic, len(self.diagnostic))
                self.assertIs(_native.Status(status), expected)
                self.assertEqual(list(self.output), [123, 456])
                self.assertTrue(bytes(self.diagnostic).split(b"\0", 1)[0])
                self.assertEqual(jj.square([2, 3]), [4, 9])

    def test_diagnostic_bounds_and_null_zero_length(self):
        diagnostic = (ctypes.c_uint8 * 3)(77, 88, 99)
        status = self.function(self.source, 2, self.output, 1, diagnostic, 2)
        self.assertIs(_native.Status(status), _native.Status.INVALID_ARGUMENT)
        self.assertEqual(diagnostic[1], 0)
        self.assertEqual(diagnostic[2], 99)
        self.assertIs(_native.Status(self.function(None, 0, None, 0, None, 0)), _native.Status.OK)
        status = self.function(self.source, 2, self.output, 2, None, 1)
        self.assertIs(_native.Status(status), _native.Status.INVALID_ARGUMENT)
        self.assertEqual(list(self.output), [123, 456])
        status = self.function(self.source, 2, self.output, 2, diagnostic, -1)
        self.assertIs(_native.Status(status), _native.Status.INVALID_ARGUMENT)
        self.assertEqual(list(self.output), [123, 456])

    def test_scalar_and_mean_capacities(self):
        status = _native.library.mojj_python_square_scalar(2, self.output, 0, self.diagnostic, 128)
        self.assertIs(_native.Status(status), _native.Status.INVALID_ARGUMENT)
        status = _native.library.mojj_python_mean_vector(None, 0, self.output, 0, self.diagnostic, 128)
        self.assertIs(_native.Status(status), _native.Status.INVALID_ARGUMENT)
        self.assertEqual(list(self.output), [123, 456])

    def test_python_exception_translation(self):
        for member, exception in ((_native.Status.INVALID_ARGUMENT, ValueError),
                                  (_native.Status.SIZE_OVERFLOW, OverflowError),
                                  (_native.Status.DOMAIN_ERROR, ValueError),
                                  (_native.Status.NATIVE_ERROR, RuntimeError)):
            with self.assertRaises(exception):
                _native.check_status(member.value, self.diagnostic)
        with self.assertRaisesRegex(RuntimeError, "unknown native status 99"):
            _native.check_status(99, self.diagnostic)

    def test_prepared_buffers_are_transactional(self):
        program = (ctypes.c_uint8 * 8)(*[17] * 8)
        size = ctypes.c_ssize_t(-1)
        prepare = _native.library.mojj_python_prepare
        for source, capacity in [(b"sum of )", 8), (b"sum", 0)]:
            status = prepare(source, len(source), program, capacity, ctypes.byref(size),
                             self.diagnostic, len(self.diagnostic))
            self.assertNotEqual(status, 0)
            self.assertEqual(list(program), [17] * 8)
            self.assertEqual(size.value, -1)
        status = prepare(b"sum", 3, program, 8, ctypes.byref(size), self.diagnostic, 128)
        self.assertEqual(status, 0)
        run = _native.library.mojj_python_run_prepared
        valid = bytes(program[:size.value])
        for invalid in [b"", b"\xff", valid * 193, valid[:1],
                        valid[:1] + b"\xff" + valid[2:], valid[:-1] + b"\xff"]:
            status = run(invalid, len(invalid), self.source, 2, self.output, 2, self.diagnostic, 128)
            self.assertNotEqual(status, 0)
            self.assertEqual(list(self.output), [123, 456])

    def test_prepared_vector_buffers(self):
        program = (ctypes.c_uint8 * 8)()
        size = ctypes.c_ssize_t()
        prepare = _native.library.mojj_python_prepare
        self.assertEqual(prepare(b"square", 6, program, 8, ctypes.byref(size), self.diagnostic, 128), 0)
        valid = bytes(program[:size.value])
        run = _native.library.mojj_python_run_prepared
        self.assertEqual(run(valid, len(valid), None, 0, None, 0, None, 0), 0)
        self.assertNotEqual(run(valid, len(valid), self.output, 2, self.output, 2,
                                self.diagnostic, 128), 0)
        self.assertEqual(list(self.output), [123, 456])
        for code, capacity in [(valid, 1), (valid[:1], 2), (valid + b"\xff", 2)]:
            self.assertNotEqual(run(code, len(code), self.source, 2, self.output, capacity,
                                    self.diagnostic, 128), 0)
            self.assertEqual(list(self.output), [123, 456])

    def test_loader_diagnostics(self):
        with patch.object(ctypes, "PyDLL", side_effect=OSError("synthetic runtime missing")):
            with self.assertRaisesRegex(ImportError, "synthetic runtime missing"):
                _native._load()
        version = lambda: 99
        with patch.object(ctypes, "PyDLL", return_value=SimpleNamespace(mojj_python_abi_version=version)):
            with self.assertRaisesRegex(ImportError, "ABI mismatch.*expected 4, got 99"):
                _native._load()


@unittest.skipIf(np is None, "NumPy is optional and absent from this interpreter")
class NumpyTests(unittest.TestCase):
    def test_scientific_oracle(self):
        fixture = Path(__file__).resolve().parents[2] / "tests/numpy/fixtures.json"
        corpus = json.loads(fixture.read_text())

        def as_array(record):
            bits = np.array([int(word, 16) for word in record["bits"]], dtype=np.uint64)
            return bits.view(np.float64).reshape(record["shape"])

        def call(case):
            right = as_array(case["y"])
            if case["operation"] == "numpy.add":
                return jj.prepare("A numpy_add B")(B=right, A=as_array(case["x"]))
            verb = {"numpy.diff": "numpy_diff", "numpy.sum": "numpy_sum"}[case["operation"]]
            if "axis" in case:
                axis = str(case["axis"]).replace("-", "_")
                verb = f"{verb} axis {axis}"
            return jj.prepare(f"{verb} A")(A=right)

        for case in corpus["successes"]:
            if any(len(case[name]["shape"]) > 2 for name in ("x", "y") if name in case):
                continue
            with self.subTest(case=case["name"]):
                observed = call(case)
                expected = as_array(case["expected"])
                self.assertIs(type(observed), np.ndarray)
                self.assertEqual(observed.dtype, expected.dtype)
                self.assertEqual(observed.shape, expected.shape)
                self.assertTrue(observed.flags.owndata)
                for actual, want, bound in zip(observed.flat, expected.flat, case["absolute_bounds"], strict=True):
                    if math.isnan(want):
                        self.assertTrue(math.isnan(actual))
                    elif bound == 0.0 or math.isinf(want) or (actual == 0.0 and want == 0.0):
                        self.assertEqual(actual.hex(), want.hex())
                    else:
                        self.assertLessEqual(abs(actual - want), bound)

        for case in corpus["failures"]:
            with self.subTest(case=case["name"]), self.assertRaises(ValueError):
                call(case)

    def test_prepared_array_pipeline(self):
        pipeline = jj.prepare("numpy_sum axis 1 numpy_diff axis 1 A numpy_add offset")
        matrix = np.array([[1., 2., 4.], [3., 5., 8.]])
        offset = np.array([10., 20., 30.])
        np.testing.assert_array_equal(pipeline(offset=offset, A=matrix), [23., 25.])
        matrix.flags.writeable = False
        unaligned = np.ndarray(matrix.shape, dtype=np.float64, buffer=bytearray(matrix.nbytes + 1), offset=1)
        unaligned[...] = matrix
        for value in (matrix, matrix[:, ::-1], matrix.T, unaligned, matrix[:0], matrix[:, :0],
                      matrix[:, :1], np.broadcast_to(matrix[:1], (3, 3))):
            with self.subTest(shape=value.shape, strides=value.strides):
                offset_view = offset[:value.shape[1]][::-1]
                expected = np.diff(value + offset_view, axis=1).sum(axis=1)
                actual = pipeline(A=value, offset=offset_view)
                np.testing.assert_array_equal(actual, expected)
                self.assertTrue(actual.flags.owndata)
                self.assertFalse(np.shares_memory(actual, value))
        for kwargs in ({"A": matrix}, {"A": matrix, "offset": offset, "unused": offset}):
            with self.assertRaises(TypeError):
                pipeline(**kwargs)
        with self.assertRaises(TypeError):
            pipeline(matrix, offset)
        with self.assertRaises(ValueError):
            pipeline(A=matrix, offset=np.arange(4, dtype=np.float64))
        with self.assertRaises(TypeError):
            pipeline(A=matrix.astype(np.int64), offset=offset)
        with self.assertRaises(TypeError):
            pipeline(A=matrix.astype(matrix.dtype.newbyteorder()), offset=offset)
        with self.assertRaises(TypeError):
            pipeline(A=matrix.tolist(), offset=offset)
        with self.assertRaises(ValueError):
            pipeline(A=matrix[None, :, :], offset=offset)
        output = pipeline(A=matrix, offset=offset)
        offset[:] = 0
        np.testing.assert_array_equal(output, [23., 25.])
        np.testing.assert_array_equal(pipeline(A=matrix, offset=offset), [3., 5.])

    def test_row_region_grouping_and_composition(self):
        rng = np.random.default_rng(18)
        additions = jj.prepare("A numpy_add offset")
        differences = jj.prepare("numpy_diff axis 1 A")
        sums = jj.prepare("numpy_sum axis 1 A")
        full = jj.prepare("numpy_sum axis 1 numpy_diff A numpy_add offset")
        add_only = jj.prepare("numpy_sum axis 1 A numpy_add offset")
        diff_only = jj.prepare("numpy_sum axis 1 numpy_diff A")
        nested = jj.prepare("(numpy_sum axis 1 numpy_diff A numpy_add offset) numpy_add bias")
        for width in (0, 1, 8, 9, 128, 129, 130, 258):
            with self.subTest(width=width):
                matrix = np.ldexp(rng.normal(size=(4, width)), rng.integers(-90, 90, (4, width)))
                offset = np.ldexp(rng.normal(size=width), rng.integers(-90, 90, width))
                added = additions(A=matrix, offset=offset)
                target = sums(A=differences(A=added))
                for actual, expected in (
                    (full(A=matrix, offset=offset), target),
                    (add_only(A=matrix, offset=offset), sums(A=added)),
                    (diff_only(A=matrix), sums(A=differences(A=matrix))),
                    (nested(A=matrix, offset=offset, bias=np.ones(4)), target + 1.0),
                ):
                    np.testing.assert_array_equal(actual.view(np.uint64), expected.view(np.uint64))
                    self.assertTrue(actual.flags.owndata)
        special = np.array([[np.nan, 1., np.inf], [-0., 0., -0.], [np.inf, np.inf, -np.inf]])
        zeros = np.zeros(3)
        expected = sums(A=differences(A=additions(A=special, offset=zeros)))
        actual = full(A=special, offset=zeros)
        np.testing.assert_array_equal(actual.view(np.uint64), expected.view(np.uint64))
        # Rank-one operands use their original signed axes on eager fallback.
        vector = np.array([1., 4., 2.])
        with self.assertRaisesRegex(ValueError, "axis out of range"):
            full(A=vector, offset=vector)
        fallback = jj.prepare("numpy_sum axis _1 numpy_diff A numpy_add offset")
        np.testing.assert_array_equal(fallback(A=vector, offset=vector), 2.)
        # Singleton broadcast and full-matrix offset also take the eager path.
        matrix = np.arange(15.).reshape(3, 5)
        for offset in (np.ones(1), matrix):
            np.testing.assert_array_equal(full(A=matrix, offset=offset), np.diff(matrix + offset).sum(axis=1))

    def test_prepared_array_names_and_expression_order(self):
        values = np.array([[3., 5., 9.], [1., 2., 4.]])
        fn = jj.prepare("(numpy_sum axis 0 samples) numpy_add (numpy_diff weights)")
        weights = np.array([5., 2., 3., 1.])
        np.testing.assert_array_equal(fn(samples=values, weights=weights), [1., 8., 11.])
        twice = jj.prepare("samples numpy_add samples")
        np.testing.assert_array_equal(twice(samples=values), values * 2)

    def test_prepared_views(self):
        reduce = jj.prepare("sum of square")
        base = np.array([1., -2., 4., 3.])
        readonly = base.copy()
        readonly.flags.writeable = False
        unaligned = np.ndarray((4,), dtype=np.float64, buffer=bytearray(33), offset=1)
        unaligned[:] = base
        for view in [base, readonly, unaligned, base[::-2], base[:0],
                     np.broadcast_to(base[1:2], (4,))]:
            self.assertEqual(reduce(view), np.square(view).sum())


    def test_prepared_ndarray_output(self):
        fn = jj.prepare("minus of square")
        base = np.array([float("inf"), -0., 1.5, float("nan"), -2.])
        base.flags.writeable = False
        unaligned = np.ndarray(base.shape, dtype=np.float64, buffer=bytearray(base.nbytes + 1), offset=1)
        unaligned[:] = base
        for value in (base, base[::2], base[::-1], base[:0], base[:1],
                      np.broadcast_to(base[1:2], (4,)), unaligned):
            with self.subTest(shape=value.shape, strides=value.strides):
                output = fn(value)
                expected = -(value * value)
                self.assertIs(type(output), np.ndarray)
                self.assertEqual(output.dtype, np.dtype("float64"))
                self.assertTrue(output.flags.owndata)
                self.assertFalse(np.shares_memory(value, output))
                np.testing.assert_array_equal(output, expected)
                np.testing.assert_array_equal(np.signbit(output[output == 0]), np.signbit(expected[expected == 0]))
        # An eight-byte offset and a scalar tail exercise the SIMD map passes.
        offset = np.arange(20, dtype=np.float64)[1:]
        chain = jj.prepare("minus of square of square")
        np.testing.assert_array_equal(chain(offset), -np.square(np.square(offset)))
        with patch.object(jj, "_prepare", side_effect=AssertionError("unexpected input copy")):
            output = fn(base)
            self.assertIs(type(fn(memoryview(base))), list)
        self.assertIsNot(output, fn(base))
        del base
        gc.collect()
        output[1] = 7.
        self.assertEqual(output[1], 7.)
        with self.assertRaises(ValueError):
            fn(np.asarray(1.))
        with self.assertRaises(TypeError):
            fn(np.zeros(4, dtype=np.int64))

    def test_scalar_singleton_and_strides(self):
        base = np.arange(12, dtype=np.float64)
        cases = [np.array(-2.5), base[:1], base[::3], base[::-2], base[:0],
                 np.broadcast_to(np.array(-3.0), (4,))]
        readonly = base.copy()
        readonly.flags.writeable = False
        cases.append(readonly)
        raw = bytearray(1 + 3 * 8)
        unaligned = np.ndarray((3,), dtype=np.float64, buffer=raw, offset=1)
        unaligned[:] = [1.5, -2, 4]
        self.assertFalse(unaligned.flags.aligned)
        cases.append(unaligned)
        for values in cases:
            with self.subTest(shape=values.shape, strides=values.strides):
                result = jj.square(values)
                np.testing.assert_array_equal(result, np.square(values))
                if values.ndim == 0:
                    self.assertIs(type(result), float)
                else:
                    self.assertIsInstance(result, np.ndarray)
                    self.assertEqual(result.dtype, np.dtype("float64"))
                    self.assertEqual(result.shape, values.shape)
                    self.assertTrue(result.flags.owndata)
                    self.assertFalse(np.shares_memory(result, values))
                expected_mean = float("nan") if values.size == 0 else float(np.mean(values))
                result_mean = jj.mean(values)
                if math.isnan(expected_mean):
                    self.assertTrue(math.isnan(result_mean))
                else:
                    self.assertEqual(result_mean, expected_mean)

    def test_ownership_after_gc(self):
        values = np.arange(6, dtype=np.float64)[::-2]
        result = jj.square(values)
        values[:] = 100
        del values
        gc.collect()
        np.testing.assert_array_equal(result, [25, 9, 1])
        result[0] = -1
        self.assertEqual(result[0], -1)

    def test_wrong_dtypes_and_rank(self):
        for dtype in (np.float32, np.int64, np.complex128, object,
                      np.dtype([("x", "f8")]), np.dtype(">f8" if sys.byteorder == "little" else "<f8")):
            values = np.zeros(3, dtype=dtype)
            for function in (jj.square, jj.mean):
                with self.subTest(dtype=dtype, function=function.__name__):
                    with self.assertRaises(TypeError):
                        function(values)
        for function in (jj.square, jj.mean):
            with self.assertRaises(ValueError):
                function(np.zeros((1, 2), dtype=np.float64))


if __name__ == "__main__":
    print(f"Installed package: {jj.__file__}; NumPy: {None if np is None else np.__version__}", flush=True)
    unittest.main(verbosity=2)
