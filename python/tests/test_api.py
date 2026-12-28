"""Tests are launched against an installed package from a temporary directory."""
from array import array
import ast
import csv
import ctypes
import gc
from importlib.util import find_spec
import json
import math
import os
from pathlib import Path
import struct
import subprocess
import sys
from types import SimpleNamespace
import unittest
from unittest.mock import patch
import warnings
import weakref


INSTALL = Path(sys.argv.pop(1)).resolve()
REFERENCE = Path(sys.argv.pop(1))
sys.path.insert(0, str(INSTALL))


def phrase_aliases():
    inventory = Path(__file__).resolve().parents[2] / "docs/inventory/reach-dec23"
    with (inventory / "phrase-aliases.csv").open(newline="") as stream:
        rows = list(csv.DictReader(stream))
    aliases = {row["api"]: row["phrase"] for row in rows}
    if len(aliases) != len(rows):
        raise ValueError("duplicate upstream phrase alias")
    return aliases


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

if find_spec("numpy") is None:
    np = None
else:
    import numpy as np

NUMPY_PREDICATES = (
    ("numpy.isfinite", np.isfinite),
    ("numpy.isinf", np.isinf),
    ("numpy.isnan", np.isnan),
    ("numpy.signbit", np.signbit),
    ("numpy.isposinf", np.isposinf),
    ("numpy.isneginf", np.isneginf),
    ("numpy.logical_not", np.logical_not),
) if np is not None else ()


requires_scipy = unittest.skipIf(find_spec("scipy") is None, "SciPy oracle is unavailable")


def read_noun(field):
    dims, dtype, values = field.split(":")
    shape = tuple(ast.literal_eval(dims))
    data = ast.literal_eval(values)
    if len(data) != math.prod(shape):
        raise ValueError(f"Invalid compiled reference for shape {shape}")
    return shape, dtype, data


def plain_noun(field):
    shape, dtype, data = read_noun(field)
    # The positional API converts integer results such as tally to Float64.
    if dtype == "float64":
        values = array("d")
        values.frombytes(array("Q", data).tobytes())
    else:
        values = array("d", data)
    return shape, values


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
    def test_upstream_identity_does_not_register_a_spelling(self):
        aliases = phrase_aliases()
        self.assertEqual(len(aliases), 124)
        for name in aliases:
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "unknown qualified word") as failure:
                jj.prepare(name + " A")
            self.assertIn("'" + name + "'", str(failure.exception))

    def test_qualified_lookup_diagnostics(self):
        for name in ("numpy.missing", "numpy.sum.extra", "scipy.special.entr.extra",
                     "scipy.special.log.expit", "numpy.abs", "scipy.sparse.csr.matvec"):
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "unknown qualified word") as failure:
                jj.prepare("  " + name + " A")
            self.assertIn("byte 2", str(failure.exception))
            self.assertIn("'" + name + "'", str(failure.exception))
        for name in ("numpy.sum", "numpy.custom", "scipy.special.entr"):
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "byte 9: qualified definitions are reserved") as failure:
                jj.prepare(f"modifier {name} f is f\nnumpy.sum A")
            self.assertIn("'" + name + "'", str(failure.exception))

    def test_scalar_derivatives(self):
        cases = [
            ("identity derivative", lambda x: 1.0),
            ("times derivative", lambda x: 1.0),
            ("increment derivative", lambda x: 1.0),
            ("decrement derivative", lambda x: 1.0),
            ("(square of increment) derivative", lambda x: 2.0 * (x + 1.0)),
            ("(square of decrement) derivative", lambda x: 2.0 * (x - 1.0)),
            ("4.25: derivative", lambda x: 0.0),
            ("square derivative", lambda x: 2.0 * x),
            ("sin derivative", math.cos),
            ("numpy.tanh derivative", lambda x: 1.0 - math.tanh(x) ** 2),
            ("(square plus sin) derivative", lambda x: 2.0 * x + math.cos(x)),
            ("(square times sin) derivative", lambda x: 2.0 * x * math.sin(x) + x * x * math.cos(x)),
            ("(square of sin) derivative", lambda x: 2.0 * math.sin(x) * math.cos(x)),
            ("(square atop sin) derivative", lambda x: 2.0 * math.sin(x) * math.cos(x)),
            ("(square & sin) derivative", lambda x: 2.0 * math.sin(x) * math.cos(x)),
            ("square derivative of sin", lambda x: 2.0 * math.sin(x)),
            ("square of sin derivative", lambda x: math.cos(x) ** 2),
            ("square derivative derivative", lambda x: 2.0),
            ("(3&*) derivative", lambda x: 3.0),
            ("modifier slope u is u derivative\nsquare slope", lambda x: 2.0 * x),
        ]
        for phrase, oracle in cases:
            prepared = jj.prepare(phrase)
            for x in [-2.0, -0.5, 0.0, 0.25, 1.5, 2.0]:
                with self.subTest(phrase=phrase, x=x):
                    result = prepared(x)
                    self.assertIs(type(result), float)
                    self.assertAlmostEqual(result, oracle(x), delta=2e-13)
            with self.assertRaisesRegex(ValueError, "requires a scalar argument"):
                prepared([1.0])
            self.assertAlmostEqual(prepared(0.25), oracle(0.25), delta=2e-13)
        for phrase in ["floor derivative", "sum derivative", "numpy.exp derivative"]:
            with self.subTest(phrase=phrase), self.assertRaisesRegex(ValueError, "derivative does not support"):
                jj.prepare(phrase)

    def test_scalar_support_preserves_vector_surface(self):
        for phrase in ["sum @ square", "sum & square", "identity", "increment", "decrement", "3:", "3&*", "numpy.sin", "minus reflex", "divide reflex"]:
            with self.subTest(phrase=phrase), self.assertRaisesRegex(ValueError, "unsupported as a monad"):
                jj.prepare(phrase)
        unused = jj.prepare("modifier slope u is u derivative\nsum")
        self.assertEqual(unused([1.0, 2.0, 3.0]), 6.0)

    def test_shared_modifier_preparation(self):
        twice = "modifier twice f is f of f\n"
        with self.assertRaisesRegex(ValueError, "bounded instruction budget"):
            jj.prepare(twice + "negate" + " twice" * 16)
        with self.assertRaisesRegex(ValueError, "insufficient prepared program capacity"):
            jj.prepare(twice + "(numpy.negative" + " twice" * 15 + ") x")
        slope = jj.prepare(twice + "square derivative twice")
        self.assertEqual(slope(3.0), 12.0)
        with self.assertRaisesRegex(ValueError, "requires a scalar argument"):
            slope([3.0])

    def test_compiled_parity(self):
        prepared = {}
        rows = REFERENCE.read_text().splitlines()
        self.assertEqual(len(rows), 46 * 8 + 6 * 4)
        errors = 0
        self.assertEqual(len(rows), len(set(rows)))
        for row in rows:
            phrase, source, expected = row.split("\t")
            with self.subTest(phrase=phrase, source=source):
                if phrase not in prepared:
                    prepared[phrase] = jj.prepare(phrase)
                evaluate = prepared[phrase]
                shape, data = plain_noun(source)
                inputs = (list(data), data) if shape else (data[0],)
                for value in inputs:
                    if expected.startswith("error "):
                        with self.assertRaises(ValueError) as caught:
                            evaluate(value)
                        self.assertEqual(str(caught.exception), expected.removeprefix("error "))
                        errors += 1
                        self.assertEqual(evaluate([]), 0.0)
                        continue
                    dims, answer = plain_noun(expected)
                    actual = evaluate(value)
                    self.assertIs(type(actual), list if dims else float)
                    result = array("d", actual if dims else [actual])
                    self.assertEqual(result.tobytes(), answer.tobytes())
        self.assertGreater(errors, 0)
        self.assertEqual(len(prepared), 46 + 6)

    def test_sign_before_reduction(self):
        for phrase in ("sum of sign", "sum of *"):
            with self.subTest(phrase=phrase):
                self.assertEqual(jj.prepare(phrase)([-2., 0., 3., 5.]), 1.)

    def test_times_uses_multiplication(self):
        signaling_nan, = struct.unpack(">d", bytes.fromhex("7ff0000000000001"))
        values = array("d", [-0., signaling_nan, math.inf])
        expected = array("d", (1. * x for x in values))
        self.assertEqual(array("d", jj.prepare("times")(values)).tobytes(), expected.tobytes())

    def test_prepared_vector_phrases(self):
        values = [-2., 0., 3.]
        for phrase, expected in [
            ("times", values), ("sign", [-1., 0., 1.]), ("*", [-1., 0., 1.]),
            ("square", [4., 0., 9.]), ("minus", [2., -0., -3.]),
            ("times reflex", [4., 0., 9.]), ("plus reflex", [-4., 0., 6.]),
            ("double", [-4., 0., 6.]),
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
            ("sum of nand", "byte 7: 'nand' takes two arguments"),
            ("square insert", "byte 0: 'square' takes one argument"),
            ("double reflex", "byte 0: 'double' takes one argument"),
            ("sign reflex", "byte 0: 'sign' takes one argument"),
            ("nor", "byte 0: 'nor' takes two arguments"),
            ("sum of (minus reflex)", "byte 14: 'reflex'.*unsupported as a monad"),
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
        self.assertEqual(_native.library.mojj_python_abi_version(), 5)
        for wire, member in ((0, _native.Status.OK), (1, _native.Status.INVALID_ARGUMENT),
                             (2, _native.Status.SIZE_OVERFLOW), (3, _native.Status.DOMAIN_ERROR),
                             (4, _native.Status.NATIVE_ERROR)):
            self.assertIs(_native.Status(wire), member)
            self.assertEqual(member.value, wire)

    def test_shared_array_program_respects_caller_capacity(self):
        # Prefix and name use four bytes. 94 unary operations use two
        # bytes each, and the final reduction uses the last byte.
        chain = " of ".join("numpy.negative" + " twice" * n for n in (6, 4, 3, 2, 1))
        source = f"modifier twice f is f of f\n(numpy.sum of ({chain})) x".encode("ascii")
        size = _native.PROGRAM_CAPACITY
        oversized = ("modifier twice f is f of f\n(numpy.negative" + " twice" * 15 + ") x").encode("ascii")
        for phrase, capacity in ((source, 0), (source, size - 1), (source, size), (oversized, 1)):
            with self.subTest(capacity=capacity):
                output = (ctypes.c_uint8 * size)(*([255] * size))
                written = ctypes.c_ssize_t(-1)
                status = _native.library.mojj_python_prepare(
                    phrase, len(phrase), output, capacity, ctypes.byref(written),
                    self.diagnostic, len(self.diagnostic),
                )
                if capacity == size:
                    self.assertIs(_native.Status(status), _native.Status.OK)
                    self.assertEqual(written.value, size)
                    self.assertEqual(bytes(output[4:-1]), bytes(output[4:6]) * 94)
                else:
                    self.assertIs(_native.Status(status), _native.Status.INVALID_ARGUMENT)
                    self.assertEqual(written.value, -1)
                    self.assertEqual(bytes(output), bytes([255]) * size)

    def test_reflex_uses_existing_map_programs(self):
        def program(source):
            source = source.encode("ascii")
            output = (ctypes.c_uint8 * _native.PROGRAM_CAPACITY)()
            written = ctypes.c_ssize_t()
            status = _native.library.mojj_python_prepare(
                source, len(source), output, len(output), ctypes.byref(written),
                self.diagnostic, len(self.diagnostic),
            )
            self.assertEqual(_native.Status(status), _native.Status.OK)
            return bytes(output[:written.value])

        for actual, expected in (("times reflex", "square"), ("* reflex", "square"),
                                 ("plus reflex", "double")):
            for prefix in ("", "sum of ", "mean of "):
                with self.subTest(actual=actual, prefix=prefix):
                    self.assertEqual(program(prefix + "(" + actual + ")"),
                                     program(prefix + expected))

    def test_array_result_lifetime_and_errors(self):
        # Private wire program for the sum of the first input.
        program = bytes([17, 0, 20])
        address = ctypes.addressof(self.source)
        result = _native.ArrayResult(0, 0, -1, 0, 0, 0)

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

    def test_take_wire_and_int64_contract(self):
        from mojj._arrays import Step

        self.assertIs(Step(61), Step.NUMPY_TAKE)
        self.assertIs(Step(62), Step.NAME_INT64)
        source = b"A numpy.take B"
        parsed = (ctypes.c_uint8 * 32)()
        written = ctypes.c_ssize_t()
        status = _native.library.mojj_python_prepare(
            source, len(source), parsed, len(parsed), ctypes.byref(written),
            self.diagnostic, len(self.diagnostic),
        )
        self.assertIs(_native.Status(status), _native.Status.OK)
        self.assertEqual(list(parsed[:written.value]), [16, 17, 0, 0, 62, 13, 0, 61])
        # Preserve the five-field descriptor layout and read indices as Int64.
        data = (ctypes.c_double * 3)(10., 20., 30.)
        index = (ctypes.c_int64 * 2)(-1, 0)
        views = (_native.ArrayView * 2)(
            _native.ArrayView(ctypes.addressof(data), 3, 1, 3, 0),
            _native.ArrayView(ctypes.addressof(index), 2, 1, 2, 0),
        )
        program = bytes([17, 0, 62, 1, 61])

        def evaluate():
            result = _native.ArrayResult(0, 0, -1, 0, 0, 0)
            status = _native.library.mojj_python_run_array(
                program, len(program), views, 2, ctypes.byref(result),
                self.diagnostic, len(self.diagnostic),
            )
            return _native.Status(status), result

        status, result = evaluate()
        self.assertIs(status, _native.Status.OK)
        try:
            self.assertEqual((result.rank, result.first, result.storage), (1, 2, 0))
            self.assertEqual(list((ctypes.c_double * 2).from_address(result.data)), [30., 10.])
        finally:
            _native.library.mojj_python_release_array(result.owner)
        for bad in (2**53 + 1, -(2**53 + 1), -(2**63), 2**63 - 1):
            index[0] = bad
            status, result = evaluate()
            self.assertIs(status, _native.Status.DOMAIN_ERROR)
            self.assertEqual((result.owner, result.rank), (0, -1))
            diagnostic = bytes(self.diagnostic).split(b"\0", 1)[0].decode()
            self.assertIn(f"index {bad} out of bounds for size 3", diagnostic)
        views[1].data = ctypes.addressof(index) + 1
        status, _ = evaluate()
        self.assertIs(status, _native.Status.DOMAIN_ERROR)
        self.assertIn(b"alignment", bytes(self.diagnostic))

    def test_take_along_axis_wire(self):
        from mojj._arrays import Step

        self.assertIs(Step(63), Step.NUMPY_TAKE_ALONG_AXIS)
        cases = (
            (b"A numpy.take_along_axis B", 24, 1),
            (b"A numpy.take_along_axis axis 0 B", 31, 2),
            (b"A numpy.take_along_axis axis _1 B", 32, 1),
            (b"A numpy.take_along_axis axis 1 B", 31, 3),
            (b"A numpy.take_along_axis axis _2 B", 32, 0),
        )
        for phrase, index_pos, axis_byte in cases:
            parsed = (ctypes.c_uint8 * 32)()
            written = ctypes.c_ssize_t()
            status = _native.library.mojj_python_prepare(
                phrase, len(phrase), parsed, len(parsed), ctypes.byref(written),
                self.diagnostic, len(self.diagnostic),
            )
            self.assertIs(_native.Status(status), _native.Status.OK)
            self.assertEqual(
                list(parsed[:written.value]),
                [16, 17, 0, 0, 62, index_pos, 0, 63, axis_byte],
            )
        data = (ctypes.c_double * 2)(1., 2.)
        index = (ctypes.c_int64 * 1)(0,)
        views = (_native.ArrayView * 2)(
            _native.ArrayView(ctypes.addressof(data), 2, 1, 2, 0),
            _native.ArrayView(ctypes.addressof(index), 1, 1, 1, 0),
        )
        result = _native.ArrayResult()
        status = _native.library.mojj_python_run_array(
            bytes([17, 0, 62, 1, 63, 4]),
            6,
            views,
            2,
            ctypes.byref(result),
            self.diagnostic,
            len(self.diagnostic),
        )
        self.assertIs(_native.Status(status), _native.Status.DOMAIN_ERROR)
        self.assertIn(b"axis out of range", bytes(self.diagnostic))

    def test_numpy_trapezoid_wire(self):
        from mojj._arrays import Step

        self.assertIs(Step(64), Step.NUMPY_TRAPEZOID)
        cases = (
            (b"numpy.trapezoid A", 1),
            (b"scipy.integrate.trapezoid A", 1),
            (b"numpy.trapezoid axis 0 A", 2),
            (b"scipy.integrate.trapezoid axis 1 A", 3),
            (b"numpy.trapezoid axis _1 A", 1),
            (b"scipy.integrate.trapezoid axis _2 A", 0),
        )
        for phrase, axis_byte in cases:
            parsed = (ctypes.c_uint8 * 24)()
            written = ctypes.c_ssize_t()
            status = _native.library.mojj_python_prepare(
                phrase, len(phrase), parsed, len(parsed), ctypes.byref(written),
                self.diagnostic, len(self.diagnostic),
            )
            self.assertIs(_native.Status(status), _native.Status.OK)
            self.assertEqual(
                list(parsed[:written.value]),
                [16, 17, len(phrase) - 1, 0, 64, axis_byte],
            )

    def test_take_descriptor_guards_and_recovery(self):
        data = (ctypes.c_double * 3)(10., 20., 30.)
        indices = (ctypes.c_int64 * 2)(-1, 0)
        valid = (
            (ctypes.addressof(data), 3, 1, 3, 0),
            (ctypes.addressof(indices), 2, 1, 2, 0),
        )
        maximum = (1 << 63) - 1
        invalid = (
            (None, 1, -1, 1, 0),
            (None, 1, 3, 1, 1),
            (None, -1, 1, -1, 0),
            (None, 1, 1, 2, 0),
            (None, 1, 0, 0, 0),
            (ctypes.addressof(data) + 1, 1, 1, 1, 0),
            ((1 << 64) - 8, 1, 1, 1, 0),
            (None, maximum, 1, maximum, 0),
            (None, 0, 2, maximum, 0),
            (None, 0, 2, 0, maximum),
            (None, 0, 2, maximum, 2),
        )
        direct = bytes([17, 0, 62, 1, 61])
        # Transpose is an identity for this vector result. The extra instruction
        # makes the full program use the eager interpreter, with the same take.

        def evaluate(program, descriptors):
            views = (_native.ArrayView * 2)(*(_native.ArrayView(*v) for v in descriptors))
            result = _native.ArrayResult(0, 0, -1, 0, 0, 0)
            status = _native.library.mojj_python_run_array(
                program, len(program), views, 2, ctypes.byref(result),
                self.diagnostic, len(self.diagnostic),
            )
            message = bytes(self.diagnostic).split(b"\0", 1)[0]
            if _native.Status(status) is _native.Status.OK:
                try:
                    self.assertEqual((result.rank, result.first, result.storage), (1, 2, 0))
                    self.assertEqual(list((ctypes.c_double * 2).from_address(result.data)), [30., 10.])
                finally:
                    _native.library.mojj_python_release_array(result.owner)
            else:
                self.assertEqual((result.owner, result.data, result.rank), (0, 0, -1))
            return _native.Status(status), message

        for program in (direct, bytes([17, 0, 62, 1, 63, 1])):
            eager = program + bytes([55])
            for operand in range(2):
                for descriptor in invalid:
                    descriptors = list(valid)
                    descriptors[operand] = descriptor
                    with self.subTest(program=program, operand=operand, descriptor=descriptor):
                        observed = evaluate(program, descriptors)
                        self.assertIs(observed[0], _native.Status.DOMAIN_ERROR)
                        self.assertEqual(observed, evaluate(eager, descriptors))
                        self.assertIs(evaluate(program, valid)[0], _native.Status.OK)
            # Descriptor errors retain eager left-to-right operand validation order.
            both_invalid = [invalid[8], invalid[0]]
            self.assertEqual(evaluate(program, both_invalid), evaluate(eager, both_invalid))
        for program in (bytes([17, 2, 62, 1, 61]), bytes([17, 0, 62, 2, 61]),
                        bytes([17, 2, 62, 1, 63, 1]), bytes([17, 0, 62, 2, 63, 1])):
            self.assertEqual(evaluate(program, valid),
                             (_native.Status.DOMAIN_ERROR, b"invalid scientific input index"))
        # Empty descriptors may carry null buffers; no reader may dereference them.
        views = (_native.ArrayView * 2)(_native.ArrayView(None, 0, 2, 0, 3),
                                         _native.ArrayView(None, 0, 2, 2, 0))
        result = _native.ArrayResult(0, 0, -1, 0, 0, 0)
        status = _native.library.mojj_python_run_array(
            direct, len(direct), views, 2, ctypes.byref(result),
            self.diagnostic, len(self.diagnostic),
        )
        self.assertIs(_native.Status(status), _native.Status.OK)
        try:
            self.assertEqual((result.rank, result.first, result.second), (2, 2, 0))
        finally:
            _native.library.mojj_python_release_array(result.owner)

    def test_predicate_and_reduction_wire_tags(self):
        def encoded(source):
            program = (ctypes.c_uint8 * 32)()
            size = ctypes.c_ssize_t(-1)
            status = _native.library.mojj_python_prepare(
                source, len(source), program, len(program), ctypes.byref(size),
                self.diagnostic, len(self.diagnostic),
            )
            self.assertIs(_native.Status(status), _native.Status.OK)
            return list(program[:size.value])

        # Independent wire literals preserve all six older tags and append logical_not.
        for tag, word in enumerate(("numpy.isfinite", "numpy.isinf", "numpy.isnan",
                                    "numpy.signbit", "numpy.isposinf", "numpy.isneginf",
                                    "numpy.logical_not")):
            source = f"{word} A".encode()
            self.assertEqual(encoded(source), [16, 17, len(source) - 1, 0, 39, tag])
        for tag, word in enumerate(("numpy.all", "numpy.any", "numpy.argmax", "numpy.argmin",
                                    "numpy.count_nonzero", "numpy.nanmin", "numpy.nanmax",
                                    "numpy.nansum", "numpy.nanprod", "numpy.nanmean", "numpy.ptp")):
            source = f"{word} axis 1 A".encode()
            self.assertEqual(encoded(source), [16, 17, len(source) - 1, 0, 38, 77, tag, 3])
        view = _native.ArrayView(ctypes.addressof(self.source), 2, 1, 2, 0)
        for suffix, message in (([], "missing scientific predicate index"),
                                ([7], "invalid scientific predicate"),
                                ([255], "invalid scientific predicate")):
            program = bytes([17, 0, 39, *suffix])
            result = _native.ArrayResult(0, 0, -1, 0, 0, 0)
            status = _native.library.mojj_python_run_array(
                program, len(program), ctypes.byref(view), 1, ctypes.byref(result),
                self.diagnostic, len(self.diagnostic),
            )
            self.assertIs(_native.Status(status), _native.Status.DOMAIN_ERROR)
            self.assertEqual((result.owner, result.rank), (0, -1))
            self.assertIn(message, bytes(self.diagnostic).split(b"\0", 1)[0].decode())

    def test_array_region_rejects_truncated_instructions(self):
        view = _native.ArrayView(ctypes.addressof(self.source), 2, 2, 1, 2)
        result = _native.ArrayResult(0, 0, -1, 0, 0, 0)
        # Independent wire literals for NAME, AXIS_REGION, DIFF and SUM_AXIS.
        for suffix in ([], [19], [19, 3], [19, 3, 21], [19, 3, 255, 3]):
            program = bytes([17, 0, 37, *suffix])
            status = _native.library.mojj_python_run_array(
                program, len(program), ctypes.byref(view), 1, ctypes.byref(result),
                self.diagnostic, len(self.diagnostic),
            )
            self.assertEqual(status, _native.Status.DOMAIN_ERROR)
            self.assertEqual((result.owner, result.rank), (0, -1))

    def test_closed_region_validates_both_inputs_before_publishing_a_result(self):
        # Leading marker, first NAME, second NAME, ADD, SUM_AXIS 1.
        program = bytes([37, 17, 0, 17, 1, 18, 21, 3])
        address = ctypes.addressof(self.source)
        valid = (_native.ArrayView(address, 2, 2, 1, 2), _native.ArrayView(address, 2, 1, 2, 0))
        output = _native.ArrayResult(0, 42, -1, 43, 44, 0)
        for index in range(2):
            for invalid in (_native.ArrayView(None, 2, 1, 2, 0),
                            _native.ArrayView(address + 1, 2, 2, 1, 2),
                            _native.ArrayView(address, 2, 2, -1, 2)):
                with self.subTest(index=index, descriptor=invalid):
                    views = (_native.ArrayView * 2)(*valid)
                    views[index] = invalid
                    status = _native.library.mojj_python_run_array(
                        program, len(program), views, len(views), ctypes.byref(output),
                        self.diagnostic, len(self.diagnostic),
                    )
                    self.assertEqual(status, _native.Status.DOMAIN_ERROR)
                    self.assertEqual((output.owner, output.data, output.rank, output.first,
                                      output.second), (0, 42, -1, 43, 44))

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

        def square_into(target):
            self.assertEqual(run(valid, len(valid), self.source, 2, target, 2,
                                 self.diagnostic, 128), _native.Status.OK)
            self.assertEqual(list(self.source), [2, 3])

        def check_caller_output():
            self.assertEqual(list(self.output), [4., 9.])

        # A successful call into a detached copy must fail the caller's check.
        detached = type(self.output).from_buffer_copy(self.output)
        square_into(detached)
        self.assertEqual(list(detached), [4., 9.])
        self.assertEqual(list(self.output), [123, 456])
        with self.assertRaises(AssertionError):
            check_caller_output()
        square_into(self.output)
        check_caller_output()

    def test_macos_minimum(self):
        minimum = (27, 2, 0)
        for release in ("27.2", "27.2.0", "27.10", "28.0"):
            _native._check_macos(release, minimum)
        for release in ("27.1.9", "27.0", "26.10"):
            with self.assertRaisesRegex(ImportError, "requires macOS 27.2.0"):
                _native._check_macos(release, minimum)
        with self.assertRaisesRegex(ImportError, "Cannot determine macOS version"):
            _native._check_macos("", minimum)

    @unittest.skipUnless(sys.platform == "darwin", "Darwin wheel only")
    def test_macos_floor_precedes_native_load(self):
        with patch("platform.mac_ver", return_value=("1.0", (), "")), patch.object(ctypes, "PyDLL") as load:
            with self.assertRaisesRegex(ImportError, "requires macOS"):
                _native._load()
            load.assert_not_called()

    def test_loader_diagnostics(self):
        with patch.object(ctypes, "PyDLL", side_effect=OSError("synthetic runtime missing")):
            with self.assertRaisesRegex(ImportError, "synthetic runtime missing"):
                _native._load()
        version = lambda: 99
        with patch.object(ctypes, "PyDLL", return_value=SimpleNamespace(mojj_python_abi_version=version)):
            with self.assertRaisesRegex(ImportError, "ABI mismatch.*expected 5, got 99"):
                _native._load()


@unittest.skipIf(np is None, "NumPy is optional and absent from this interpreter")
class NumpyTests(unittest.TestCase):
    @requires_scipy
    def test_numeric_routes_for_shared_upstream_objects(self):
        from scipy import special

        aliases = {key: value for key, value in phrase_aliases().items()
                   if not key.startswith("numpy.matlib.")}
        self.assertEqual(len(aliases), 15)
        # These names dispatch to string concatenation for string arguments.
        for name, operation in (("numpy.char.add", np.char.add),
                                ("numpy.strings.add", np.strings.add)):
            self.assertEqual(aliases.pop(name), "numpy.add")
            self.assertIs(operation, np.add)
            a, b = np.array(["a"]), np.array(["b"])
            np.testing.assert_array_equal(operation(a, b), ["ab"])
            with self.assertRaises(TypeError):
                jj.prepare("A numpy.add B")(A=a, B=b)

        tiny = np.nextafter(0., 1.)
        limits = np.finfo(np.float64)
        positive = np.array([
            0., tiny, limits.tiny, 1e-100, 1e-20, .25, .5,
            np.nextafter(1., 0.), 1., np.nextafter(1., 2.),
            1.5, 2., 3., 30., 700., 1e100, limits.max, np.inf, np.nan,
        ])
        edges = np.concatenate((positive, -positive))[::-1]
        for name, phrase in aliases.items():
            with self.subTest(name=name, phrase=phrase), np.errstate(all="ignore"):
                operation = (special.sinc if name == "scipy.special.sinc"
                             else getattr(np, name.removeprefix("numpy.")))
                self.assertIs(operation, getattr(np, phrase.removeprefix("numpy.")))
                a = np.array([[-.75, -.5, -0.], [.125, .25, .5]])
                if phrase == "numpy.acosh":
                    a += 2
                if phrase in ("numpy.power", "numpy.arctan2", "numpy.divide"):
                    evaluate = jj.prepare(f"A {phrase} B")
                    b = np.array([[2., 3., 2.], [3., 2., 3.]])
                    cases = (dict(A=a, B=b), dict(A=edges[None, :], B=edges[:, None]))
                else:
                    evaluate = jj.prepare(f"{phrase} A")
                    cases = (dict(A=a), dict(A=edges))
                for bindings in cases:
                    expected = operation(*bindings.values())
                    actual = evaluate(**bindings)
                    self.assertEqual(actual.shape, expected.shape)
                    self.assertEqual(actual.dtype, expected.dtype)
                    np.testing.assert_allclose(actual, expected, rtol=2e-15, atol=0.)
                    # Preserve zero, infinity and finite signs. NaN signs are unspecified.
                    defined = ~np.isnan(expected)
                    np.testing.assert_array_equal(np.signbit(actual[defined]), np.signbit(expected[defined]))
                    self.assertTrue(actual.flags.owndata)
                    for value in bindings.values():
                        self.assertFalse(np.shares_memory(actual, value))
                if phrase == "numpy.transpose":
                    with self.assertRaisesRegex(TypeError, "unexpected axes"):
                        evaluate(A=a, axes=(0, 1))
                elif isinstance(operation, np.ufunc):
                    with self.assertRaisesRegex(TypeError, "unexpected where"):
                        evaluate(**cases[0], where=False)

    def test_ndarray_subclass_inputs_supply_storage_only(self):
        calls = []

        class Tagged(np.ndarray):
            def __array_ufunc__(self, ufunc, method, *args, **kwargs):
                calls.append((ufunc, method))
                return "tagged ufunc"

            def __array_function__(self, func, types, args, kwargs):
                calls.append(func)
                return "tagged function"

        data = np.array([2., -3., 4.])
        tagged = data.view(Tagged)
        self.assertEqual(np.square(tagged), "tagged ufunc")
        self.assertEqual(np.mean(tagged), "tagged function")
        self.assertEqual(calls, [(np.square, "__call__"), np.mean])
        calls.clear()

        square = jj.prepare("square")
        named = jj.prepare("numpy.square A")
        for a in (tagged, tagged[::-1]):
            a.flags.writeable = False
            raw = np.asarray(a)
            for result in (jj.square(a), square(a), named(A=a)):
                self.assertIs(type(result), np.ndarray)
                self.assertTrue(result.flags.owndata)
                self.assertFalse(np.shares_memory(result, raw))
                np.testing.assert_array_equal(result, np.square(raw))
            self.assertEqual(jj.mean(a), 1.)
            self.assertEqual(jj.prepare("mean")(a), 1.)
            self.assertEqual(jj.prepare("numpy.mean A")(A=a).item(), 1.)
        self.assertEqual(calls, [])
        np.testing.assert_array_equal(data, [2., -3., 4.])

    def test_object_elements_are_never_coerced_or_evaluated(self):
        calls = []

        class Element:
            def __float__(self):
                calls.append("float")
                return 3.

            def __index__(self):
                calls.append("index")
                return 0

            def __mul__(self, other):
                calls.append("multiply")
                return 9.

        objects = np.array([Element()], dtype=object)
        self.assertEqual(np.square(objects).item(), 9.)
        self.assertEqual(float(objects[0]), 3.)
        self.assertEqual([3.][objects[0]], 3.)
        self.assertEqual(calls, ["multiply", "float", "index"])
        calls.clear()
        for fn in (jj.square, jj.mean, jj.prepare("square"), jj.prepare("mean")):
            with self.subTest(fn=fn), self.assertRaises(TypeError):
                fn(objects)
        for phrase in ("numpy.square A", "numpy.mean A"):
            with self.subTest(phrase=phrase), self.assertRaises(TypeError):
                jj.prepare(phrase)(A=objects)
        with self.assertRaises(TypeError):
            jj.prepare("A numpy.take B")(A=np.array([3.]), B=objects)
        self.assertEqual(calls, [])

    @requires_scipy
    def test_scipy_solver_can_reuse_prepared_derivative_after_callback_error(self):
        from scipy.optimize import root_scalar

        slope = jj.prepare("sin derivative")
        outside = ValueError("outside the calibrated interval")
        evaluated = []

        def residual(x):
            if x > 5.:
                raise outside
            value = slope(x)
            evaluated.append(x)
            return value

        with self.assertRaises(ValueError) as caught:
            root_scalar(residual, bracket=(4., 6.))
        self.assertIs(caught.exception, outside)
        self.assertEqual(evaluated, [4.])
        solution = root_scalar(residual, bracket=(4., 5.))
        self.assertTrue(solution.converged)
        self.assertAlmostEqual(solution.root, 1.5 * math.pi, delta=2e-12)
        self.assertLess(abs(slope(solution.root)), 2e-12)

    def test_masked_inputs_do_not_lose_missing_values(self):
        a = np.ma.array([1., 999., 3.], mask=[False, True, False])
        self.assertEqual(np.sum(a), 4.)
        self.assertEqual(np.sum(a.data), 1003.)
        square = jj.prepare("square")
        total = jj.prepare("sum")
        for fn in (jj.mean, jj.square, square, total):
            with memoryview(a) as view:
                for value in (a, a[::-1], view, np.ma.array(a.data, mask=False)):
                    with self.subTest(fn=fn, value=value), self.assertRaisesRegex(TypeError, "masked"):
                        fn(value)
        with self.assertRaisesRegex(TypeError, "masked"):
            total(value=a)
        with self.assertRaisesRegex(TypeError, "masked"):
            jj.prepare("square derivative")(np.ma.array(9., mask=True))
        for phrase, inputs in (
            ("numpy.sum A", dict(A=a)),
            ("numpy.diff A", dict(A=a)),
            ("A numpy.add B", dict(A=a.data, B=a)),
            ("A numpy.take B", dict(A=a.data, B=np.ma.array([0, 1], mask=[False, True]))),
        ):
            with self.subTest(phrase=phrase), self.assertRaisesRegex(TypeError, "masked"):
                jj.prepare(phrase)(**inputs)
        self.assertEqual(total(a.filled(0.)), 4.)
        np.testing.assert_array_equal(square(a.compressed()), [1., 9.])

    def test_compiled_named_parity(self):
        def read_array(field):
            shape, dtype, data = read_noun(field)
            if dtype == "float64":
                return np.array(data, dtype=np.uint64).view(np.float64).reshape(shape)
            return np.array(data, dtype=dtype).reshape(shape)

        prepared = {}
        errors = 0
        rows = REFERENCE.with_name("named-reference.tsv").read_text().splitlines()
        self.assertEqual(len(rows), len(set(rows)))
        for row in rows:
            phrase, *inputs, expected = row.split("\t")
            if len(inputs) == 1:
                source = f"({phrase}) A"
            else:
                source = f"A {phrase} B"
            with self.subTest(source=source, inputs=inputs):
                if source not in prepared:
                    prepared[source] = jj.prepare(source)
                bindings = {"A": read_array(inputs[0])}
                if len(inputs) == 2:
                    bindings["B"] = read_array(inputs[1])
                if expected.startswith("error "):
                    with self.assertRaises(ValueError) as caught:
                        prepared[source](**bindings)
                    self.assertEqual(str(caught.exception), expected.removeprefix("error "))
                    errors += 1
                    continue
                answer = read_array(expected)
                actual = prepared[source](**bindings)
                self.assertIsInstance(actual, np.ndarray)
                self.assertEqual(actual.shape, answer.shape)
                self.assertEqual(actual.dtype, answer.dtype)
                self.assertEqual(actual.tobytes(), answer.tobytes())
        self.assertGreater(errors, 0)

    def test_qualified_scientific_words(self):
        matrix = np.array([[1., 2., 3.], [4., 5., 6.]], dtype=np.float64)
        for axis in (None, 0, -1):
            suffix = "" if axis is None else f" axis {str(axis).replace('-', '_')}"
            source = f"numpy.sum{suffix} A"
            actual = jj.prepare(source)(A=matrix)
            np.testing.assert_array_equal(actual, np.sum(matrix, axis=axis))
            self.assertEqual(np.asarray(actual).dtype, np.dtype("float64"))
        # Local root names remain ordinary data bindings, never namespaces.
        np.testing.assert_array_equal(jj.prepare("numpy.sum axis 0 numpy")(numpy=matrix), [5., 7., 9.])
        np.testing.assert_array_equal(jj.prepare("numpy.sum axis 0 numpy_sum")(numpy_sum=matrix), [5., 7., 9.])
        for old in ("numpy_sum", "numpy_square", "scipy_special_entr"):
            with self.subTest(old=old):
                self.assertEqual(jj.prepare("numpy.sum " + old)(**{old: matrix}), matrix.sum())
                with self.assertRaises(ValueError):
                    jj.prepare(old + " A")
        np.testing.assert_array_equal(jj.prepare("modifier numpy_sum f is f of f\nnumpy.sum A")(A=matrix), 21.)
        probabilities = np.array([0.125, 0.25, 0.625], dtype=np.float64)
        expected = -(probabilities * np.log(probabilities)).sum()
        for source in ("(numpy.sum of scipy.special.entr) A",
                       "numpy.sum scipy.special.entr A",
                       "(numpy.sum of (scipy.special.entr of numpy.positive)) A"):
            with self.subTest(source=source):
                actual = jj.prepare(source)(A=probabilities)
                self.assertAlmostEqual(float(actual), float(expected), delta=2e-15)
                self.assertEqual(np.asarray(actual).dtype, np.dtype("float64"))
        vector = jj.prepare("scipy.special.entr A")(A=probabilities)
        np.testing.assert_allclose(vector, -probabilities * np.log(probabilities), rtol=2e-15)
        by_column = jj.prepare("(numpy.sum axis 0 of scipy.special.entr) A")
        np.testing.assert_array_equal(by_column(A=matrix), jj.prepare("numpy.sum axis 0 scipy.special.entr A")(A=matrix))
        with self.assertRaisesRegex(ValueError, "axis out of range"):
            jj.prepare("numpy.sum axis 2 A")(A=matrix)
        for source in ("(numpy.mean of numpy.isnan) A", "(numpy.sum of numpy.add) A"):
            with self.subTest(source=source), self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
                jj.prepare(source)

    def test_named_mean_composition(self):
        special = np.array([0x8000000000000000, 0, 0x7ff0000000000000,
                            0xfff8000000000042, 0x7ff0000000001234, 1],
                           dtype=np.uint64).view(np.float64)
        matrix = special.reshape(2, 3)
        for axis in ("", " axis _1", " axis 0", " axis 2"):
            noun = jj.prepare(f"numpy.mean{axis} numpy.square A")
            composed = jj.prepare(f"(numpy.mean{axis} of numpy.square) A")
            for values in (np.array(-0.), special, matrix.T, matrix[:, :0]):
                with self.subTest(axis=axis, shape=values.shape):
                    try:
                        expected = noun(A=values)
                    except ValueError as error:
                        with self.assertRaises(ValueError) as caught:
                            composed(A=values)
                        self.assertEqual(str(caught.exception), str(error))
                        continue
                    actual = composed(A=values)
                    self.assertEqual(actual.shape, expected.shape)
                    self.assertEqual(actual.dtype, expected.dtype)
                    self.assertEqual(actual.tobytes(), expected.tobytes())

        # Pairwise and right-to-left means round differently on this vector.
        lane = np.ones(129)
        lane[0], lane[-1] = 1e16, -1e16
        paired = jj.prepare("(numpy.mean of numpy.positive) A")(A=lane)
        self.assertEqual(paired.item(), np.mean(lane))
        self.assertNotEqual(paired.item(), jj.mean(lane))

    def test_named_mapped_reductions_match_separate_calls(self):
        mixed = np.ones(129)
        mixed.view(np.uint64)[[0, -1]] = [0x7ff8000000000123, 0xfff8000000000456]
        for word in ("numpy.square", "numpy.absolute", "scipy.special.entr"):
            apply = jj.prepare(f"{word} A")
            for reduction in ("numpy.sum", "numpy.mean"):
                reduce = jj.prepare(f"{reduction} A")
                composed = jj.prepare(f"({reduction} of {word}) A")
                for values in (np.array(-0.), np.empty((2, 0)), mixed,
                               np.linspace(0., 1., 258).reshape(2, 129)):
                    with self.subTest(word=word, reduction=reduction, shape=values.shape):
                        expected = reduce(A=apply(A=values))
                        actual = composed(A=values)
                        self.assertEqual(actual.shape, expected.shape)
                        self.assertEqual(actual.dtype, expected.dtype)
                        self.assertEqual(actual.tobytes(), expected.tobytes())

    def test_named_root_mean_square(self):
        matrix = np.array([[1., -2., 3.], [4., -5., 6.]])
        expected = jj.prepare("numpy.sqrt numpy.mean numpy.square A")(A=matrix)
        for source in (
            "(numpy.sqrt of numpy.mean of numpy.square) A",
            "(numpy.sqrt of (numpy.mean of numpy.square)) A",
            "((numpy.sqrt of numpy.mean) of numpy.square) A",
            "(numpy.sqrt @: numpy.mean @: numpy.square) A",
        ):
            with self.subTest(source=source):
                actual = jj.prepare(source)(A=matrix)
                np.testing.assert_array_equal(actual.view(np.uint64), expected.view(np.uint64))

    def test_prepared_integral_reductions(self):
        matrix = np.array([[3., -1., -2.], [-5., 4., -0.]])
        producers = (
            ("numpy.argsort", np.argsort),
            ("numpy.diff numpy.argsort", lambda a: np.diff(np.argsort(a))),
            ("numpy.signbit", np.signbit),
        )
        for op in (np.all, np.any, np.count_nonzero, np.argmax, np.argmin):
            word = f"numpy.{op.__name__}"
            for suffix, axis in (("", None), (" axis 0", 0), (" axis _1", -1)):
                for producer, reference in producers:
                    evaluate = jj.prepare(f"{word}{suffix} {producer} A")
                    for array in (matrix, matrix.T, matrix[:0], matrix[:, :0], np.array(-0.)):
                        values = reference(array)
                        with self.subTest(op=word, producer=producer, shape=array.shape, axis=axis):
                            try:
                                expected = np.asarray(op(values, axis=axis))
                            except ValueError:
                                self.assertIn(op, (np.argmin, np.argmax))
                                with self.assertRaisesRegex(ValueError, "empty"):
                                    evaluate(A=array)
                            else:
                                actual = evaluate(A=array)
                                np.testing.assert_array_equal(actual, expected, strict=True)
                                self.assertTrue(actual.flags.owndata)
            for array in (np.argsort(matrix), np.signbit(matrix)):
                with self.assertRaisesRegex(TypeError, "Float64 ndarray"):
                    jj.prepare(f"{word} A")(A=array)

    def test_prepared_typed_reductions(self):
        matrix = np.array([[0., 1., 2.], [3., 0., 4.]], dtype=np.float64)
        scalar = np.array(5., dtype=np.float64)
        for name, reducer in (
            ("numpy.all", np.all),
            ("numpy.any", np.any),
            ("numpy.argmax", np.argmax),
            ("numpy.argmin", np.argmin),
            ("numpy.count_nonzero", np.count_nonzero),
        ):
            for suffix, axis in (("", None), (" axis 0", 0), (" axis _1", -1)):
                evaluate = jj.prepare(f"{name}{suffix} A")
                arrays = (scalar, matrix, matrix.T)
                if name not in ("numpy.argmax", "numpy.argmin"):
                    arrays = (*arrays, matrix[:0], matrix[:, :0])
                for array in arrays:
                    with self.subTest(name=name, suffix=suffix, shape=array.shape):
                        with warnings.catch_warnings():
                            warnings.simplefilter("ignore", RuntimeWarning)
                            expected = np.asarray(reducer(array, axis=axis))
                            actual = evaluate(A=array)
                            self.assertEqual(actual.shape, expected.shape)
                            np.testing.assert_array_equal(actual, expected)
        self.assertTrue(jj.prepare("numpy.all A")(A=np.array([], dtype=np.float64)))
        self.assertFalse(jj.prepare("numpy.any A")(A=np.array([], dtype=np.float64)))
        self.assertEqual(jj.prepare("numpy.count_nonzero A")(A=np.array([], dtype=np.float64)), 0)

    def test_prepared_predicates(self):
        bits = np.array([
            0, 0x8000000000000000, 1, 0x8000000000000001,
            0x7ff0000000000000, 0xfff0000000000000,
            0x7ff8000000000021, 0xfff0000000000013,
            0x7fefffffffffffff, 0xffefffffffffffff,
            0x0010000000000000, 0x8010000000000000,
            0xfff8000000000021, 0x7ff0000000000013,
            0x3ff0000000000000, 0xbff0000000000000,
        ], dtype=np.uint64)
        original_bits = bits.copy()
        values = bits.view(np.float64)
        matrix = values.reshape(4, 4)
        cases = (values, matrix, matrix.T, matrix[:, ::-2], values[::-1],
                 np.broadcast_to(values[4:5], (2, 3)), matrix[:0], matrix[:, :0], *(np.array(value) for value in values))
        for name, predicate in NUMPY_PREDICATES:
            evaluate = jj.prepare(f"{name} A")
            for array in cases:
                with self.subTest(name=name, shape=array.shape), np.errstate(invalid="ignore"):
                    expected = predicate(array)
                    actual = evaluate(A=array)
                    self.assertEqual(actual.shape, expected.shape)
                    self.assertEqual(actual.dtype, np.dtype(np.bool_))
                    self.assertTrue(actual.flags.owndata)
                    self.assertFalse(np.shares_memory(actual, array))
                    np.testing.assert_array_equal(actual, expected)
            for array in (np.array([True]), np.array([1], dtype=np.int64),
                          np.array([1], dtype=np.float32), np.array([1], dtype=">f8")):
                with self.subTest(name=name, dtype=array.dtype), self.assertRaises(TypeError):
                    evaluate(A=array)
            with self.assertRaisesRegex(ValueError, "rank zero, one or two"):
                evaluate(A=matrix.reshape(2, 2, 4))
            source = values.copy()
            actual = evaluate(A=source)
            del source
            gc.collect()
            with np.errstate(invalid="ignore"):
                np.testing.assert_array_equal(actual, predicate(values))
            actual[...] = False
            with np.errstate(invalid="ignore"):
                np.testing.assert_array_equal(evaluate(A=values), predicate(values))
        np.testing.assert_array_equal(values.view(np.uint64), original_bits)

    def test_prepared_predicate_reductions(self):
        values = np.array([
            0, 0x8000000000000000, 1, 0x8000000000000001,
            0x7ff0000000000000, 0xfff0000000000000,
            0x7ff8000000000021, 0xfff0000000000013,
            0x7fefffffffffffff, 0xffefffffffffffff,
            0x0010000000000000, 0x8010000000000000,
            0xfff8000000000021, 0x7ff0000000000013,
            0x3ff0000000000000, 0xbff0000000000000,
        ], dtype=np.uint64).view(np.float64)
        matrix = values.reshape(4, 4)
        scalar = np.array(np.nan, dtype=np.float64)
        cases = (
            scalar,
            values,
            matrix,
            matrix.T,
            matrix[:, ::-1],
            values[::-1],
            np.broadcast_to(values[1:2], (2, 3)),
            matrix[:0],
            matrix[:, :0],
            np.array([], dtype=np.float64),
        )
        reductions = (
            ("numpy.all", np.all),
            ("numpy.any", np.any),
            ("numpy.count_nonzero", np.count_nonzero),
            ("numpy.argmin", np.argmin),
            ("numpy.argmax", np.argmax),
            ("numpy.sum", np.sum),
            ("numpy.prod", np.prod),
            ("numpy.nansum", np.nansum),
            ("numpy.nanprod", np.nanprod),
        )
        predicates = NUMPY_PREDICATES
        for red_name, red_fn in reductions:
            for pred_name, pred_fn in predicates:
                for suffix, axis in (("", None), (" axis 0", 0), (" axis _1", -1), (" axis 1", 1), (" axis _2", -2)):
                    phrase = f"({red_name}{suffix} of {pred_name}) A"
                    evaluate = jj.prepare(phrase)
                    alt = jj.prepare(f"{red_name}{suffix} of {pred_name} A")
                    for array in cases:
                        with self.subTest(
                            red=red_name, pred=pred_name, suffix=suffix, shape=array.shape,
                        ):
                            with warnings.catch_warnings():
                                warnings.simplefilter("ignore", RuntimeWarning)
                                mask = pred_fn(array)
                                try:
                                    expected = np.asarray(red_fn(mask, axis=axis))
                                except np.exceptions.AxisError:
                                    for fn in (evaluate, alt):
                                        with self.assertRaisesRegex(ValueError, "axis out of range"):
                                            fn(A=array)
                                    continue
                                except ValueError:
                                    self.assertIn(red_fn, (np.argmin, np.argmax))
                                    for fn in (evaluate, alt):
                                        with self.assertRaisesRegex(ValueError, "empty"):
                                            fn(A=array)
                                else:
                                    for fn in (evaluate, alt):
                                        actual = fn(A=array)
                                        np.testing.assert_array_equal(actual, expected, strict=True)
                                        self.assertTrue(actual.flags.owndata)
            for bad_axis in ("_3", "2"):
                with self.assertRaisesRegex(ValueError, "axis out of range"):
                    jj.prepare(f"({red_name} axis {bad_axis} of numpy.signbit) A")
        for source in (
            "(numpy.nanmean of numpy.signbit) A",
            "(numpy.ptp of numpy.isnan) A",
            "(numpy.any of numpy.sqrt) A",
            "(numpy.argmax of numpy.add) A",
        ):
            with self.subTest(source=source):
                with self.assertRaises(ValueError):
                    jj.prepare(source)

    def check_float_values(self, observed, expected, max_ulp):
        finite_nonzero = np.isfinite(expected) & (expected != 0.)
        np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
        zeros = expected == 0.
        np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
        if finite_nonzero.any():
            np.testing.assert_array_max_ulp(observed[finite_nonzero], expected[finite_nonzero], max_ulp)

    def check_prepared_unary(self, word, reference, max_ulp):
        evaluate = jj.prepare(word + " samples")
        matrix = np.array([[-np.inf, -710., -1., -0., 0.], [.25, 1., 746., np.inf, np.nan]])
        for values in (np.array(-0.), matrix[1], matrix, matrix[:, ::-2], matrix[:0], matrix[:, :0]):
            with self.subTest(word=word, shape=values.shape, strides=values.strides), np.errstate(all="ignore"):
                expected = np.asarray(reference(values))
                observed = evaluate(samples=values)
                self.assertIs(type(observed), np.ndarray)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                self.assertTrue(observed.flags.owndata)
                self.check_float_values(observed, expected, max_ulp)

    def test_prepared_numpy_unary(self):
        for ufunc in (np.expm1, np.log1p, np.exp, np.log, np.sqrt, np.absolute, np.sin, np.cos, np.tanh):
            self.check_prepared_unary("numpy." + ufunc.__name__, ufunc, 0 if ufunc in (np.sqrt, np.absolute) else 4)

    def test_prepared_numpy_sign(self):
        def reference(array):
            expected = np.sign(array)
            neg_zero = (array == 0.0) & np.signbit(array)
            return np.where(neg_zero, array, expected)

        evaluate = jj.prepare("numpy.sign A")
        vector = np.array([-2.0, -0.0, 0.0, 3.0], dtype=np.float64)
        matrix = vector.reshape(2, 2)
        empty = matrix[:, :0]
        for array in (vector, matrix, matrix.T, np.array(np.inf), np.array(-np.inf), np.array(np.nan), empty):
            with self.subTest(shape=array.shape), np.errstate(all="ignore"):
                expected = reference(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value):
                observed = evaluate(A=np.array(value))
                self.assertEqual(np.signbit(observed), np.signbit(value))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.sign B")

    def test_prepared_numpy_square(self):
        evaluate = jj.prepare("numpy.square A")
        vector = np.array([-2.0, -0.0, 0.0, 0.5, 2.0], dtype=np.float64)
        matrix = np.array([[-2.0, -0.0], [0.0, 0.5]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(all="ignore"):
                expected = np.square(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(all="ignore"):
                observed = evaluate(A=np.array(value))
                self.assertFalse(np.signbit(observed))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.square B")

    def test_prepared_numpy_tan(self):
        evaluate = jj.prepare("numpy.tan A")
        vector = np.array([-1.0, -0.0, 0.0, 1.0], dtype=np.float64)
        matrix = np.array([[-1.0, -0.0], [0.0, 1.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(over="ignore", invalid="ignore"):
                expected = np.tan(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(over="ignore", invalid="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.tan(value)
                np.testing.assert_array_equal(observed, expected)
                np.testing.assert_array_equal(np.signbit(observed), np.signbit(expected))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.tan B")

    def test_prepared_numpy_nan_to_num(self):
        evaluate = jj.prepare("numpy.nan_to_num A")
        subnormal = np.frombuffer((0x1).to_bytes(8, "little"), dtype=np.float64)[0]
        quiet_nan = np.frombuffer((0x7FF8000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        signaling = np.frombuffer((0x7FF8000000000021).to_bytes(8, "little"), dtype=np.float64)[0]
        largest_finite = np.frombuffer((0x7FEFFFFFFFFFFFFF).to_bytes(8, "little"), dtype=np.float64)[0]
        matrix = np.array([[np.nan, -1.5], [np.inf, subnormal]], dtype=np.float64)
        empty = matrix[:, :0]
        pos_zero_bits = 0x0
        for value in (-0.0, 0.0):
            with self.subTest(zero=value):
                observed = evaluate(A=np.array(value))
                expected = np.nan_to_num(value)
                np.testing.assert_array_equal(observed, expected)
                self.assertEqual(observed.view(np.uint64).item(), np.array(value).view(np.uint64).item())
        for value in (-1.5, np.inf, -np.inf, quiet_nan, signaling, largest_finite, subnormal):
            with self.subTest(value=value):
                observed = evaluate(A=np.array(value))
                expected = np.nan_to_num(value)
                np.testing.assert_array_equal(observed, expected)
                if np.isnan(value):
                    self.assertEqual(observed.view(np.uint64).item(), pos_zero_bits)
        for array in (matrix, matrix.T, empty):
            with self.subTest(shape=array.shape):
                expected = np.nan_to_num(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                np.testing.assert_array_equal(observed, expected)
                nan_mask = np.isnan(array)
                if nan_mask.any():
                    np.testing.assert_array_equal(
                        observed[nan_mask].view(np.uint64),
                        np.zeros(nan_mask.sum(), dtype=np.uint64),
                    )
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.nan_to_num B")

    def test_prepared_numpy_negative(self):
        evaluate = jj.prepare("numpy.negative A")
        vector = np.array([-2.0, -0.0, 0.0, 1.5], dtype=np.float64)
        matrix = np.array([[-2.0, -0.0], [0.0, 1.5]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape):
                expected = np.negative(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value):
                observed = evaluate(A=np.array(value))
                expected = np.negative(np.array(value))
                self.assertEqual(np.signbit(observed), np.signbit(expected))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.negative B")

    def test_prepared_numpy_positive(self):
        evaluate = jj.prepare("numpy.positive A")
        vector = np.array([-2.0, -0.0, 0.0, 1.5], dtype=np.float64)
        matrix = np.array([[-2.0, -0.0], [0.0, 1.5]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape):
                expected = np.positive(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                np.testing.assert_array_equal(observed, expected)
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
        for value in (-0.0, 0.0):
            with self.subTest(zero=value):
                observed = evaluate(A=np.array(value))
                expected = np.positive(np.array(value))
                self.assertEqual(np.signbit(observed), np.signbit(expected))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.positive B")

    def test_prepared_numpy_reciprocal(self):
        evaluate = jj.prepare("numpy.reciprocal A")
        vector = np.array([-2.0, -0.0, 0.0, 0.5, 2.0], dtype=np.float64)
        matrix = np.array([[-2.0, -0.0], [0.0, 0.5]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(divide="ignore", invalid="ignore"):
                expected = np.reciprocal(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(divide="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.reciprocal(np.array(value))
                self.assertEqual(np.signbit(observed), np.signbit(expected))
        for value in (np.inf, -np.inf):
            with self.subTest(infinity=value), np.errstate(divide="ignore", invalid="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.reciprocal(np.array(value))
                self.assertEqual(np.signbit(observed), np.signbit(expected))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.reciprocal B")

    def test_integral_rounding_preserves_computed_dtype(self):
        matrix = np.array([[3., -1., -0.], [4., 0., -8.]])
        for name in ("floor", "ceil", "trunc"):
            for producer in ("signbit", "argsort"):
                evaluate = jj.prepare(f"numpy.{name} numpy.{producer} A")
                direct = jj.prepare(f"numpy.{name} A")
                for array in (matrix, matrix.T, matrix[:, :0], np.array(-0.)):
                    with self.subTest(word=name, producer=producer, shape=array.shape):
                        intermediate = getattr(np, producer)(array)
                        expected = getattr(np, name)(intermediate)
                        actual = evaluate(A=array)
                        self.assertEqual(actual.shape, expected.shape)
                        self.assertEqual(actual.dtype, expected.dtype)
                        np.testing.assert_array_equal(actual, expected)
                        self.assertTrue(actual.flags.owndata)
                        with self.assertRaisesRegex(TypeError, "Float64 ndarray"):
                            direct(A=np.asarray(intermediate))
        with self.assertRaisesRegex(ValueError, "Float64"):
            jj.prepare("numpy.rint numpy.argsort A")(A=matrix)
        total = jj.prepare("numpy.sum numpy.ceil numpy.signbit A")(A=matrix)
        self.assertEqual(total.dtype, np.dtype(np.int64))
        self.assertEqual(total.item(), np.signbit(matrix).sum())

    def test_integral_unary_words_on_computed_nouns(self):
        matrix = np.array([[3., -1., -0.], [4., 0., -8.]])
        for name in ("square", "negative", "sign", "absolute", "real",
                     "imag", "conjugate", "positive", "nan_to_num"):
            integers = jj.prepare(f"numpy.{name} numpy.negative numpy.argsort A")
            flags = jj.prepare(f"numpy.{name} numpy.signbit A")
            for array in (matrix, matrix.T, matrix[:, :0], np.array(-0.)):
                with self.subTest(word=name, shape=array.shape):
                    expected = getattr(np, name)(-np.argsort(array))
                    actual = integers(A=array)
                    self.assertEqual(actual.shape, expected.shape)
                    self.assertEqual(actual.dtype, np.dtype(np.int64))
                    np.testing.assert_array_equal(actual, expected)
                    self.assertTrue(actual.flags.owndata)
                    if name in ("absolute", "real", "imag", "nan_to_num"):
                        actual = flags(A=array)
                        self.assertEqual(actual.dtype, np.dtype(np.bool_))
                        np.testing.assert_array_equal(actual, getattr(np, name)(np.signbit(array)))
                        self.assertTrue(actual.flags.owndata)
                    else:
                        with self.assertRaisesRegex(ValueError, "Int64 or Float64"):
                            flags(A=array)
            total = jj.prepare(f"numpy.sum numpy.{name} numpy.argsort A")(A=matrix)
            self.assertEqual(total.dtype, np.dtype(np.int64))
            self.assertEqual(total.item(), getattr(np, name)(np.argsort(matrix)).sum())
            with self.assertRaisesRegex(TypeError, "Float64 ndarray"):
                jj.prepare(f"numpy.{name} A")(A=np.argsort(matrix))

    def test_integral_sum_on_computed_nouns(self):
        matrix = np.array([[3., -1., -0.], [4., 0., -8.]])
        for name in ("signbit", "argsort"):
            for suffix, axis in (("", None), (" axis 0", 0), (" axis _1", -1)):
                evaluate = jj.prepare(f"numpy.sum{suffix} numpy.{name} A")
                for array in (matrix, matrix.T, matrix[:, :0], matrix[:0], np.array(-0.)):
                    with self.subTest(word=name, shape=array.shape, axis=axis):
                        values = getattr(np, name)(array)
                        expected = np.sum(values, axis=axis)
                        actual = evaluate(A=array)
                        self.assertEqual(actual.shape, expected.shape)
                        self.assertEqual(actual.dtype, np.dtype(np.int64))
                        self.assertTrue(actual.flags.owndata)
                        np.testing.assert_array_equal(actual, expected)
                        with self.assertRaisesRegex(TypeError, "Float64 ndarray"):
                            jj.prepare("numpy.sum A")(A=np.asarray(values))
        pipeline = jj.prepare(
            "numpy.sum axis 1 numpy.diff axis 1 (numpy.argsort A) numpy.add numpy.signbit A"
        )
        expected = np.diff(np.argsort(matrix) + np.signbit(matrix), axis=1).sum(axis=1)
        np.testing.assert_array_equal(pipeline(A=matrix), expected)

    def test_integral_products_and_scans_on_computed_nouns(self):
        matrix = np.array([[3., -1., -0.], [4., 0., -8.]])
        arrays = (matrix, matrix.T, matrix[:, :0], matrix[:0], np.array(-0.),
                  np.arange(24., dtype=np.float64)[::-1])
        for op in (np.prod, np.nansum, np.nanprod, np.cumsum, np.cumprod):
            word = f"numpy.{op.__name__}"
            for name in ("signbit", "argsort"):
                for suffix, axis in (("", None), (" axis 0", 0), (" axis _1", -1)):
                    evaluate = jj.prepare(f"{word}{suffix} numpy.{name} A")
                    for array in arrays:
                        with self.subTest(op=word, source=name, shape=array.shape, axis=axis):
                            values = getattr(np, name)(array)
                            actual = evaluate(A=array)
                            expected = op(values, axis=axis)
                            np.testing.assert_array_equal(actual, np.asarray(expected), strict=True)
                            self.assertEqual(actual.dtype, np.dtype(np.int64))
                            self.assertTrue(actual.flags.owndata)
                with self.assertRaisesRegex(TypeError, "Float64 ndarray"):
                    jj.prepare(f"{word} A")(A=getattr(np, name)(matrix))
        for name in ("signbit", "argsort"):
            for word in ("nanmean", "nanmin", "nanmax", "ptp"):
                with self.subTest(word=word, source=name), self.assertRaisesRegex(ValueError, "Float64"):
                    jj.prepare(f"numpy.{word} numpy.{name} A")(A=matrix)
        negative = -np.arange(1., 25.)
        values = np.argsort(negative) + np.signbit(negative)
        for op in (np.prod, np.nanprod, np.cumprod):
            evaluate = jj.prepare(f"numpy.{op.__name__} (numpy.argsort A) numpy.add numpy.signbit A")
            np.testing.assert_array_equal(evaluate(A=negative), np.asarray(op(values)), strict=True)

    def test_computed_integral_axis_pipeline_falls_back(self):
        matrix = np.array([[3., -1., -0.], [4., 0., -8.]])
        offset = matrix[0]
        integers = np.argsort(matrix)
        for axis in (0, 1):
            evaluate = jj.prepare(f"numpy.sum axis {axis} numpy.diff axis {axis} numpy.argsort A")
            actual = evaluate(A=matrix)
            self.assertEqual(actual.dtype, np.dtype(np.int64))
            np.testing.assert_array_equal(actual, np.diff(integers, axis=axis).sum(axis=axis))
        pipeline = jj.prepare(
            "numpy.sum axis _1 numpy.diff (numpy.argsort A) numpy.add numpy.signbit offset"
        )
        actual = pipeline(A=matrix, offset=offset)
        self.assertEqual(actual.dtype, np.dtype(np.int64))
        expected = np.diff(integers + np.signbit(offset)).sum(axis=-1)
        np.testing.assert_array_equal(actual, expected)
        product = jj.prepare("numpy.prod axis 1 numpy.diff numpy.argsort A")
        np.testing.assert_array_equal(product(A=matrix), np.diff(integers).prod(axis=1), strict=True)
        for source in ("numpy.mean axis 1 numpy.diff numpy.argsort A",
                       "numpy.sum axis 1 A numpy.add numpy.signbit offset"):
            with self.subTest(source=source), self.assertRaisesRegex(ValueError, "Float64"):
                arguments = {"A": matrix}
                if "offset" in source:
                    arguments["offset"] = offset
                jj.prepare(source)(**arguments)

    def test_prepared_numpy_floor(self):
        evaluate = jj.prepare("numpy.floor A")
        vector = np.array([-1.5, -1.0, -0.0, 0.0, 1.5], dtype=np.float64)
        matrix = vector[:4].reshape(2, 2)
        empty = matrix[:, :0]
        for array in (vector, matrix, matrix.T, np.array(np.inf), np.array(-np.inf), np.array(np.nan), empty):
            with self.subTest(shape=array.shape), np.errstate(all="ignore"):
                expected = np.floor(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value):
                observed = evaluate(A=np.array(value))
                self.assertEqual(np.signbit(observed), np.signbit(np.floor(value)))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.floor B")

    def test_prepared_numpy_imag(self):
        evaluate = jj.prepare("numpy.imag A")
        vector = np.array([-2.0, -0.0, 0.0, 1.5], dtype=np.float64)
        matrix = np.array([[-2.0, -0.0], [0.0, 1.5]], dtype=np.float64)
        empty = matrix[:, :0]
        bit_patterns = (
            np.array(0.0, dtype=np.float64),
            np.array(-0.0, dtype=np.float64),
            np.array(np.inf, dtype=np.float64),
            np.array(-np.inf, dtype=np.float64),
            np.frombuffer(np.uint64(0x7FF8000000000000).tobytes(), dtype=np.float64),
            np.frombuffer(np.uint64(0x7FF8000000000021).tobytes(), dtype=np.float64),
            np.frombuffer(np.uint64(0xFFF8000000000000).tobytes(), dtype=np.float64),
            np.frombuffer(np.uint64(0xFFF3175CED3B817F).tobytes(), dtype=np.float64),
            np.frombuffer(np.uint64(0x1).tobytes(), dtype=np.float64),
            np.frombuffer(np.uint64(0x8000000000000001).tobytes(), dtype=np.float64),
            np.array(1.0, dtype=np.float64),
            np.array(-1.0, dtype=np.float64),
        )
        for array in (
            vector,
            matrix,
            matrix.T,
            empty,
            *bit_patterns,
        ):
            with self.subTest(shape=array.shape):
                expected = np.imag(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                np.testing.assert_array_equal(observed, expected)
                if array.size:
                    zeros = expected == 0.0
                    np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if np.issubdtype(array.dtype, np.floating) and array.size == 1:
                    np.testing.assert_array_equal(
                        np.asarray(observed).view(np.uint64),
                        np.asarray(expected).view(np.uint64),
                    )
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.imag B")

    def test_prepared_numpy_ceil(self):
        evaluate = jj.prepare("numpy.ceil A")
        vector = np.array([-1.5, -1.0, -0.0, 0.0, 1.5], dtype=np.float64)
        matrix = vector[:4].reshape(2, 2)
        empty = matrix[:, :0]
        for array in (vector, matrix, matrix.T, np.array(np.inf), np.array(-np.inf), np.array(np.nan), empty):
            with self.subTest(shape=array.shape), np.errstate(all="ignore"):
                expected = np.ceil(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value):
                observed = evaluate(A=np.array(value))
                self.assertEqual(np.signbit(observed), np.signbit(np.ceil(value)))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.ceil B")

    def test_prepared_numpy_conjugate(self):
        evaluate = jj.prepare("numpy.conjugate A")
        vector = np.array([-2.0, -0.0, 0.0, 1.5], dtype=np.float64)
        matrix = np.array([[-2.0, -0.0], [0.0, 1.5]], dtype=np.float64)
        empty = matrix[:, :0]
        bit_patterns = (
            np.array(0.0, dtype=np.float64),
            np.array(-0.0, dtype=np.float64),
            np.array(np.inf, dtype=np.float64),
            np.array(-np.inf, dtype=np.float64),
            np.frombuffer(np.uint64(0x7FF8000000000000).tobytes(), dtype=np.float64),
            np.frombuffer(np.uint64(0x7FF8000000000021).tobytes(), dtype=np.float64),
            np.frombuffer(np.uint64(0xFFF8000000000000).tobytes(), dtype=np.float64),
            np.frombuffer(np.uint64(0x1).tobytes(), dtype=np.float64),
            np.frombuffer(np.uint64(0x8000000000000001).tobytes(), dtype=np.float64),
        )
        for array in (
            vector,
            matrix,
            matrix.T,
            empty,
            *bit_patterns,
        ):
            with self.subTest(shape=array.shape):
                expected = np.conjugate(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                np.testing.assert_array_equal(observed, expected)
                zeros = expected == 0.0
                if zeros.any():
                    np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if np.issubdtype(array.dtype, np.floating) and array.size == 1:
                    observed_bits = observed.view(np.uint64)
                    expected_bits = expected.view(np.uint64)
                    if expected_bits == 0x7FF8000000000021:
                        self.assertEqual(observed_bits, expected_bits)
        for value in (-0.0, 0.0):
            with self.subTest(zero=value):
                observed = evaluate(A=np.array(value))
                expected = np.conjugate(np.array(value))
                self.assertEqual(observed.view(np.uint64), expected.view(np.uint64))
        with self.subTest(case="signaling nan"):
            snan = np.frombuffer(np.uint64(0x7FF8000000000021).tobytes(), dtype=np.float64)
            observed = evaluate(A=snan)
            expected = np.conjugate(snan)
            self.assertEqual(observed.view(np.uint64), expected.view(np.uint64))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.conjugate B")

    def test_prepared_numpy_real(self):
        evaluate = jj.prepare("numpy.real A")
        vector = np.array([-2.0, -0.0, 0.0, 1.5], dtype=np.float64)
        matrix = np.array([[-2.0, -0.0], [0.0, 1.5]], dtype=np.float64)
        empty = matrix[:, :0]
        bit_patterns = (
            np.array(0.0, dtype=np.float64),
            np.array(-0.0, dtype=np.float64),
            np.array(np.inf, dtype=np.float64),
            np.array(-np.inf, dtype=np.float64),
            np.frombuffer(np.uint64(0x7FF8000000000000).tobytes(), dtype=np.float64),
            np.frombuffer(np.uint64(0x7FF8000000000021).tobytes(), dtype=np.float64),
            np.frombuffer(np.uint64(0xFFF8000000000000).tobytes(), dtype=np.float64),
            np.frombuffer(np.uint64(0x1).tobytes(), dtype=np.float64),
            np.frombuffer(np.uint64(0x8000000000000001).tobytes(), dtype=np.float64),
        )
        for array in (
            vector,
            matrix,
            matrix.T,
            empty,
            *bit_patterns,
        ):
            with self.subTest(shape=array.shape):
                expected = np.real(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                np.testing.assert_array_equal(observed, expected)
                zeros = expected == 0.0
                if zeros.any():
                    np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if np.issubdtype(array.dtype, np.floating) and array.size == 1:
                    observed_bits = observed.view(np.uint64)
                    expected_bits = expected.view(np.uint64)
                    if expected_bits == 0x7FF8000000000021:
                        self.assertEqual(observed_bits, expected_bits)
        for value in (-0.0, 0.0):
            with self.subTest(zero=value):
                observed = evaluate(A=np.array(value))
                expected = np.real(np.array(value))
                self.assertEqual(observed.view(np.uint64), expected.view(np.uint64))
        with self.subTest(case="signaling nan"):
            snan = np.frombuffer(np.uint64(0x7FF8000000000021).tobytes(), dtype=np.float64)
            observed = evaluate(A=snan)
            expected = np.real(snan)
            self.assertEqual(observed.view(np.uint64), expected.view(np.uint64))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.real B")

    def test_prepared_numpy_trunc(self):
        evaluate = jj.prepare("numpy.trunc A")
        vector = np.array([-1.5, -1.0, -0.0, 0.0, 1.5], dtype=np.float64)
        matrix = vector[:4].reshape(2, 2)
        empty = matrix[:, :0]
        for array in (vector, matrix, matrix.T, np.array(np.inf), np.array(-np.inf), np.array(np.nan), empty):
            with self.subTest(shape=array.shape), np.errstate(all="ignore"):
                expected = np.trunc(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value):
                observed = evaluate(A=np.array(value))
                self.assertEqual(np.signbit(observed), np.signbit(np.trunc(value)))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.trunc B")

    def test_rint_with_upward_rounding(self):
        # FE_UPWARD from fenv.h on our macOS arm64 and Linux x86-64 targets.
        upward = {("darwin", "arm64"): 0x400000, ("linux", "x86_64"): 0x800}.get(
            (sys.platform, os.uname().machine)
        )
        if upward is None:
            self.skipTest("FE_UPWARD is unknown on this architecture")
        fenv = ctypes.CDLL(None)
        previous = fenv.fegetround()
        self.assertGreaterEqual(previous, 0)
        evaluate = jj.prepare("numpy.rint A")
        values = np.array([0.1, 0.5, 1.5, -0.1, -0.5, -1.5])
        expected = np.rint(values).view(np.uint64)
        try:
            self.assertEqual(fenv.fesetround(upward), 0)
            actual = evaluate(A=values)
        finally:
            self.assertEqual(fenv.fesetround(previous), 0)
        np.testing.assert_array_equal(actual.view(np.uint64), expected)

    def test_prepared_numpy_rint(self):
        evaluate = jj.prepare("numpy.rint A")
        vector = np.array([-1.5, -1.0, -0.0, 0.0, 1.5, 2.5, -2.5], dtype=np.float64)
        matrix = np.array([[2.5, 1.5], [-2.5, -1.5]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (vector, matrix, matrix.T, np.array(np.inf), np.array(-np.inf), np.array(np.nan), empty):
            with self.subTest(shape=array.shape), np.errstate(all="ignore"):
                expected = np.rint(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value):
                observed = evaluate(A=np.array(value))
                self.assertEqual(np.signbit(observed), np.signbit(np.rint(value)))
        with self.subTest(half=2.5):
            self.assertEqual(evaluate(A=np.array(2.5)), np.rint(2.5))
        with self.subTest(half=-2.5):
            self.assertEqual(evaluate(A=np.array(-2.5)), np.rint(-2.5))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.rint B")

    def test_prepared_numpy_cbrt(self):
        evaluate = jj.prepare("numpy.cbrt A")
        vector = np.array([-8.0, -1.0, -0.0, 0.0, 1.0, 8.0, 27.0], dtype=np.float64)
        matrix = np.array([[8.0, 1.0], [-8.0, -1.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (vector, matrix, matrix.T, np.array(np.inf), np.array(-np.inf), np.array(np.nan), empty):
            with self.subTest(shape=array.shape), np.errstate(all="ignore"):
                expected = np.cbrt(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                self.check_float_values(observed, expected, 1)
        for value in (-0.0, 0.0):
            with self.subTest(zero=value):
                observed = evaluate(A=np.array(value))
                self.assertEqual(np.signbit(observed), np.signbit(np.cbrt(value)))
        with self.subTest(cube=-8.0):
            self.assertEqual(evaluate(A=np.array(-8.0)), np.cbrt(-8.0))
        with self.subTest(cube=27.0):
            np.testing.assert_array_max_ulp(evaluate(A=np.array(27.0)), np.cbrt(27.0), 1)
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.cbrt B")

    def test_prepared_scipy_special_cbrt(self):
        evaluate = jj.prepare("scipy.special.cbrt A")
        vector = np.array([-8.0, -1.0, -0.0, 0.0, 1.0, 8.0, 27.0], dtype=np.float64)
        matrix = np.array([[8.0, 1.0], [-8.0, -1.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (vector, matrix, matrix.T, np.array(np.inf), np.array(-np.inf), np.array(np.nan), empty):
            with self.subTest(shape=array.shape), np.errstate(all="ignore"):
                expected = np.cbrt(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                self.assertTrue(observed.flags.owndata)
                self.check_float_values(observed, expected, 4)
        for source in ("scipy.special.cbrt A", "scipy.special.cbrt numpy.positive A"):
            evaluate = jj.prepare(source)
            for index in (np.s_[:], np.s_[0], np.s_[::-1, ::-2], np.s_[:0], np.s_[:, :0]):
                values = matrix[index]
                with self.subTest(source=source, shape=values.shape):
                    actual = evaluate(A=values)
                    self.assertEqual(actual.shape, values.shape)
                    self.assertFalse(np.shares_memory(actual, values))
                    self.check_float_values(actual, np.cbrt(values), 4)
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A scipy.special.cbrt B")

    @requires_scipy
    def test_prepared_scipy_special_cbrt_reference(self):
        from scipy import special
        self.check_prepared_unary("scipy.special.cbrt", special.cbrt, 4)

    def test_prepared_scipy_special_log1p(self):
        evaluate = jj.prepare("scipy.special.log1p A")
        # log1p rounds to its input for the smallest positive and negative subnormals.
        tiny_bits = np.array([1, (1 << 63) + 1], dtype=np.uint64)
        np.testing.assert_array_equal(evaluate(A=tiny_bits.view(np.float64)).view(np.uint64), tiny_bits)
        self.assertEqual(evaluate(A=np.array(-1.0)).item(), -np.inf)
        vector = np.array([-0.5, -0.0, 0.0, 0.5, 1.0, 2.0, 10.0], dtype=np.float64)
        matrix = np.array([[0.5, 1.0], [-0.5, 2.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (vector, matrix, matrix.T, np.array(np.inf), np.array(-np.inf), np.array(np.nan), empty):
            with self.subTest(shape=array.shape), np.errstate(all="ignore"):
                expected = np.log1p(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                self.assertTrue(observed.flags.owndata)
                self.check_float_values(observed, expected, 4)
        for source in ("scipy.special.log1p A", "scipy.special.log1p numpy.positive A"):
            evaluate = jj.prepare(source)
            for index in (np.s_[:], np.s_[0], np.s_[::-1, ::-2], np.s_[:0], np.s_[:, :0]):
                values = matrix[index]
                with self.subTest(source=source, shape=values.shape):
                    actual = evaluate(A=values)
                    self.assertEqual(actual.shape, values.shape)
                    self.assertFalse(np.shares_memory(actual, values))
                    self.check_float_values(actual, np.log1p(values), 4)
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A scipy.special.log1p B")

    @requires_scipy
    def test_prepared_scipy_special_log1p_reference(self):
        from scipy import special
        self.check_prepared_unary("scipy.special.log1p", special.log1p, 4)

    def test_prepared_numpy_log2(self):
        evaluate = jj.prepare("numpy.log2 A")
        vector = np.array([0.25, 0.5, 1.0, 2.0, 4.0, 8.0], dtype=np.float64)
        matrix = np.array([[0.25, 0.5], [1.0, 2.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(-1.0),
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(divide="ignore", invalid="ignore"):
                expected = np.log2(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(divide="ignore", invalid="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.log2(value)
                np.testing.assert_array_equal(observed, expected)
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.log2 B")

    def test_prepared_numpy_exp2(self):
        evaluate = jj.prepare("numpy.exp2 A")
        vector = np.array([-2.0, -1.0, -0.0, 0.0, 1.0, 2.0, 3.0], dtype=np.float64)
        matrix = np.array([[-2.0, -1.0], [0.0, 1.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(over="ignore", invalid="ignore"):
                expected = np.exp2(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(over="ignore", invalid="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.exp2(value)
                np.testing.assert_array_equal(observed, expected)
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.exp2 B")

    def test_prepared_numpy_asinh(self):
        evaluate = jj.prepare("numpy.asinh A")
        vector = np.array([-1.0, -0.0, 0.0, 1.0], dtype=np.float64)
        matrix = np.array([[-1.0, -0.0], [0.0, 1.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(over="ignore", invalid="ignore"):
                expected = np.asinh(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(over="ignore", invalid="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.asinh(value)
                np.testing.assert_array_equal(observed, expected)
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.asinh B")

    def test_prepared_numpy_acosh(self):
        evaluate = jj.prepare("numpy.acosh A")
        vector = np.array([1.0, 2.0, -0.0, 0.0, -1.0], dtype=np.float64)
        boundaries = np.array([
            np.nextafter(1.0, 0.0), np.nextafter(1.0, np.inf),
            0.5, 3.0, np.finfo(np.float64).max,
        ])
        matrix = np.array([[1.0, 2.0], [1.0, 2.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            boundaries,
            *(np.array(value) for value in boundaries),
            matrix,
            matrix.T,
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(over="ignore", invalid="ignore", divide="ignore"):
                expected = np.acosh(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    # System libm and NumPy can round a finite result one ULP apart.
                    np.testing.assert_array_max_ulp(observed[finite_nonzero], expected[finite_nonzero], maxulp=1)
                    self.assertTrue(np.all(observed[finite_nonzero] != 0.0))
                    np.testing.assert_array_equal(np.signbit(observed[finite_nonzero]), np.signbit(expected[finite_nonzero]))
        with self.subTest(case="acosh of one is positive zero"):
            observed = evaluate(A=np.array(1.0))
            expected = np.acosh(1.0)
            np.testing.assert_array_equal(observed, expected)
            self.assertFalse(np.signbit(observed))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.acosh B")

    def test_prepared_numpy_angle(self):
        evaluate = jj.prepare("numpy.angle A")
        pi = np.frombuffer((0x400921FB54442D18).to_bytes(8, "little"), dtype=np.float64)[0]
        pos_zero = np.frombuffer((0x0).to_bytes(8, "little"), dtype=np.float64)[0]
        payload_nan = np.frombuffer((0x7FF8000000000021).to_bytes(8, "little"), dtype=np.float64)[0]
        neg_nan = np.frombuffer((0xFFF8000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        matrix = np.array([[0.0, 1.0], [-0.0, -1.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for value in (0.0, -0.0, 1.0, -1.0, np.inf, -np.inf, np.nan, payload_nan, neg_nan):
            with self.subTest(value=value), np.errstate(over="ignore", invalid="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.angle(value)
                np.testing.assert_array_equal(observed, expected)
        with self.subTest(case="negative zero bits"):
            observed = evaluate(A=np.array(-0.0))
            self.assertEqual(observed.view(np.uint64).item(), 0x400921FB54442D18)
        with self.subTest(case="quiet NaN bits"):
            observed = evaluate(A=np.array(np.nan))
            self.assertTrue(np.isnan(observed.item()))
        with self.subTest(case="payload NaN bits"):
            observed = evaluate(A=np.array(payload_nan))
            self.assertEqual(observed.view(np.uint64).item(), 0x7FF8000000000021)
        with self.subTest(case="negative NaN bits"):
            observed = evaluate(A=np.array(neg_nan))
            self.assertEqual(observed.view(np.uint64).item(), 0xFFF8000000000000)
        with self.subTest(case="positive zero bits"):
            observed = evaluate(A=np.array(0.0))
            self.assertEqual(observed.view(np.uint64).item(), 0x0)
        with self.subTest(case="pi reference"):
            self.assertEqual(pi.view(np.uint64).item(), 0x400921FB54442D18)
            self.assertEqual(pos_zero.view(np.uint64).item(), 0x0)
        for array in (matrix, matrix.T, empty):
            with self.subTest(shape=array.shape), np.errstate(over="ignore", invalid="ignore"):
                expected = np.angle(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                np.testing.assert_array_equal(observed, expected)
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.angle B")

    def test_prepared_numpy_arccos(self):
        evaluate = jj.prepare("numpy.arccos A")
        vector = np.array([-1.0, -0.0, 0.0, 1.0], dtype=np.float64)
        matrix = np.array([[-1.0, -0.0], [0.0, 1.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(2.0),
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(over="ignore", invalid="ignore"):
                expected = np.arccos(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(over="ignore", invalid="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.arccos(0.0)
                np.testing.assert_array_equal(observed, expected)
                self.assertFalse(np.signbit(observed))
        with self.subTest(case="arccos of one is positive zero"):
            observed = evaluate(A=np.array(1.0))
            expected = np.arccos(1.0)
            np.testing.assert_array_equal(observed, expected)
            self.assertFalse(np.signbit(observed))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.arccos B")

    def test_prepared_numpy_arcsin(self):
        evaluate = jj.prepare("numpy.arcsin A")
        vector = np.array([-1.0, -0.5, -0.0, 0.0, 0.5, 1.0], dtype=np.float64)
        matrix = np.array([[-1.0, -0.5, -0.0], [0.0, 0.5, 1.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(2.0),
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(over="ignore", invalid="ignore"):
                expected = np.arcsin(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(over="ignore", invalid="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.arcsin(value)
                np.testing.assert_array_equal(observed, expected)
                np.testing.assert_array_equal(np.signbit(observed), np.signbit(expected))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.arcsin B")

    def test_prepared_numpy_arctan(self):
        evaluate = jj.prepare("numpy.arctan A")
        vector = np.array([-1.0, -0.0, 0.0, 1.0], dtype=np.float64)
        matrix = np.array([[-1.0, -0.0], [0.0, 1.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(over="ignore", invalid="ignore"):
                expected = np.arctan(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(over="ignore", invalid="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.arctan(value)
                np.testing.assert_array_equal(observed, expected)
                np.testing.assert_array_equal(np.signbit(observed), np.signbit(expected))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.arctan B")

    def test_prepared_numpy_atanh(self):
        evaluate = jj.prepare("numpy.atanh A")
        vector = np.array([-1.0, -0.5, -0.0, 0.0, 0.5, 1.0], dtype=np.float64)
        boundaries = np.array([
            -2.0, np.nextafter(-1.0, 0.0), np.nextafter(-1.0, -np.inf),
            -np.nextafter(0.0, 1.0), np.nextafter(0.0, 1.0),
            np.nextafter(1.0, 0.0), np.nextafter(1.0, np.inf), 2.0,
        ])
        matrix = np.array([[-0.5, -0.0], [0.0, 0.5]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            boundaries,
            *(np.array(value) for value in boundaries),
            matrix,
            matrix.T,
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(over="ignore", invalid="ignore", divide="ignore"):
                expected = np.atanh(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    # Match the one-ULP finite allowance in the Mojo replay.
                    np.testing.assert_array_max_ulp(observed[finite_nonzero], expected[finite_nonzero], maxulp=1)
                    self.assertTrue(np.all(observed[finite_nonzero] != 0.0))
                    np.testing.assert_array_equal(np.signbit(observed[finite_nonzero]), np.signbit(expected[finite_nonzero]))
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(over="ignore", invalid="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.atanh(value)
                np.testing.assert_array_equal(observed, expected)
                np.testing.assert_array_equal(np.signbit(observed), np.signbit(expected))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.atanh B")

    def test_prepared_numpy_cosh(self):
        evaluate = jj.prepare("numpy.cosh A")
        vector = np.array([-1.0, -0.0, 0.0, 1.0], dtype=np.float64)
        matrix = np.array([[-1.0, -0.0], [0.0, 1.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(over="ignore", invalid="ignore"):
                expected = np.cosh(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(over="ignore", invalid="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.cosh(value)
                np.testing.assert_array_equal(observed, expected)
                self.assertFalse(np.signbit(observed))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.cosh B")

    def test_prepared_numpy_deg2rad(self):
        evaluate = jj.prepare("numpy.deg2rad A")
        vector = np.array([-180.0, -90.0, -0.0, 0.0, 90.0, 180.0], dtype=np.float64)
        matrix = np.array([[180.0, -180.0], [90.0, -0.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(all="ignore"):
                expected = np.deg2rad(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(all="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.deg2rad(value)
                np.testing.assert_array_equal(observed, expected)
                np.testing.assert_array_equal(np.signbit(observed), np.signbit(expected))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.deg2rad B")

    def test_prepared_numpy_rad2deg(self):
        evaluate = jj.prepare("numpy.rad2deg A")
        pi = np.frombuffer((0x400921FB54442D18).to_bytes(8, "little"), dtype=np.float64)[0]
        half_pi = np.frombuffer((0x3FF921FB54442D18).to_bytes(8, "little"), dtype=np.float64)[0]
        vector = np.array([-pi, -half_pi, -0.0, 0.0, half_pi, pi], dtype=np.float64)
        matrix = np.array([[pi, -pi], [half_pi, -0.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(all="ignore"):
                expected = np.rad2deg(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(all="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.rad2deg(value)
                np.testing.assert_array_equal(observed, expected)
                np.testing.assert_array_equal(np.signbit(observed), np.signbit(expected))
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.rad2deg B")

    def test_prepared_numpy_sinc(self):
        evaluate = jj.prepare("numpy.sinc A")
        vector = np.array([-1.0, -0.0, 0.0, 1.0], dtype=np.float64)
        matrix = np.array([[-1.0, -0.0], [0.0, 1.0]], dtype=np.float64)
        empty = matrix[:, :0]
        one = np.frombuffer((0x3FF0000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(divide="ignore", invalid="ignore"):
                expected = np.sinc(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(divide="ignore", invalid="ignore"):
                observed = evaluate(A=np.array(value))
                self.assertEqual(observed.item(), one)
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.sinc B")

    def test_prepared_numpy_spacing(self):
        evaluate = jj.prepare("numpy.spacing A")
        subnormal = np.frombuffer((0x1).to_bytes(8, "little"), dtype=np.float64)[0]
        signaling = np.frombuffer((0x7FF8000000000021).to_bytes(8, "little"), dtype=np.float64)[0]
        two_to_52 = np.frombuffer((0x4330000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        largest_finite = np.frombuffer((0x7FEFFFFFFFFFFFFF).to_bytes(8, "little"), dtype=np.float64)[0]
        matrix = np.array([[1.0, -1.0], [0.0, -0.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(over="ignore", invalid="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.spacing(value)
                np.testing.assert_array_equal(observed, expected)
                self.assertEqual(observed.view(np.uint64).item(), 0x1)
        for value in (1.0, -1.0, two_to_52, np.inf, -np.inf, np.nan, signaling, largest_finite, -largest_finite):
            with self.subTest(value=value), np.errstate(over="ignore", invalid="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.spacing(value)
                np.testing.assert_array_equal(observed, expected)
        with self.subTest(case="signaling payload"), np.errstate(over="ignore", invalid="ignore"):
            observed = evaluate(A=np.array(signaling))
            self.assertEqual(observed.view(np.uint64).item(), 0x7FF8000000000021)
        for array in (matrix, matrix.T, empty):
            with self.subTest(shape=array.shape), np.errstate(over="ignore", invalid="ignore"):
                expected = np.spacing(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                np.testing.assert_array_equal(observed, expected)
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.spacing B")

    def test_prepared_numpy_sinh(self):
        evaluate = jj.prepare("numpy.sinh A")
        vector = np.array([-1.0, -0.0, 0.0, 1.0], dtype=np.float64)
        matrix = np.array([[-1.0, -0.0], [0.0, 1.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(over="ignore", invalid="ignore"):
                expected = np.sinh(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                zeros = expected == 0.0
                np.testing.assert_array_equal(np.signbit(observed[zeros]), np.signbit(expected[zeros]))
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(over="ignore", invalid="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.sinh(value)
                np.testing.assert_array_equal(observed, expected)
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.sinh B")

    def test_prepared_numpy_log10(self):
        evaluate = jj.prepare("numpy.log10 A")
        vector = np.array([0.01, 0.1, 1.0, 10.0, 100.0], dtype=np.float64)
        matrix = np.array([[0.01, 0.1], [1.0, 10.0]], dtype=np.float64)
        empty = matrix[:, :0]
        for array in (
            vector,
            matrix,
            matrix.T,
            np.array(-1.0),
            np.array(np.inf),
            np.array(-np.inf),
            np.array(np.nan),
            empty,
        ):
            with self.subTest(shape=array.shape), np.errstate(divide="ignore", invalid="ignore"):
                expected = np.log10(array)
                observed = evaluate(A=array)
                self.assertEqual(observed.shape, expected.shape)
                self.assertEqual(observed.dtype, np.dtype(np.float64))
                finite_nonzero = np.isfinite(expected) & (expected != 0.0)
                np.testing.assert_array_equal(observed[~finite_nonzero], expected[~finite_nonzero])
                if finite_nonzero.any():
                    np.testing.assert_array_equal(observed[finite_nonzero], expected[finite_nonzero])
        for value in (-0.0, 0.0):
            with self.subTest(zero=value), np.errstate(divide="ignore", invalid="ignore"):
                observed = evaluate(A=np.array(value))
                expected = np.log10(value)
                np.testing.assert_array_equal(observed, expected)
        with self.subTest(case="two-argument phrase"), self.assertRaises(ValueError):
            jj.prepare("A numpy.log10 B")

    @requires_scipy
    def test_prepared_expit(self):
        from scipy.special import expit
        self.check_prepared_unary("scipy.special.expit", expit, 4)

    def test_prepared_statistics(self):
        matrix = np.array([[1., 2., 3.], [2., 4., 8.]])
        for name in ("var", "std"):
            reducer = getattr(np, name)
            for suffix, axis in (("", None), (" axis 0", 0), (" axis _1", -1)):
                evaluate = jj.prepare(f"numpy.{name}{suffix} A")
                for array in (matrix, matrix.T, matrix[:, ::-1], matrix[:0]):
                    with self.subTest(word=name, suffix=suffix, shape=array.shape), warnings.catch_warnings():
                        warnings.simplefilter("ignore", RuntimeWarning)
                        expected = reducer(np.ascontiguousarray(array), axis=axis)
                        np.testing.assert_array_equal(evaluate(A=array), expected)
                if axis is not None:
                    with self.assertRaises(ValueError):
                        evaluate(A=np.array(2.))

    def test_prepared_extrema(self):
        values = np.arange(8., dtype=np.float64).reshape(2, 4)[:, ::-1]
        for word, reduce in (("min", np.min), ("max", np.max)):
            for suffix, axis in (("", None), (" axis 0", 0), (" axis _1", -1)):
                with self.subTest(word=word, axis=axis):
                    evaluate = jj.prepare(f"numpy.{word}{suffix} A")
                    np.testing.assert_array_equal(evaluate(A=values), reduce(values, axis=axis))
                    if axis in (0, None):
                        with self.assertRaises(ValueError):
                            evaluate(A=values[:0])

    def test_prepared_numpy_nanmin(self):
        pos_zero = np.frombuffer((0x0).to_bytes(8, "little"), dtype=np.float64)[0]
        neg_zero = np.frombuffer((0x8000000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        quiet_nan = np.frombuffer((0x7FF8000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        snan = np.frombuffer((0xFFF0000000012345).to_bytes(8, "little"), dtype=np.float64)[0]
        shaped = np.array([[quiet_nan, 1.0], [neg_zero, pos_zero]], dtype=np.float64)
        mixed = np.array([[quiet_nan, quiet_nan], [1.0, -2.0]], dtype=np.float64)
        for suffix, axis in (("", None), (" axis 0", 0), (" axis _1", -1)):
            with self.subTest(suffix=suffix, axis=axis):
                evaluate = jj.prepare(f"numpy.nanmin{suffix} A")
                with np.errstate(all="ignore"):
                    expected = np.nanmin(np.ascontiguousarray(shaped), axis=axis)
                actual = evaluate(A=shaped)
                self.assertTrue(actual.flags.owndata)
                np.testing.assert_array_equal(actual, expected)
        with self.subTest(case="mixed axis 1"), np.errstate(all="ignore"):
            evaluate = jj.prepare("numpy.nanmin axis 1 A")
            expected = np.nanmin(mixed, axis=1)
            actual = evaluate(A=mixed)
            np.testing.assert_array_equal(actual, expected)
        with self.subTest(case="scalars"), np.errstate(all="ignore"):
            np.testing.assert_array_equal(
                jj.prepare("numpy.nanmin A")(A=np.array([3.0, quiet_nan, 1.0])),
                np.nanmin([3.0, quiet_nan, 1.0]),
            )
            np.testing.assert_array_equal(
                jj.prepare("numpy.nanmin A")(A=np.array([1.0, snan])),
                np.nanmin([1.0, snan]),
            )
        with self.assertRaises(TypeError):
            jj.prepare("numpy.nanmin A")(A=np.array([1, 2]))
        with self.assertRaises(ValueError):
            jj.prepare("numpy.nanmin A")(A=shaped[:0])

    def test_prepared_numpy_nanmax(self):
        pos_zero = np.frombuffer((0x0).to_bytes(8, "little"), dtype=np.float64)[0]
        neg_zero = np.frombuffer((0x8000000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        quiet_nan = np.frombuffer((0x7FF8000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        snan = np.frombuffer((0xFFF0000000012345).to_bytes(8, "little"), dtype=np.float64)[0]
        shaped = np.array([[quiet_nan, 1.0], [neg_zero, pos_zero]], dtype=np.float64)
        mixed = np.array([[quiet_nan, quiet_nan], [1.0, -2.0]], dtype=np.float64)
        for suffix, axis in (("", None), (" axis 0", 0), (" axis _1", -1)):
            with self.subTest(suffix=suffix, axis=axis):
                evaluate = jj.prepare(f"numpy.nanmax{suffix} A")
                with np.errstate(all="ignore"):
                    expected = np.nanmax(np.ascontiguousarray(shaped), axis=axis)
                actual = evaluate(A=shaped)
                self.assertTrue(actual.flags.owndata)
                np.testing.assert_array_equal(actual, expected)
        with self.subTest(case="mixed axis 1"), np.errstate(all="ignore"):
            evaluate = jj.prepare("numpy.nanmax axis 1 A")
            expected = np.nanmax(mixed, axis=1)
            actual = evaluate(A=mixed)
            np.testing.assert_array_equal(actual, expected)
        with self.subTest(case="scalars"), np.errstate(all="ignore"):
            np.testing.assert_array_equal(
                jj.prepare("numpy.nanmax A")(A=np.array([3.0, quiet_nan, 1.0])),
                np.nanmax([3.0, quiet_nan, 1.0]),
            )
            np.testing.assert_array_equal(
                jj.prepare("numpy.nanmax A")(A=np.array([1.0, snan])),
                np.nanmax([1.0, snan]),
            )
        with self.assertRaises(TypeError):
            jj.prepare("numpy.nanmax A")(A=np.array([1, 2]))
        with self.assertRaises(ValueError):
            jj.prepare("numpy.nanmax A")(A=shaped[:0])

    def test_nan_reduction_grouping(self):
        for name in ("nansum", "nanmean"):
            oracle = getattr(np, name)
            whole = jj.prepare(f"numpy.{name} A")
            rows = jj.prepare(f"numpy.{name} axis 1 A")
            columns = jj.prepare(f"numpy.{name} axis 0 A")
            for size in (7, 8, 9, 127, 128, 129, 1024):
                lane = np.ones(size)
                lane[0], lane[-1] = 1e16, -1e16
                with_nan = lane.copy()
                with_nan[1::7] = np.nan
                matrix = np.stack([lane, with_nan])
                strided = matrix.T.copy()
                with self.subTest(name=name, size=size):
                    for vector in matrix:
                        self.assertEqual(whole(A=vector), oracle(vector))
                    np.testing.assert_array_equal(rows(A=matrix), oracle(matrix, axis=1))
                    np.testing.assert_array_equal(columns(A=strided), oracle(strided, axis=0))

    def test_prepared_numpy_nansum(self):
        pos_zero = np.frombuffer((0x0).to_bytes(8, "little"), dtype=np.float64)[0]
        neg_zero = np.frombuffer((0x8000000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        quiet_nan = np.frombuffer((0x7FF8000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        snan = np.frombuffer((0xFFF0000000012345).to_bytes(8, "little"), dtype=np.float64)[0]
        shaped = np.array([[quiet_nan, 1.0], [neg_zero, 2.0]], dtype=np.float64)
        mixed = np.array([[quiet_nan, quiet_nan], [1.0, -2.0]], dtype=np.float64)
        for suffix, axis in (("", None), (" axis 0", 0), (" axis 1", 1)):
            with self.subTest(suffix=suffix, axis=axis):
                evaluate = jj.prepare(f"numpy.nansum{suffix} A")
                with np.errstate(all="ignore"):
                    expected = np.nansum(np.ascontiguousarray(shaped), axis=axis)
                actual = evaluate(A=shaped)
                self.assertTrue(actual.flags.owndata)
                np.testing.assert_array_equal(actual, expected)
        with self.subTest(case="mixed axis 1"), np.errstate(all="ignore"):
            evaluate = jj.prepare("numpy.nansum axis 1 A")
            expected = np.nansum(mixed, axis=1)
            actual = evaluate(A=mixed)
            np.testing.assert_array_equal(actual, expected)
        with self.subTest(case="scalars"), np.errstate(all="ignore"):
            np.testing.assert_array_equal(
                jj.prepare("numpy.nansum A")(A=np.array([3.0, quiet_nan, -3.0])),
                np.nansum([3.0, quiet_nan, -3.0]),
            )
            np.testing.assert_array_equal(
                jj.prepare("numpy.nansum A")(A=np.array([1.0, snan])),
                np.nansum([1.0, snan]),
            )
        with self.assertRaises(TypeError):
            jj.prepare("numpy.nansum A")(A=np.array([1, 2]))
        empty = np.empty((0,), dtype=np.float64)
        with self.subTest(case="empty"), np.errstate(all="ignore"):
            np.testing.assert_array_equal(jj.prepare("numpy.nansum A")(A=empty), np.nansum(empty))

    def test_prepared_numpy_nanprod(self):
        one = np.frombuffer((0x3FF0000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        neg_zero = np.frombuffer((0x8000000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        quiet_nan = np.frombuffer((0x7FF8000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        snan = np.frombuffer((0x7ff8000000000021).to_bytes(8, "little"), dtype=np.float64)[0]
        shaped = np.array([[quiet_nan, 2.0], [neg_zero, 3.0]], dtype=np.float64)
        mixed = np.array([[quiet_nan, quiet_nan], [1.0, -2.0]], dtype=np.float64)
        for suffix, axis in (("", None), (" axis 0", 0), (" axis 1", 1)):
            with self.subTest(suffix=suffix, axis=axis):
                evaluate = jj.prepare(f"numpy.nanprod{suffix} A")
                with np.errstate(all="ignore"):
                    expected = np.nanprod(np.ascontiguousarray(shaped), axis=axis)
                actual = evaluate(A=shaped)
                self.assertTrue(actual.flags.owndata)
                np.testing.assert_array_equal(actual, expected)
        with self.subTest(case="mixed axis 1"), np.errstate(all="ignore"):
            evaluate = jj.prepare("numpy.nanprod axis 1 A")
            expected = np.nanprod(mixed, axis=1)
            actual = evaluate(A=mixed)
            np.testing.assert_array_equal(actual, expected)
        with self.subTest(case="scalars"), np.errstate(all="ignore"):
            np.testing.assert_array_equal(
                jj.prepare("numpy.nanprod A")(A=np.array([2.0, quiet_nan, 3.0])),
                np.nanprod([2.0, quiet_nan, 3.0]),
            )
            np.testing.assert_array_equal(
                jj.prepare("numpy.nanprod A")(A=np.array([1.0, snan])),
                np.nanprod([1.0, snan]),
            )
        with self.assertRaises(TypeError):
            jj.prepare("numpy.nanprod A")(A=np.array([1, 2]))
        empty = np.empty((0,), dtype=np.float64)
        with self.subTest(case="empty"), np.errstate(all="ignore"):
            np.testing.assert_array_equal(jj.prepare("numpy.nanprod A")(A=empty), np.nanprod(empty))
            self.assertEqual(jj.prepare("numpy.nanprod A")(A=empty).item(), one)

    def test_prepared_numpy_nanmean(self):
        quiet_nan = np.frombuffer((0x7FF8000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        snan = np.frombuffer((0x7ff8000000000021).to_bytes(8, "little"), dtype=np.float64)[0]
        shaped = np.array([[np.nan, 1.0], [3.0, 5.0]], dtype=np.float64)
        mixed = np.array([[np.nan, np.nan], [1.0, 3.0]], dtype=np.float64)
        for suffix, axis in (("", None), (" axis 0", 0), (" axis 1", 1)):
            with self.subTest(suffix=suffix, axis=axis):
                evaluate = jj.prepare(f"numpy.nanmean{suffix} A")
                with np.errstate(all="ignore"):
                    expected = np.nanmean(np.ascontiguousarray(shaped), axis=axis)
                actual = evaluate(A=shaped)
                self.assertTrue(actual.flags.owndata)
                np.testing.assert_array_equal(actual, expected)
        with self.subTest(case="mixed axis 1"), np.errstate(all="ignore"):
            evaluate = jj.prepare("numpy.nanmean axis 1 A")
            expected = np.nanmean(mixed, axis=1)
            actual = evaluate(A=mixed)
            np.testing.assert_array_equal(actual, expected)
        with self.subTest(case="scalars"), np.errstate(all="ignore"):
            np.testing.assert_array_equal(
                jj.prepare("numpy.nanmean A")(A=np.array([1.0, quiet_nan, 3.0])),
                np.nanmean([1.0, quiet_nan, 3.0]),
            )
            np.testing.assert_array_equal(
                jj.prepare("numpy.nanmean A")(A=np.array([1.0, snan])),
                np.nanmean([1.0, snan]),
            )
        with self.assertRaises(TypeError):
            jj.prepare("numpy.nanmean A")(A=np.array([1, 2]))
        empty = np.empty((0,), dtype=np.float64)
        with self.subTest(case="empty"), np.errstate(all="ignore"):
            np.testing.assert_array_equal(jj.prepare("numpy.nanmean A")(A=empty), np.nanmean(empty))
            self.assertTrue(np.isnan(jj.prepare("numpy.nanmean A")(A=empty).item()))

    def test_prepared_numpy_ptp(self):
        snan = np.frombuffer((0x7ff8000000000021).to_bytes(8, "little"), dtype=np.float64)[0]
        payload_nan = np.frombuffer((0xfff3175ced3b817f).to_bytes(8, "little"), dtype=np.float64)[0]
        shaped = np.array([[1.0, 4.0], [2.0, 9.0]], dtype=np.float64)
        for suffix, axis in (("", None), (" axis 0", 0), (" axis 1", 1)):
            with self.subTest(suffix=suffix, axis=axis):
                evaluate = jj.prepare(f"numpy.ptp{suffix} A")
                with np.errstate(all="ignore"):
                    expected = np.ptp(np.ascontiguousarray(shaped), axis=axis)
                actual = evaluate(A=shaped)
                self.assertTrue(actual.flags.owndata)
                np.testing.assert_array_equal(actual, expected)
        with self.subTest(case="scalars"), np.errstate(all="ignore"):
            np.testing.assert_array_equal(
                jj.prepare("numpy.ptp A")(A=np.array([payload_nan, 1.0])),
                np.ptp([payload_nan, 1.0]),
            )
            np.testing.assert_array_equal(
                jj.prepare("numpy.ptp A")(A=np.array([snan])),
                np.ptp([snan]),
            )
        with self.assertRaises(TypeError):
            jj.prepare("numpy.ptp A")(A=np.array([1, 2]))
        with self.assertRaises(ValueError):
            jj.prepare("numpy.ptp A")(A=np.empty((0,), dtype=np.float64))

    @requires_scipy
    def test_prepared_special_functions(self):
        from scipy import special
        for name in ("log_expit", "erf", "erfc", "ndtr"):
            self.check_prepared_unary("scipy.special." + name, getattr(special, name), 8)

    def test_prepared_i1e(self):
        # Exact-input mathematics rounded at 100/160 decimal digits; pinned SciPy 1.18.0.
        # Frozen references require neither SciPy nor mpmath at evaluation time.
        cases = (
            (0x0000000000000000, 0x0000000000000000, 0x0000000000000000),
            (0x0000000000000001, 0x0000000000000000, 0x0000000000000001),
            (0x0000000000000002, 0x0000000000000001, 0x0000000000000001),
            (0x0000000000000003, 0x0000000000000001, 0x0000000000000002),
            (0x0000000000000004, 0x0000000000000002, 0x0000000000000002),
            (0x0000000000000005, 0x0000000000000002, 0x0000000000000003),
            (0x0000000000000006, 0x0000000000000003, 0x0000000000000003),
            (0x0000000000000007, 0x0000000000000003, 0x0000000000000004),
            (0x0000000000000008, 0x0000000000000004, 0x0000000000000004),
            (0x0000000000000009, 0x0000000000000004, 0x0000000000000005),
            (0x000000000000000a, 0x0000000000000005, 0x0000000000000005),
            (0x000000000000000b, 0x0000000000000005, 0x0000000000000006),
            (0x000fffffffffffff, 0x0007ffffffffffff, 0x0008000000000000),
            (0x0010000000000000, 0x0008000000000000, 0x0008000000000000),
            (0x0010000000000001, 0x0008000000000000, 0x0008000000000001),
            (0x001ffffffffffffe, 0x000fffffffffffff, 0x0010000000000000),
            (0x001fffffffffffff, 0x000fffffffffffff, 0x0010000000000000),
            (0x0020000000000000, 0x0010000000000000, 0x0010000000000001),
            (0x401c000000000000, 0x3fc236889cd346ad, 0x3fc236889cd346aa),
            (0x401ed22000000000, 0x3fc1759b56789b05, 0x3fc1759b56789afe),
            (0x401fa86000000000, 0x3fc140b2ceccb980, 0x3fc140b2ceccb979),
            (0x401fffffffffffec, 0x3fc12b94cad917cb, 0x3fc12b94cad917c8),
            (0x401ffffffffffffe, 0x3fc12b94cad917c7, 0x3fc12b94cad917c6),
            (0x401fffffffffffff, 0x3fc12b94cad917c6, 0x3fc12b94cad917c6),
            (0x4020000000000000, 0x3fc12b94cad917c6, 0x3fc12b94cad917c4),
            (0x4020000000000001, 0x3fc12b94cad917c6, 0x3fc12b94cad917c6),
            (0x4020000000000002, 0x3fc12b94cad917c5, 0x3fc12b94cad917c5),
            (0x4086300000000000, 0x3f8ea582f55bf479, 0x3f8ea582f55bf479),
            (0x408f400000000000, 0x3f89d3c26834858b, 0x3f89d3c26834858c),
            (0x4090000000000000, 0x3f8985e03d6d5c16, 0x3f8985e03d6d5c15),
            (0x7fe1ccf385ebc8a0, 0x1fe11dda54905d54, 0x1fe11dda54905d54),
            (0x7fefffffffffffff, 0x1fd9884533d43651, 0x1fd9884533d43652),
            (0x7ff0000000000000, 0x0000000000000000, 0x0000000000000000),
            (0x7ff8000000000000, 0x7ff8000000000000, 0xfff8000000000000),
            (0x8000000000000000, 0x0000000000000000, 0x0000000000000000),
            (0x8000000000000001, 0x8000000000000000, 0x8000000000000001),
            (0x8000000000000002, 0x8000000000000001, 0x8000000000000001),
            (0x8000000000000003, 0x8000000000000001, 0x8000000000000002),
            (0x8000000000000004, 0x8000000000000002, 0x8000000000000002),
            (0x8000000000000005, 0x8000000000000002, 0x8000000000000003),
            (0x8000000000000006, 0x8000000000000003, 0x8000000000000003),
            (0x8000000000000007, 0x8000000000000003, 0x8000000000000004),
            (0x8000000000000008, 0x8000000000000004, 0x8000000000000004),
            (0x8000000000000009, 0x8000000000000004, 0x8000000000000005),
            (0x800000000000000a, 0x8000000000000005, 0x8000000000000005),
            (0x800fffffffffffff, 0x8007ffffffffffff, 0x8008000000000000),
            (0x8010000000000000, 0x8008000000000000, 0x8008000000000000),
            (0x8010000000000001, 0x8008000000000000, 0x8008000000000001),
            (0x801fffffffffffff, 0x800fffffffffffff, 0x8010000000000000),
            (0x8020000000000000, 0x8010000000000000, 0x8010000000000001),
            (0xc01c000000000000, 0xbfc236889cd346ad, 0xbfc236889cd346aa),
            (0xc01fffffffffffec, 0xbfc12b94cad917cb, 0xbfc12b94cad917c8),
            (0xc01ffffffffffffe, 0xbfc12b94cad917c7, 0xbfc12b94cad917c6),
            (0xc01fffffffffffff, 0xbfc12b94cad917c6, 0xbfc12b94cad917c6),
            (0xc020000000000000, 0xbfc12b94cad917c6, 0xbfc12b94cad917c4),
            (0xc020000000000001, 0xbfc12b94cad917c6, 0xbfc12b94cad917c6),
            (0xc020000000000002, 0xbfc12b94cad917c5, 0xbfc12b94cad917c5),
            (0xc086300000000000, 0xbf8ea582f55bf479, 0xbf8ea582f55bf479),
            (0xc08f400000000000, 0xbf89d3c26834858b, 0xbf89d3c26834858c),
            (0xc090000000000000, 0xbf8985e03d6d5c16, 0xbf8985e03d6d5c15),
            (0xffe1ccf385ebc8a0, 0x9fe11dda54905d54, 0x9fe11dda54905d54),
            (0xffefffffffffffff, 0x9fd9884533d43651, 0x9fd9884533d43652),
            (0xfff0000000000000, 0x8000000000000000, 0x8000000000000000),
            (0xfff8000000000000, 0x7ff8000000000000, 0xfff8000000000000),
        )
        inputs, mathematical, scipy = np.array(cases, dtype=np.uint64).T.copy()
        matrix = inputs.view(np.float64).reshape(8, 8)
        references = (mathematical.view(np.float64).reshape(8, 8),
                      scipy.view(np.float64).reshape(8, 8))
        readonly = matrix.copy()
        readonly.flags.writeable = False
        for source in ("scipy.special.i1e A", "scipy.special.i1e numpy.positive A"):
            evaluate = jj.prepare(source)
            for values, wants in (
                (matrix, references), (readonly, references),
                (matrix.reshape(-1), tuple(want.reshape(-1) for want in references)),
                (matrix.reshape(-1)[::-3], tuple(want.reshape(-1)[::-3] for want in references)),
                (matrix.T, tuple(want.T for want in references)),
                (matrix[:, ::-2], tuple(want[:, ::-2] for want in references)),
                (matrix[:0], tuple(want[:0] for want in references)),
                (matrix[:, :0], tuple(want[:, :0] for want in references)),
                (np.empty((0,), dtype=np.float64), (np.empty((0,)), np.empty((0,)))),
                (matrix[0, 0:1].reshape(()), tuple(want[0, 0:1].reshape(()) for want in references)),
                (matrix[3, 0:1].reshape(()), tuple(want[3, 0:1].reshape(()) for want in references)),
            ):
                with self.subTest(source=source, shape=values.shape, strides=values.strides):
                    before = values.view(np.uint64).copy()
                    actual = evaluate(A=values)
                    self.assertEqual(actual.shape, values.shape)
                    self.assertEqual(actual.dtype, np.dtype(np.float64))
                    self.assertTrue(actual.flags.owndata)
                    self.assertFalse(np.shares_memory(actual, values))
                    special = (values == 0.) | np.isinf(values)
                    special_bits = np.where(values[special] < 0., np.uint64(0x8000000000000000), np.uint64(0))
                    np.testing.assert_array_equal(actual[special].view(np.uint64), special_bits)
                    for want in wants:
                        finite = np.isfinite(want)
                        observed = actual[finite]
                        expected = want[finite]
                        self.assertTrue(np.all(np.isfinite(observed)))
                        np.testing.assert_array_equal(np.signbit(observed), np.signbit(expected))
                        ob = observed.view(np.uint64)
                        eb = expected.view(np.uint64)
                        self.assertTrue(np.all(np.maximum(ob, eb) - np.minimum(ob, eb) <= 8))
                        self.assertTrue(np.all(np.abs(observed - expected) <= 2e-15 * np.abs(expected) + np.nextafter(0., 1.)))
                    nan_bits = actual.view(np.uint64)[np.isnan(actual)]
                    self.assertTrue(np.all((nan_bits & np.uint64(0x0008000000000000)) != 0))
                    np.testing.assert_array_equal(values.view(np.uint64), before)
            actual = evaluate(A=matrix)
            actual[0, 0] = 42.0
            np.testing.assert_array_equal(matrix.view(np.uint64), inputs.reshape(8, 8))
            np.testing.assert_array_equal(evaluate(A=matrix).view(np.uint64), evaluate(A=matrix.copy()).view(np.uint64))
            for values in (matrix.reshape(2, 4, 8), np.empty((2, 0, 3), dtype=np.float64)):
                with self.assertRaisesRegex(ValueError, "rank zero, one or two"):
                    evaluate(A=values)
            for values in (np.array([1], dtype=np.int64), np.array([1], dtype=np.float32),
                           np.array([True], dtype=np.bool_)):
                with self.assertRaises(TypeError):
                    evaluate(A=values)
        for source in ("A scipy.special.i1e B", "scipy.special.i1e axis 0 A"):
            with self.assertRaises(ValueError):
                jj.prepare(source)

    def test_prepared_i0e(self):
        # Exact-input mathematics rounded at 100/160 decimal digits; pinned SciPy 1.18.0.
        # Frozen references require neither SciPy nor mpmath at evaluation time.
        cases = (
            (0x0000000000000000, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x8000000000000000, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x0000000000000001, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x8000000000000001, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x000fffffffffffff, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x800fffffffffffff, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x0010000000000000, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x8010000000000000, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x3ca0000000000000, 0x3fefffffffffffff, 0x3ff0000000000000),
            (0xbca0000000000000, 0x3fefffffffffffff, 0x3ff0000000000000),
            (0x3d9c0bc0ff61fd8c, 0x3fefffffffff1fa2, 0x3fefffffffff1f9f),
            (0xbd9c0bc0ff61fd8c, 0x3fefffffffff1fa2, 0x3fefffffffff1f9f),
            (0x3e47bdffb5977e5d, 0x3feffffffa108013, 0x3feffffffa108014),
            (0xbe47bdffb5977e5d, 0x3feffffffa108013, 0x3feffffffa108014),
            (0x3fc0000000000000, 0x3fec59ae9f35d698, 0x3fec59ae9f35d698),
            (0xbfc0000000000000, 0x3fec59ae9f35d698, 0x3fec59ae9f35d698),
            (0x3fe0000000000000, 0x3fe4a42101eb0f47, 0x3fe4a42101eb0f47),
            (0xbfe0000000000000, 0x3fe4a42101eb0f47, 0x3fe4a42101eb0f47),
            (0x3ff0000000000000, 0x3fddcf01629a660e, 0x3fddcf01629a660e),
            (0xbff0000000000000, 0x3fddcf01629a660e, 0x3fddcf01629a660e),
            (0x4000000000000000, 0x3fd3be99b0fa5b87, 0x3fd3be99b0fa5b86),
            (0xc000000000000000, 0x3fd3be99b0fa5b87, 0x3fd3be99b0fa5b86),
            (0x4010000000000000, 0x3fca7f09f8eedf5a, 0x3fca7f09f8eedf5b),
            (0xc010000000000000, 0x3fca7f09f8eedf5a, 0x3fca7f09f8eedf5b),
            (0x401fffffffffffff, 0x3fc25bf8fe241e6b, 0x3fc25bf8fe241e6c),
            (0xc01fffffffffffff, 0x3fc25bf8fe241e6b, 0x3fc25bf8fe241e6c),
            (0x4020000000000000, 0x3fc25bf8fe241e6b, 0x3fc25bf8fe241e6a),
            (0xc020000000000000, 0x3fc25bf8fe241e6b, 0x3fc25bf8fe241e6a),
            (0x4020000000000001, 0x3fc25bf8fe241e6a, 0x3fc25bf8fe241e6a),
            (0xc020000000000001, 0x3fc25bf8fe241e6a, 0x3fc25bf8fe241e6a),
            (0x4024000000000000, 0x3fc05cd7c13a4cc0, 0x3fc05cd7c13a4cc0),
            (0xc024000000000000, 0x3fc05cd7c13a4cc0, 0x3fc05cd7c13a4cc0),
            (0x4030000000000000, 0x3fb9bd428ad249a5, 0x3fb9bd428ad249a5),
            (0xc030000000000000, 0x3fb9bd428ad249a5, 0x3fb9bd428ad249a5),
            (0x4040000000000000, 0x3fb220392d82f7bc, 0x3fb220392d82f7bc),
            (0xc040000000000000, 0x3fb220392d82f7bc, 0x3fb220392d82f7bc),
            (0x40591786ccd057f9, 0x3fa469f808d6f3ab, 0x3fa469f808d6f3aa),
            (0xc0591786ccd057f9, 0x3fa469f808d6f3ab, 0x3fa469f808d6f3aa),
            (0x4086283000000000, 0x3f8eb072ff96e040, 0x3f8eb072ff96e03f),
            (0xc086283000000000, 0x3f8eb072ff96e040, 0x3f8eb072ff96e03f),
            (0x40862e42fefa39ef, 0x3f8eac3e9574b0c1, 0x3f8eac3e9574b0c1),
            (0xc0862e42fefa39ef, 0x3f8eac3e9574b0c1, 0x3f8eac3e9574b0c1),
            (0x4086300000000000, 0x3f8eab0adb518689, 0x3f8eab0adb518689),
            (0xc086300000000000, 0x3f8eab0adb518689, 0x3f8eab0adb518689),
            (0x408f400000000000, 0x3f89d71158fd95e8, 0x3f89d71158fd95e8),
            (0xc08f400000000000, 0x3f89d71158fd95e8, 0x3f89d71158fd95e8),
            (0x40c3e4db8c51622b, 0x3f7030f3ce6a74f4, 0x3f7030f3ce6a74f3),
            (0xc0c3e4db8c51622b, 0x3f7030f3ce6a74f4, 0x3f7030f3ce6a74f3),
            (0x40f9ed618db1fb04, 0x3f540eaa3d5aa6ab, 0x3f540eaa3d5aa6ac),
            (0xc0f9ed618db1fb04, 0x3f540eaa3d5aa6ab, 0x3f540eaa3d5aa6ac),
            (0x4205329ac3c984ed, 0x3ecf5ed6a4a4e145, 0x3ecf5ed6a4a4e146),
            (0xc205329ac3c984ed, 0x3ecf5ed6a4a4e145, 0x3ecf5ed6a4a4e146),
            (0x54b249ad2594c37d, 0x3577e1c5cce67ae1, 0x3577e1c5cce67ae0),
            (0xd4b249ad2594c37d, 0x3577e1c5cce67ae1, 0x3577e1c5cce67ae0),
            (0x7fe1ccf385ebc8a0, 0x1fe11dda54905d54, 0x1fe11dda54905d54),
            (0xffe1ccf385ebc8a0, 0x1fe11dda54905d54, 0x1fe11dda54905d54),
            (0x7fefffffffffffff, 0x1fd9884533d43651, 0x1fd9884533d43652),
            (0xffefffffffffffff, 0x1fd9884533d43651, 0x1fd9884533d43652),
            (0x7ff0000000000000, 0x0000000000000000, 0x0000000000000000),
            (0xfff0000000000000, 0x0000000000000000, 0x0000000000000000),
            (0x7ff8000000000000, 0x7ff8000000000000, 0xfff8000000000000),
            (0xfff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000),
            (0x7ff0000000000001, 0x7ff8000000000000, 0xfff8000000000001),
            (0xfff0000000000001, 0x7ff8000000000000, 0x7ff8000000000001),
        )
        inputs, mathematical, scipy = np.array(cases, dtype=np.uint64).T.copy()
        matrix = inputs.view(np.float64).reshape(8, 8)
        references = (mathematical.view(np.float64).reshape(8, 8),
                      scipy.view(np.float64).reshape(8, 8))
        readonly = matrix.copy()
        readonly.flags.writeable = False
        for source in ("scipy.special.i0e A", "scipy.special.i0e numpy.positive A"):
            evaluate = jj.prepare(source)
            for values, wants in (
                (matrix, references), (readonly, references),
                (matrix.reshape(-1), tuple(want.reshape(-1) for want in references)),
                (matrix.reshape(-1)[::-3], tuple(want.reshape(-1)[::-3] for want in references)),
                (matrix.T, tuple(want.T for want in references)),
                (matrix[:, ::-2], tuple(want[:, ::-2] for want in references)),
                (matrix[:0], tuple(want[:0] for want in references)),
                (matrix[:, :0], tuple(want[:, :0] for want in references)),
                (np.empty((0,), dtype=np.float64), (np.empty((0,)), np.empty((0,)))),
                (matrix[0, 0:1].reshape(()), tuple(want[0, 0:1].reshape(()) for want in references)),
                (matrix[3, 0:1].reshape(()), tuple(want[3, 0:1].reshape(()) for want in references)),
            ):
                with self.subTest(source=source, shape=values.shape, strides=values.strides):
                    before = values.view(np.uint64).copy()
                    actual = evaluate(A=values)
                    self.assertEqual(actual.shape, values.shape)
                    self.assertEqual(actual.dtype, np.dtype(np.float64))
                    self.assertTrue(actual.flags.owndata)
                    self.assertFalse(np.shares_memory(actual, values))
                    zeros = values == 0.
                    np.testing.assert_array_equal(actual[zeros].view(np.uint64), np.full(np.count_nonzero(zeros), 0x3ff0000000000000, dtype=np.uint64))
                    for want, steps in zip(wants, (8, 8), strict=True):
                        self.check_float_values(actual, want, steps)
                        finite = np.isfinite(want)
                        nonzero = finite & (want != 0.)
                        self.assertTrue(np.all(np.abs(actual[nonzero] / want[nonzero] - 1.) <= 2e-15))
                        np.testing.assert_array_equal(actual[finite] == 0., want[finite] == 0.)
                        np.testing.assert_array_equal(np.signbit(actual[finite]), np.signbit(want[finite]))
                    nan_bits = actual.view(np.uint64)[np.isnan(actual)]
                    self.assertTrue(np.all((nan_bits & np.uint64(0x0008000000000000)) != 0))
                    np.testing.assert_array_equal(values.view(np.uint64), before)
            actual = evaluate(A=matrix)
            actual[0, 0] = 42.0
            np.testing.assert_array_equal(matrix.view(np.uint64), inputs.reshape(8, 8))
            self.check_float_values(evaluate(A=matrix), references[0], 8)
            for values in (matrix.reshape(2, 4, 8), np.empty((2, 0, 3), dtype=np.float64)):
                with self.assertRaisesRegex(ValueError, "rank zero, one or two"):
                    evaluate(A=values)
            for values in (np.array([1], dtype=np.int64), np.array([1], dtype=np.float32),
                           np.array([True], dtype=np.bool_)):
                with self.assertRaises(TypeError):
                    evaluate(A=values)
        for source in ("A scipy.special.i0e B", "scipy.special.i0e axis 0 A"):
            with self.assertRaises(ValueError):
                jj.prepare(source)

    @requires_scipy
    def test_prepared_i0e_reference(self):
        from scipy import special
        self.check_prepared_unary("scipy.special.i0e", special.i0e, 8)

    def test_prepared_i0(self):
        # Frozen unscaled-I0 oracle: independent math, NumPy 2.5.5, SciPy 1.18.0.
        cases = (
            (0x0000000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x8000000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x0000000000000001, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x8000000000000001, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x000fffffffffffff, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x800fffffffffffff, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x0010000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x8010000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x3ca0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000),
            (0xbca0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000),
            (0x3d9c0bc0ff61fd8c, 0x3ff0000000000000, 0x3feffffffffffff9, 0x3feffffffffffffd),
            (0xbd9c0bc0ff61fd8c, 0x3ff0000000000000, 0x3feffffffffffff9, 0x3feffffffffffffd),
            (0x3fe0000000000000, 0x3ff104072392c800, 0x3ff104072392c7ff, 0x3ff104072392c800),
            (0xbfe0000000000000, 0x3ff104072392c800, 0x3ff104072392c7ff, 0x3ff104072392c800),
            (0x3ff0000000000000, 0x3ff441ce4b386c2d, 0x3ff441ce4b386c2c, 0x3ff441ce4b386c2c),
            (0xbff0000000000000, 0x3ff441ce4b386c2d, 0x3ff441ce4b386c2c, 0x3ff441ce4b386c2c),
            (0x4000000000000000, 0x40023c97380fce32, 0x40023c97380fce31, 0x40023c97380fce31),
            (0xc000000000000000, 0x40023c97380fce32, 0x40023c97380fce31, 0x40023c97380fce31),
            (0x4010000000000000, 0x40269a95839cbd73, 0x40269a95839cbd73, 0x40269a95839cbd73),
            (0xc010000000000000, 0x40269a95839cbd73, 0x40269a95839cbd73, 0x40269a95839cbd73),
            (0x401fffffffffffff, 0x407ab9069e3504f4, 0x407ab9069e3504f2, 0x407ab9069e3504f5),
            (0xc01fffffffffffff, 0x407ab9069e3504f4, 0x407ab9069e3504f2, 0x407ab9069e3504f5),
            (0x4020000000000000, 0x407ab9069e3504fa, 0x407ab9069e3504f9, 0x407ab9069e3504f9),
            (0xc020000000000000, 0x407ab9069e3504fa, 0x407ab9069e3504f9, 0x407ab9069e3504f9),
            (0x4020000000000001, 0x407ab9069e350506, 0x407ab9069e350506, 0x407ab9069e350506),
            (0xc020000000000001, 0x407ab9069e350506, 0x407ab9069e350506, 0x407ab9069e350506),
            (0x4024000000000000, 0x40a5ff6ee9ed23e4, 0x40a5ff6ee9ed23e3, 0x40a5ff6ee9ed23e3),
            (0xc024000000000000, 0x40a5ff6ee9ed23e4, 0x40a5ff6ee9ed23e3, 0x40a5ff6ee9ed23e3),
            (0x4030000000000000, 0x412b440c74b1f1aa, 0x412b440c74b1f1aa, 0x412b440c74b1f1aa),
            (0xc030000000000000, 0x412b440c74b1f1aa, 0x412b440c74b1f1aa, 0x412b440c74b1f1aa),
            (0x4040000000000000, 0x429456f06ea29b7e, 0x429456f06ea29b7d, 0x429456f06ea29b7d),
            (0xc040000000000000, 0x429456f06ea29b7e, 0x429456f06ea29b7d, 0x429456f06ea29b7d),
            (0x40862e42fefa39ef, 0x7f8eac3e9574aff4, 0x7f8eac3e9574aff3, 0x7f8eac3e9574aff3),
            (0xc0862e42fefa39ef, 0x7f8eac3e9574aff4, 0x7f8eac3e9574aff3, 0x7f8eac3e9574aff3),
            (0x4086300000000000, 0x7f930e3f9d367a0d, 0x7ff0000000000000, 0x7ff0000000000000),
            (0xc086300000000000, 0x7f930e3f9d367a0d, 0x7ff0000000000000, 0x7ff0000000000000),
            (0x40862e42fefa39f0, 0x7f8eac3e9574b3c9, 0x7ff0000000000000, 0x7ff0000000000000),
            (0xc0862e42fefa39f0, 0x7f8eac3e9574b3c9, 0x7ff0000000000000, 0x7ff0000000000000),
            (0x40864fe5304e83e4, 0x7feffffffffffd74, 0x7ff0000000000000, 0x7ff0000000000000),
            (0xc0864fe5304e83e4, 0x7feffffffffffd74, 0x7ff0000000000000, 0x7ff0000000000000),
            (0x40864fe5304e83e5, 0x7ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000),
            (0xc0864fe5304e83e5, 0x7ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000),
            (0x408f400000000000, 0x7ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000),
            (0xc08f400000000000, 0x7ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000),
            (0x54b249ad2594c37d, 0x7ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000),
            (0xd4b249ad2594c37d, 0x7ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000),
            (0x7fefffffffffffff, 0x7ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000),
            (0xffefffffffffffff, 0x7ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000),
            (0x7ff0000000000000, 0x7ff0000000000000, 0x7ff8000000000000, 0x7ff8000000000000),
            (0xfff0000000000000, 0x7ff0000000000000, 0x7ff8000000000000, 0x7ff8000000000000),
            (0x7ff0000000000001, 0x7ff8000000000000, 0x7ff8000000000001, 0x7ff8000000000001),
        )
        matrix, math_ref, numpy_ref, scipy_ref = (
            column.copy().view(np.float64).reshape(3, 17) for column in np.array(cases, dtype=np.uint64).T
        )
        matrix.flags.writeable = False
        for source in ("numpy.i0 A", "scipy.special.i0 A", "numpy.i0 numpy.positive A", "scipy.special.i0 numpy.positive A"):
            evaluate = jj.prepare(source)
            for index in (np.s_[:], np.s_[0], np.s_[::-1, ::-2], np.s_[:0], np.s_[:, :0], np.s_[0, :0]):
                values = matrix[index]
                with self.subTest(source=source, shape=values.shape, strides=values.strides):
                    actual = evaluate(A=values)
                    self.assertEqual(actual.shape, values.shape)
                    self.assertEqual(actual.dtype, np.dtype(np.float64))
                    self.assertTrue(actual.flags.owndata)
                    self.assertFalse(np.shares_memory(actual, values))
                    self.check_float_values(actual, numpy_ref[index], 8)
                    self.check_float_values(actual, scipy_ref[index], 8)
                    finite = np.isfinite(numpy_ref[index])
                    self.check_float_values(actual[finite], math_ref[index][finite], 8)
                    np.testing.assert_array_equal(actual[values == 0.], 1.)
        for source in ("A numpy.i0 B", "numpy.i0 axis 0 A", "A scipy.special.i0 B", "scipy.special.i0 axis 0 A"):
            with self.assertRaises(ValueError):
                jj.prepare(source)

    def test_prepared_i1(self):
        # Input and output bits from SciPy 1.18.0.
        cases = (
            (0x0000000000000000, 0x0000000000000000),
            (0x8000000000000000, 0x0000000000000000),
            (0x0000000000000001, 0x0000000000000001),
            (0x8000000000000001, 0x8000000000000001),
            (0x0000000000000003, 0x0000000000000002),
            (0x0000000000000005, 0x0000000000000003),
            (0x001fffffffffffff, 0x0010000000000000),
            (0x0020000000000000, 0x0010000000000001),
            (0x401d54f1efe3cb77, 0x406aa97e6f59db01),
            (0x401fa86000000000, 0x40770d7966fe85de),
            (0x4020000000000000, 0x4078fdf85e466079),
            (0x4020000000000038, 0x4078fdf85e466312),
            (0x40862e42fefa39ee, 0x7f8ea6b608fac639),
            (0x40862e42fefa39ef, 0x7f8ea6b608faca0d),
            (0x40862e42fefa39f0, 0x7ff0000000000000),
            (0x4086300000000000, 0x7ff0000000000000),
            (0x40864fe69ff9fec7, 0x7ff0000000000000),
            (0x40864fe69ff9fec8, 0x7ff0000000000000),
            (0x40864fe69ff9fec9, 0x7ff0000000000000),
            (0x4086500000000000, 0x7ff0000000000000),
            (0x7fefffffffffffff, 0x7ff0000000000000),
            (0xffefffffffffffff, 0xfff0000000000000),
            (0x7ff0000000000000, 0x7ff8000000000000),
            (0xfff0000000000000, 0xfff8000000000000),
            (0x7ff800000000002a, 0x7ff800000000002a),
            (0x8000000000000003, 0x8000000000000002),
            (0xc020000000000000, 0xc078fdf85e466079),
            (0xc086300000000000, 0xfff0000000000000),
            (0xc0862e42fefa39ef, 0xff8ea6b608faca0d),
            (0x7ff0000000000001, 0x7ff8000000000001),
        )
        matrix, scipy_ref = (
            column.copy().view(np.float64).reshape(5, 6) for column in np.array(cases, dtype=np.uint64).T
        )
        matrix.flags.writeable = False
        for source in ("scipy.special.i1 A", "scipy.special.i1 numpy.positive A"):
            evaluate = jj.prepare(source)
            for index in (np.s_[:], np.s_[0], np.s_[::-1, ::-2], np.s_[:0], np.s_[:, :0], np.s_[0, :0]):
                values = matrix[index]
                with self.subTest(source=source, shape=values.shape, strides=values.strides):
                    actual = evaluate(A=values)
                    self.assertEqual(actual.shape, values.shape)
                    self.assertEqual(actual.dtype, np.dtype(np.float64))
                    self.assertTrue(actual.flags.owndata)
                    self.assertFalse(np.shares_memory(actual, values))
                    self.check_float_values(actual, scipy_ref[index], 8)
                    expected = scipy_ref[index]
                    finite = np.isfinite(expected)
                    difference = np.abs(actual[finite] - expected[finite])
                    self.assertTrue(np.all(difference <= 2.e-15 * np.abs(expected[finite]) + np.finfo(np.float64).smallest_subnormal))
                    zeros = expected == 0.
                    np.testing.assert_array_equal(np.signbit(actual[zeros]), np.signbit(expected[zeros]))
        for source in ("A scipy.special.i1 B", "scipy.special.i1 axis 0 A"):
            with self.assertRaises(ValueError):
                jj.prepare(source)

    @requires_scipy
    def test_prepared_i1_reference(self):
        from scipy import special
        self.check_prepared_unary("scipy.special.i1", special.i1, 8)

    def test_prepared_logit(self):
        # Exact-input mathematics rounded at 1280/1600 bits; pinned SciPy 1.18.0.
        # Frozen references require neither SciPy nor mpmath at evaluation time.
        cases = (
            (0x0000000000000000, 0xfff0000000000000, 0xfff0000000000000),
            (0x0000000000000001, 0xc0874385446d71c3, 0xc0874385446d71c3),
            (0x0000000000000002, 0xc0873df9b3adb335, 0xc0873df9b3adb335),
            (0x0000000000000003, 0xc0873abb4f301b42, 0xc0873abb4f301b42),
            (0x0000000000000007, 0xc08733f40b165896, 0xc08733f40b165896),
            (0x00000000000000ff, 0xc0871730c27229fc, 0xc0871730c27229fc),
            (0x000fffffffffffff, 0xc086232bdd7abcd2, 0xc086232bdd7abcd2),
            (0x0010000000000000, 0xc086232bdd7abcd2, 0xc086232bdd7abcd2),
            (0x0010000000000001, 0xc086232bdd7abcd2, 0xc086232bdd7abcd2),
            (0x0170000000000000, 0xc085a92d6d005c94, 0xc085a92d6d005c94),
            (0x39b0000000000000, 0xc051542457337d43, 0xc051542457337d43),
            (0x3c984212fdc05350, 0xc04281c3bba3c6e6, 0xc04281c3bba3c6e6),
            (0x3ca0000000000000, 0xc0425e4f7b2737fa, 0xc0425e4f7b2737fa),
            (0x3cb0000000000000, 0xc04205966f2b4f12, 0xc04205966f2b4f12),
            (0x3f235e6a445f3000, 0xc021a3ae72573147, 0xc021a3ae72573147),
            (0x3f334d545f6e0000, 0xc020427b715c1f3c, 0xc020427b715c1f3c),
            (0x3f3c618747102800, 0xc01efa1051405e4b, 0xc01efa1051405e4b),
            (0x3f4235dd3a2b0400, 0xc01dfa87c734b167, 0xc01dfa87c734b167),
            (0x3f44d04ab3f6d400, 0xc01d71a07ddd6527, 0xc01d71a07ddd6527),
            (0x3f44fc29643cec00, 0xc01d69399fc69acc, 0xc01d69399fc69acb),
            (0x3f4703393ae2b400, 0xc01d0ab6fa349e4b, 0xc01d0ab6fa349e4b),
            (0x3f4a4d41f91b5c00, 0xc01c81cf6b178fc7, 0xc01c81cf6b178fc7),
            (0x3f4cb0a4111aec00, 0xc01c28bce19a63c6, 0xc01c28bce19a63c6),
            (0x3f50000000000000, 0xc01bb8d39eb37215, 0xc01bb8d39eb37215),
            (0x3f53c8649e0a0600, 0xc01adf45efa7450f, 0xc01adf45efa7450f),
            (0x3f53d6ad03c02400, 0xc01adc62c6280812, 0xc01adc62c6280812),
            (0x3fbf13285fc44c90, 0xbfffab7f4683dbb1, 0xbfffab7f4683dbb0),
            (0x3fc0000000000000, 0xbfff2272ae325a57, 0xbfff2272ae325a58),
            (0x3fcfffffffffffff, 0xbff193ea7aad030b, 0xbff193ea7aad030b),
            (0x3fd0000000000000, 0xbff193ea7aad030b, 0xbff193ea7aad030b),
            (0x3fd0000000000001, 0xbff193ea7aad0309, 0xbff193ea7aad0309),
            (0x3fd33333333332b9, 0xbfeb1d10670aafbc, 0xbfeb1d10670aafbe),
            (0x3fd3333333333332, 0xbfeb1d10670aae9c, 0xbfeb1d10670aae9c),
            (0x3fd3333333333333, 0xbfeb1d10670aae9a, 0xbfeb1d10670aae9a),
            (0x3fd3333333333334, 0xbfeb1d10670aae98, 0xbfeb1d10670aae98),
            (0x3fdffff800000001, 0xbedffffffffcaaab, 0xbedffffffffcaaab),
            (0x3fdfffffffffffff, 0xbcb0000000000000, 0xbcb0000000000000),
            (0x3fe0000000000000, 0x0000000000000000, 0x0000000000000000),
            (0x3fe0000000000001, 0x3cc0000000000000, 0x3cc0000000000000),
            (0x3fe4cccccccccccc, 0x3fe3cf2b50617c92, 0x3fe3cf2b50617c92),
            (0x3fe4cccccccccccd, 0x3fe3cf2b50617c96, 0x3fe3cf2b50617c96),
            (0x3fe4ccccccccccce, 0x3fe3cf2b50617c9b, 0x3fe3cf2b50617c9b),
            (0x3fe7ffffffffffff, 0x3ff193ea7aad0308, 0x3ff193ea7aad0308),
            (0x3fe8000000000000, 0x3ff193ea7aad030b, 0x3ff193ea7aad030b),
            (0x3fe8000000000001, 0x3ff193ea7aad030d, 0x3ff193ea7aad030d),
            (0x3fec000000000000, 0x3fff2272ae325a57, 0x3fff2272ae325a57),
            (0x3feff80000000000, 0x401bb8d39eb37215, 0x401bb8d39eb37215),
            (0x3fefffffffffe000, 0x403bb9d3beb8c76b, 0x403bb9d3beb8c76b),
            (0x3feffffffffffffe, 0x404205966f2b4f12, 0x404205966f2b4f12),
            (0x3fefffffffffffff, 0x40425e4f7b2737fa, 0x40425e4f7b2737fa),
            (0x3ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000),
            (0x3ff0000000000001, 0x7ff8000000000000, 0x7ff8000000000000),
            (0x7fefffffffffffff, 0x7ff8000000000000, 0x7ff8000000000000),
            (0x7ff0000000000000, 0x7ff8000000000000, 0x7ff8000000000000),
            (0x7ff0000000000001, 0x7ff8000000000000, 0x7ff8000000000001),
            (0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000),
            (0x7ff8000000000123, 0x7ff8000000000000, 0x7ff8000000000123),
            (0x8000000000000000, 0xfff0000000000000, 0xfff0000000000000),
            (0x8000000000000001, 0x7ff8000000000000, 0x7ff8000000000000),
            (0xbff0000000000000, 0x7ff8000000000000, 0x7ff8000000000000),
            (0xffefffffffffffff, 0x7ff8000000000000, 0x7ff8000000000000),
            (0xfff0000000000000, 0x7ff8000000000000, 0x7ff8000000000000),
            (0xfff0000000000001, 0x7ff8000000000000, 0xfff8000000000001),
            (0xfff8000000000000, 0x7ff8000000000000, 0xfff8000000000000),
        )
        inputs, mathematical, scipy = np.array(cases, dtype=np.uint64).T.copy()
        matrix = inputs.view(np.float64).reshape(8, 8)
        references = (mathematical.view(np.float64).reshape(8, 8),
                      scipy.view(np.float64).reshape(8, 8))
        readonly = matrix.copy()
        readonly.flags.writeable = False
        for source in ("scipy.special.logit A", "scipy.special.logit numpy.positive A"):
            evaluate = jj.prepare(source)
            for values, wants in (
                (matrix, references), (readonly, references),
                (matrix.T, tuple(want.T for want in references)),
                (matrix[:, ::-2], tuple(want[:, ::-2] for want in references)),
                (matrix[:0], tuple(want[:0] for want in references)),
                (matrix[:, :0], tuple(want[:, :0] for want in references)),
                (np.empty((0,), dtype=np.float64), (np.empty((0,)), np.empty((0,)))),
                (matrix[0, 0:1].reshape(()), tuple(want[0, 0:1].reshape(()) for want in references)),
            ):
                with self.subTest(source=source, shape=values.shape, strides=values.strides):
                    before = values.view(np.uint64).copy()
                    actual = evaluate(A=values)
                    self.assertEqual(actual.shape, values.shape)
                    self.assertEqual(actual.dtype, np.dtype(np.float64))
                    self.assertTrue(actual.flags.owndata)
                    self.assertFalse(np.shares_memory(actual, values))
                    for want, steps in zip(wants, (3, 4), strict=True):
                        self.check_float_values(actual, want, steps)
                        finite = np.isfinite(want)
                        np.testing.assert_array_equal(actual[finite] == 0., want[finite] == 0.)
                        np.testing.assert_array_equal(np.signbit(actual[finite]), np.signbit(want[finite]))
                    nan_bits = actual.view(np.uint64)[np.isnan(actual)]
                    self.assertTrue(np.all((nan_bits & np.uint64(0x0008000000000000)) != 0))
                    np.testing.assert_array_equal(values.view(np.uint64), before)
            actual = evaluate(A=matrix)
            actual[0, 0] = 42.0
            np.testing.assert_array_equal(matrix.view(np.uint64), inputs.reshape(8, 8))
            self.check_float_values(evaluate(A=matrix), references[0], 3)
            for values in (matrix.reshape(2, 4, 8), np.empty((2, 0, 3), dtype=np.float64)):
                with self.assertRaisesRegex(ValueError, "rank zero, one or two"):
                    evaluate(A=values)
            for values in (np.array([1], dtype=np.int64), np.array([1], dtype=np.float32),
                           np.array([True], dtype=np.bool_)):
                with self.assertRaises(TypeError):
                    evaluate(A=values)
        for source in ("A scipy.special.logit B", "scipy.special.logit axis 0 A"):
            with self.assertRaises(ValueError):
                jj.prepare(source)

    @requires_scipy
    def test_prepared_logit_reference(self):
        from scipy import special
        self.check_prepared_unary("scipy.special.logit", special.logit, 4)
        # Center and both algorithm boundaries, with immediate Float64 neighbors.
        centers = np.array([0.3, 0.5, 0.65, 1.0])
        values = np.concatenate((np.nextafter(centers, -np.inf), centers,
                                 np.nextafter(centers, np.inf),
                                 np.array([np.nextafter(0., 1.), np.finfo(np.float64).tiny])))
        with np.errstate(all="ignore"):
            expected = special.logit(values)
        self.check_float_values(jj.prepare("scipy.special.logit A")(A=values), expected, 4)

    def test_prepared_softplus(self):
        # Rounded mathematics from exact binary64 inputs at 100/200-dp mpmath.
        # Special results pin zero signs and classifications; no SciPy import.
        cases = (
            (0x0000000000000000, 0x3fe62e42fefa39ef),
            (0x8000000000000000, 0x3fe62e42fefa39ef),
            (0x0000000000000001, 0x3fe62e42fefa39ef),
            (0x8000000000000001, 0x3fe62e42fefa39ef),
            (0x0010000000000000, 0x3fe62e42fefa39ef),
            (0x8010000000000000, 0x3fe62e42fefa39ef),
            (0x7fefffffffffffff, 0x7fefffffffffffff),
            (0xffefffffffffffff, 0x0000000000000000),
            (0x7ff0000000000000, 0x7ff0000000000000),
            (0xfff0000000000000, 0x0000000000000000),
            (0x7ff8000000000000, 0x7ff8000000000000),
            (0x7ff8000000000001, 0x7ff8000000000000),
            (0xfff8000000000001, 0x7ff8000000000000),
            (0x7ff0000000000001, 0x7ff8000000000000),
            (0xfff0000000000001, 0x7ff8000000000000),
            (0xbff0000000000000, 0x3fd40c7abfbec124),
            (0x3ff0000000000000, 0x3ff5031eafefb049),
            (0xc000000000000000, 0x3fc03f2d54301d49),
            (0x4000000000000000, 0x400103f2d54301d5),
            (0xbfc0000000000000, 0x3fe43e4055056374),
            (0x3fc0000000000000, 0x3fe83e4055056374),
            (0xbe45798ee2308c3a, 0x3fe62e42fc4b0813),
            (0x3e45798ee2308c3a, 0x3fe62e4301a96bcc),
            (0xc085e00000000000, 0x00d14f2b0fb9307f),
            (0x4085e00000000000, 0x4085e00000000000),
            (0xc086300000000000, 0x00033802fd28b3c3),
            (0x4086300000000000, 0x4086300000000000),
            (0xc087400000000000, 0x0000000000000002),
            (0x4087400000000000, 0x4087400000000000),
            (0xc087480000000000, 0x0000000000000001),
            (0x4087480000000000, 0x4087480000000000),
            (0xc087500000000000, 0x0000000000000000),
        )
        inputs, outputs = np.array(cases, dtype=np.uint64).T.copy()
        matrix = inputs.view(np.float64).reshape(4, 8)
        expected = outputs.view(np.float64).reshape(4, 8)
        for source in ("scipy.special.softplus A", "scipy.special.softplus numpy.positive A"):
            evaluate = jj.prepare(source)
            for values, want in (
                (matrix, expected), (matrix.T, expected.T),
                (matrix[:, ::-2], expected[:, ::-2]),
                (matrix[:0], expected[:0]), (matrix[:, :0], expected[:, :0]),
                (np.empty((0,), dtype=np.float64), np.empty((0,), dtype=np.float64)),
                (matrix[0, 0:1].reshape(()), expected[0, 0:1].reshape(())),
            ):
                with self.subTest(source=source, shape=values.shape, strides=values.strides):
                    before = values.view(np.uint64).copy()
                    actual = evaluate(A=values)
                    self.assertEqual(actual.shape, want.shape)
                    self.assertEqual(actual.dtype, np.dtype(np.float64))
                    self.assertTrue(actual.flags.owndata)
                    self.assertFalse(np.shares_memory(actual, values))
                    np.testing.assert_array_equal(actual == 0., want == 0.)
                    self.check_float_values(actual, want, 2)
                    np.testing.assert_array_equal(values.view(np.uint64), before)
            for values in (matrix.reshape(2, 2, 8), np.empty((2, 0, 3), dtype=np.float64)):
                with self.assertRaisesRegex(ValueError, "rank zero, one or two"):
                    evaluate(A=values)
            for values in (np.array([1], dtype=np.int64), np.array([1], dtype=np.float32)):
                with self.assertRaises(TypeError):
                    evaluate(A=values)
        for source in ("A scipy.special.softplus B", "scipy.special.softplus axis 0 A"):
            with self.assertRaises(ValueError):
                jj.prepare(source)

    @requires_scipy
    def test_prepared_softplus_reference(self):
        from scipy import special
        self.check_prepared_unary("scipy.special.softplus", special.softplus, 2)

    def test_prepared_exprel(self):
        # Frozen SciPy 1.18.0 special lanes; this test needs no SciPy import.
        cases = (
            (0x0000000000000000, 0x3ff0000000000000),
            (0x8000000000000000, 0x3ff0000000000000),
            (0x0000000000000001, 0x3ff0000000000000),
            (0x8000000000000001, 0x3ff0000000000000),
            (0x0010000000000000, 0x3ff0000000000000),
            (0x8010000000000000, 0x3ff0000000000000),
            (0x3a00000000000000, 0x3ff0000000000000),
            (0xba00000000000000, 0x3ff0000000000000),
            (0x3cafffffffffffff, 0x3ff0000000000000),
            (0xbcafffffffffffff, 0x3ff0000000000000),
            (0xfff0000000000000, 0x0000000000000000),
            (0x7ff0000000000000, 0x7ff0000000000000),
            (0x7ff8000000000000, 0x7ff8000000000000),
            (0x7ff8000000000001, 0x7ff8000000000001),
            (0xfff8000000000001, 0xfff8000000000001),
            (0x40862e42fefa39f0, 0x7ff0000000000000),
        )
        inputs, outputs = np.array(cases, dtype=np.uint64).T.copy()
        matrix = inputs.view(np.float64).reshape(4, 4)
        expected = outputs.view(np.float64).reshape(4, 4)
        for source in ("scipy.special.exprel A", "scipy.special.exprel numpy.positive A"):
            evaluate = jj.prepare(source)
            for values, want in (
                (matrix, expected), (matrix.T, expected.T),
                (matrix[:, ::-2], expected[:, ::-2]),
                (matrix[:0], expected[:0]), (matrix[:, :0], expected[:, :0]),
                (np.empty((0,), dtype=np.float64), np.empty((0,), dtype=np.float64)),
                (matrix[0, 0:1].reshape(()), expected[0, 0:1].reshape(())),
            ):
                with self.subTest(source=source, shape=values.shape, strides=values.strides):
                    actual = evaluate(A=values)
                    self.assertEqual(actual.shape, want.shape)
                    self.assertEqual(actual.dtype, np.dtype(np.float64))
                    self.assertTrue(actual.flags.owndata)
                    self.assertFalse(np.shares_memory(actual, values))
                    np.testing.assert_array_equal(actual.view(np.uint64), want.view(np.uint64))
            for values in (np.array([1], dtype=np.int64), np.array([1], dtype=np.float32)):
                with self.assertRaises(TypeError):
                    evaluate(A=values)
        for source in ("A scipy.special.exprel B", "scipy.special.exprel axis 0 A"):
            with self.assertRaises(ValueError):
                jj.prepare(source)

    @requires_scipy
    def test_prepared_exprel_reference(self):
        from scipy import special
        self.check_prepared_unary("scipy.special.exprel", special.exprel, 2)
        # The two finite neighbors at/below log(DBL_MAX) must not overflow.
        values = np.array([
            0x40862e42fefa39ee, 0x40862e42fefa39ef, 0x40862e42fefa39f0,
            0x3cb0000000000000, 0xbcb0000000000000,
            0x3cb0000000000001, 0xbcb0000000000001,
        ], dtype=np.uint64).view(np.float64)
        with np.errstate(all="ignore"):
            expected = special.exprel(values)
        self.check_float_values(jj.prepare("scipy.special.exprel A")(A=values), expected, 2)

    @requires_scipy
    def test_prepared_entropy_dyads(self):
        from scipy import special
        matrix = np.array([[0., 1., 2.], [-1., -0., 4.]], dtype=np.float64)
        vector = np.array([1., 2., -1., np.nan], dtype=np.float64)
        snan = np.frombuffer((0xFFF0000000012345).to_bytes(8, "little"), dtype=np.float64)[0]
        scalar_x = np.array(1.0, dtype=np.float64)
        scalar_y = np.array(2.0, dtype=np.float64)
        empty = np.empty((2, 0), dtype=np.float64)
        row = np.array([1., 2., -1.], dtype=np.float64)
        for name in ("rel_entr", "xlogy", "xlog1py"):
            # glibc log1p(2) and the SciPy wheel differ by one ULP.
            max_ulp = 1 if name == "xlog1py" else 0
            reference = getattr(special, name)
            evaluate = jj.prepare(f"A scipy.special.{name} B")
            with self.subTest(name=name, case="scalar pair"), np.errstate(all="ignore"):
                expected = reference(scalar_x, scalar_y)
                observed = evaluate(A=scalar_x, B=scalar_y)
                self.assertEqual(observed.shape, ())
                self.assertTrue(observed.flags.owndata)
                self.check_float_values(observed, expected, max_ulp)
            with self.subTest(name=name, case="scalar broadcast"), np.errstate(all="ignore"):
                expected = reference(scalar_x, vector)
                observed = evaluate(A=scalar_x, B=vector)
                self.assertEqual(observed.shape, expected.shape)
                self.assertTrue(observed.flags.owndata)
                self.check_float_values(observed, expected, max_ulp)
            with self.subTest(name=name, case="matrix"), np.errstate(all="ignore"):
                expected = reference(matrix, row)
                observed = evaluate(A=matrix, B=row)
                self.assertEqual(observed.shape, expected.shape)
                self.assertTrue(observed.flags.owndata)
                self.check_float_values(observed, expected, max_ulp)
            with self.subTest(name=name, case="empty"), np.errstate(all="ignore"):
                expected = reference(empty, matrix[:, :1])
                observed = evaluate(A=empty, B=matrix[:, :1])
                self.assertEqual(observed.shape, expected.shape)
                self.assertTrue(observed.flags.owndata)
                self.check_float_values(observed, expected, max_ulp)
            with self.subTest(name=name, case="negative zero"), np.errstate(all="ignore"):
                expected = reference(np.array(-0.0), np.array(1.0))
                observed = evaluate(A=np.array(-0.0), B=np.array(1.0))
                self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(name="rel_entr", case="rel_entr inf"), np.errstate(all="ignore"):
            expected = special.rel_entr(0.0, -1.0)
            observed = jj.prepare("A scipy.special.rel_entr B")(A=np.array(0.0), B=np.array(-1.0))
            self.assertEqual(observed, expected)
        with self.subTest(name="xlogy", case="xlogy snan"), np.errstate(all="ignore"):
            expected = special.xlogy(0.0, snan)
            observed = jj.prepare("A scipy.special.xlogy B")(A=np.array(0.0), B=np.array(snan))
            self.assertTrue(math.isnan(observed) and math.isnan(expected))
        for source in ("scipy.special.rel_entr A", "scipy.special.xlogy A"):
            with self.subTest(source=source), self.assertRaises(ValueError):
                jj.prepare(source)

    def test_prepared_numpy_maximum(self):
        evaluate = jj.prepare("A numpy.maximum B")
        pos_zero = np.frombuffer((0x0).to_bytes(8, "little"), dtype=np.float64)[0]
        neg_zero = np.frombuffer((0x8000000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        quiet_nan = np.frombuffer((0x7FF8000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        snan = np.frombuffer((0xFFF0000000012345).to_bytes(8, "little"), dtype=np.float64)[0]
        for left, right, expected, label in (
            (pos_zero, neg_zero, pos_zero, "+0 -0"),
            (neg_zero, pos_zero, pos_zero, "-0 +0"),
            (neg_zero, neg_zero, neg_zero, "-0 -0"),
            (pos_zero, pos_zero, pos_zero, "+0 +0"),
        ):
            with self.subTest(case="zero pair", label=label):
                observed = evaluate(A=np.array(left), B=np.array(right))
                self.assertEqual(observed.shape, ())
                self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="finite values"):
            a = np.array([2.0, -1.0, 0.5], dtype=np.float64)
            b = np.array([1.0, -2.0, 0.5], dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=a, B=b), np.maximum(a, b))
        with self.subTest(case="infinities"):
            finite = np.array(1.0, dtype=np.float64)
            pos_inf = np.array(np.inf, dtype=np.float64)
            neg_inf = np.array(-np.inf, dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=pos_inf, B=finite), np.maximum(pos_inf, finite))
            np.testing.assert_array_equal(evaluate(A=finite, B=neg_inf), np.maximum(finite, neg_inf))
        with self.subTest(case="nan left"), np.errstate(all="ignore"):
            expected = np.maximum(np.array(quiet_nan), np.array(1.0))
            observed = evaluate(A=np.array(quiet_nan), B=np.array(1.0))
            self.assertTrue(math.isnan(observed) and math.isnan(expected))
        with self.subTest(case="nan right"), np.errstate(all="ignore"):
            expected = np.maximum(np.array(1.0), np.array(snan))
            observed = evaluate(A=np.array(1.0), B=np.array(snan))
            self.assertTrue(math.isnan(observed) and math.isnan(expected))
        with self.subTest(case="broadcast"):
            left = np.array([[1.0], [3.0]], dtype=np.float64)
            right = np.array([2.0, 0.0], dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=left, B=right), np.maximum(left, right))
        with self.subTest(case="empty"):
            empty = np.empty((0,), dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=empty, B=empty), np.maximum(empty, empty))
        with self.subTest(case="one argument"), self.assertRaises(ValueError):
            jj.prepare("numpy.maximum A")
        with self.subTest(case="shape mismatch"), self.assertRaisesRegex(ValueError, "broadcast shape mismatch"):
            jj.prepare("A numpy.maximum B")(A=np.ones(2), B=np.ones(3))

    def test_prepared_numpy_minimum(self):
        evaluate = jj.prepare("A numpy.minimum B")
        pos_zero = np.frombuffer((0x0).to_bytes(8, "little"), dtype=np.float64)[0]
        neg_zero = np.frombuffer((0x8000000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        quiet_nan = np.frombuffer((0x7FF8000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        snan = np.frombuffer((0xFFF0000000012345).to_bytes(8, "little"), dtype=np.float64)[0]
        for left, right, expected, label in (
            (pos_zero, neg_zero, neg_zero, "+0 -0"),
            (neg_zero, pos_zero, neg_zero, "-0 +0"),
            (neg_zero, neg_zero, neg_zero, "-0 -0"),
            (pos_zero, pos_zero, pos_zero, "+0 +0"),
        ):
            with self.subTest(case="zero pair", label=label):
                observed = evaluate(A=np.array(left), B=np.array(right))
                self.assertEqual(observed.shape, ())
                self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="finite values"):
            a = np.array([2.0, -1.0, 0.5], dtype=np.float64)
            b = np.array([1.0, -2.0, 0.5], dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=a, B=b), np.minimum(a, b))
        with self.subTest(case="infinities"):
            finite = np.array(1.0, dtype=np.float64)
            pos_inf = np.array(np.inf, dtype=np.float64)
            neg_inf = np.array(-np.inf, dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=neg_inf, B=finite), np.minimum(neg_inf, finite))
            np.testing.assert_array_equal(evaluate(A=finite, B=pos_inf), np.minimum(finite, pos_inf))
        with self.subTest(case="nan left"), np.errstate(all="ignore"):
            expected = np.minimum(np.array(quiet_nan), np.array(1.0))
            observed = evaluate(A=np.array(quiet_nan), B=np.array(1.0))
            self.assertTrue(math.isnan(observed) and math.isnan(expected))
        with self.subTest(case="nan right"), np.errstate(all="ignore"):
            expected = np.minimum(np.array(1.0), np.array(snan))
            observed = evaluate(A=np.array(1.0), B=np.array(snan))
            self.assertTrue(math.isnan(observed) and math.isnan(expected))
        with self.subTest(case="broadcast"):
            left = np.array([[1.0], [3.0]], dtype=np.float64)
            right = np.array([2.0, 0.0], dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=left, B=right), np.minimum(left, right))
        with self.subTest(case="empty"):
            empty = np.empty((0,), dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=empty, B=empty), np.minimum(empty, empty))
        with self.subTest(case="one argument"), self.assertRaises(ValueError):
            jj.prepare("numpy.minimum A")
        with self.subTest(case="shape mismatch"), self.assertRaisesRegex(ValueError, "broadcast shape mismatch"):
            jj.prepare("A numpy.minimum B")(A=np.ones(2), B=np.ones(3))

    def test_prepared_numpy_copysign(self):
        evaluate = jj.prepare("A numpy.copysign B")
        pos_zero = np.frombuffer((0x0).to_bytes(8, "little"), dtype=np.float64)[0]
        neg_zero = np.frombuffer((0x8000000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        quiet_nan = np.frombuffer((0x7FF8000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        payload_nan = np.frombuffer((0x7FF8000000000021).to_bytes(8, "little"), dtype=np.float64)[0]
        one = np.array(1.0, dtype=np.float64)
        neg_one = np.array(-1.0, dtype=np.float64)
        pos_inf = np.array(np.inf, dtype=np.float64)
        neg_inf = np.array(-np.inf, dtype=np.float64)
        for left, right, label in (
            (one, neg_zero, "1 -0"),
            (neg_zero, one, "-0 1"),
            (pos_zero, neg_zero, "+0 -0"),
            (neg_one, pos_zero, "-1 +0"),
            (pos_inf, neg_one, "+inf -1"),
            (one, neg_inf, "1 -inf"),
        ):
            with self.subTest(case="measured pair", label=label):
                expected = np.copysign(left, right)
                observed = evaluate(A=np.array(left), B=np.array(right))
                self.assertEqual(observed.shape, ())
                self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="quiet nan magnitude"), np.errstate(all="ignore"):
            expected = np.copysign(np.array(quiet_nan), one)
            observed = evaluate(A=np.array(quiet_nan), B=one)
            self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="nan payload"), np.errstate(all="ignore"):
            expected = np.copysign(np.array(payload_nan), neg_one)
            observed = evaluate(A=np.array(payload_nan), B=neg_one)
            self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="broadcast"):
            left = np.array([[1.0], [-2.0]], dtype=np.float64)
            right = np.array([neg_zero, 1.0], dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=left, B=right), np.copysign(left, right))
            for i, (observed, expected) in enumerate(
                zip(evaluate(A=left, B=right).ravel(), np.copysign(left, right).ravel())
            ):
                self.assertEqual(observed.hex(), expected.hex(), msg=f"broadcast element {i}")
        with self.subTest(case="empty"):
            empty = np.empty((0,), dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=empty, B=empty), np.copysign(empty, empty))
        with self.subTest(case="one argument"), self.assertRaises(ValueError):
            jj.prepare("numpy.copysign A")
        with self.subTest(case="shape mismatch"), self.assertRaisesRegex(ValueError, "broadcast shape mismatch"):
            jj.prepare("A numpy.copysign B")(A=np.ones(2), B=np.ones(3))

    def test_prepared_numpy_arctan2(self):
        evaluate = jj.prepare("A numpy.arctan2 B")
        pos_zero = np.frombuffer((0x0).to_bytes(8, "little"), dtype=np.float64)[0]
        neg_zero = np.frombuffer((0x8000000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        quiet_nan = np.frombuffer((0x7FF8000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        one = np.array(1.0, dtype=np.float64)
        neg_one = np.array(-1.0, dtype=np.float64)
        pos_inf = np.array(np.inf, dtype=np.float64)
        neg_inf = np.array(-np.inf, dtype=np.float64)
        for y, x, label in (
            (pos_zero, one, "+0 1"),
            (neg_zero, one, "-0 1"),
            (pos_zero, neg_one, "+0 -1"),
            (neg_zero, neg_one, "-0 -1"),
            (one, pos_zero, "1 +0"),
            (one, neg_zero, "1 -0"),
            (neg_one, pos_zero, "-1 +0"),
            (neg_one, neg_zero, "-1 -0"),
            (pos_inf, pos_inf, "+inf +inf"),
            (neg_inf, pos_inf, "-inf +inf"),
            (pos_inf, neg_inf, "+inf -inf"),
            (neg_inf, neg_inf, "-inf -inf"),
        ):
            with self.subTest(case="measured pair", label=label), np.errstate(all="ignore"):
                expected = np.arctan2(y, x)
                observed = evaluate(A=np.array(y), B=np.array(x))
                self.assertEqual(observed.shape, ())
                self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="quiet nan y"), np.errstate(all="ignore"):
            expected = np.arctan2(quiet_nan, one)
            observed = evaluate(A=np.array(quiet_nan), B=one)
            self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="quiet nan x"), np.errstate(all="ignore"):
            expected = np.arctan2(one, quiet_nan)
            observed = evaluate(A=one, B=np.array(quiet_nan))
            self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="broadcast"), np.errstate(all="ignore"):
            y = np.array([[1.0], [-1.0]], dtype=np.float64)
            x = np.array([1.0, pos_zero], dtype=np.float64)
            expected = np.arctan2(y, x)
            observed = evaluate(A=y, B=x)
            np.testing.assert_array_equal(observed, expected)
            for i, (act, exp) in enumerate(zip(observed.ravel(), expected.ravel())):
                self.assertEqual(act.hex(), exp.hex(), msg=f"broadcast element {i}")
        with self.subTest(case="empty"), np.errstate(all="ignore"):
            empty = np.empty((0,), dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=empty, B=empty), np.arctan2(empty, empty))
        with self.subTest(case="one argument"), self.assertRaises(ValueError):
            jj.prepare("numpy.arctan2 A")
        with self.subTest(case="shape mismatch"), self.assertRaisesRegex(ValueError, "broadcast shape mismatch"):
            jj.prepare("A numpy.arctan2 B")(A=np.ones(2), B=np.ones(3))

    def test_prepared_numpy_hypot(self):
        evaluate = jj.prepare("A numpy.hypot B")
        pos_zero = np.frombuffer((0x0).to_bytes(8, "little"), dtype=np.float64)[0]
        neg_zero = np.frombuffer((0x8000000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        quiet_nan = np.frombuffer((0x7FF8000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        one = np.array(1.0, dtype=np.float64)
        neg_one = np.array(-1.0, dtype=np.float64)
        three = np.array(3.0, dtype=np.float64)
        four = np.array(4.0, dtype=np.float64)
        five_bits = (0x4014000000000000).to_bytes(8, "little")
        five = np.frombuffer(five_bits, dtype=np.float64)[0]
        pos_inf = np.array(np.inf, dtype=np.float64)
        for left, right, label in (
            (three, four, "3 4"),
            (four, three, "4 3"),
            (pos_zero, pos_zero, "+0 +0"),
            (pos_zero, neg_zero, "+0 -0"),
            (neg_zero, pos_zero, "-0 +0"),
            (neg_zero, neg_zero, "-0 -0"),
            (one, neg_zero, "1 -0"),
            (neg_one, pos_zero, "-1 +0"),
            (pos_inf, pos_zero, "+inf 0"),
            (pos_inf, quiet_nan, "+inf nan"),
        ):
            with self.subTest(case="measured pair", label=label), np.errstate(all="ignore"):
                expected = np.hypot(left, right)
                observed = evaluate(A=np.array(left), B=np.array(right))
                self.assertEqual(observed.shape, ())
                self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="five bits"), np.errstate(all="ignore"):
            observed = evaluate(A=three, B=four)
            self.assertEqual(observed.item().hex(), five.item().hex())
        with self.subTest(case="quiet nan left"), np.errstate(all="ignore"):
            expected = np.hypot(quiet_nan, one)
            observed = evaluate(A=np.array(quiet_nan), B=one)
            self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="quiet nan right"), np.errstate(all="ignore"):
            expected = np.hypot(one, quiet_nan)
            observed = evaluate(A=one, B=np.array(quiet_nan))
            self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="broadcast"), np.errstate(all="ignore"):
            left = np.array([[3.0], [3.0]], dtype=np.float64)
            right = np.array([4.0, pos_zero], dtype=np.float64)
            expected = np.hypot(left, right)
            observed = evaluate(A=left, B=right)
            np.testing.assert_array_equal(observed, expected)
            for i, (act, exp) in enumerate(zip(observed.ravel(), expected.ravel())):
                self.assertEqual(act.hex(), exp.hex(), msg=f"broadcast element {i}")
        with self.subTest(case="empty"), np.errstate(all="ignore"):
            empty = np.empty((0,), dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=empty, B=empty), np.hypot(empty, empty))
        with self.subTest(case="one argument"), self.assertRaises(ValueError):
            jj.prepare("numpy.hypot A")
        with self.subTest(case="shape mismatch"), self.assertRaisesRegex(ValueError, "broadcast shape mismatch"):
            jj.prepare("A numpy.hypot B")(A=np.ones(2), B=np.ones(3))

    def test_prepared_numpy_logaddexp(self):
        evaluate = jj.prepare("A numpy.logaddexp B")
        pos_zero = np.frombuffer((0x0).to_bytes(8, "little"), dtype=np.float64)[0]
        neg_zero = np.frombuffer((0x8000000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        one = np.array(1.0, dtype=np.float64)
        neg_one = np.array(-1.0, dtype=np.float64)
        four = np.array(4.0, dtype=np.float64)
        two = np.array(2.0, dtype=np.float64)
        pos_inf = np.array(np.inf, dtype=np.float64)
        neg_inf = np.array(-np.inf, dtype=np.float64)
        log_two_bits = (0x3FE62E42FEFA39EF).to_bytes(8, "little")
        log_two = np.frombuffer(log_two_bits, dtype=np.float64)[0]
        one_one_bits = (0x3FFB17217F7D1CF8).to_bytes(8, "little")
        one_one = np.frombuffer(one_one_bits, dtype=np.float64)[0]
        neg_one_neg_one_bits = (0xBFD3A37A020B8C22).to_bytes(8, "little")
        neg_one_neg_one = np.frombuffer(neg_one_neg_one_bits, dtype=np.float64)[0]
        signaling_nan = np.frombuffer((0xFFF3175CED3B817F).to_bytes(8, "little"), dtype=np.float64)[0]
        quieted_signaling_bits = (0xFFFB175CED3B817F).to_bytes(8, "little")
        quieted_signaling = np.frombuffer(quieted_signaling_bits, dtype=np.float64)[0]
        payload_quiet = np.frombuffer((0x7FF8000000000021).to_bytes(8, "little"), dtype=np.float64)[0]
        for left, right, expected_bits, label in (
            (signaling_nan, one, quieted_signaling_bits.hex(), "signaling nan left"),
            (payload_quiet, one, (0x7FF8000000000021).to_bytes(8, "little").hex(), "payload quiet left"),
            (pos_zero, neg_zero, log_two_bits.hex(), "+0 -0"),
            (neg_zero, pos_zero, log_two_bits.hex(), "-0 +0"),
            (neg_zero, neg_zero, log_two_bits.hex(), "-0 -0"),
            (pos_zero, pos_zero, log_two_bits.hex(), "+0 +0"),
            (one, one, one_one_bits.hex(), "1 1"),
            (neg_one, neg_one, neg_one_neg_one_bits.hex(), "-1 -1"),
            (pos_inf, pos_inf, (0x7FF0000000000000).to_bytes(8, "little").hex(), "+inf +inf"),
            (neg_inf, neg_inf, (0xFFF0000000000000).to_bytes(8, "little").hex(), "-inf -inf"),
            (neg_inf, four, (0x4010000000000000).to_bytes(8, "little").hex(), "-inf 4"),
            (four, neg_inf, (0x4010000000000000).to_bytes(8, "little").hex(), "4 -inf"),
            (pos_inf, two, (0x7FF0000000000000).to_bytes(8, "little").hex(), "+inf 2"),
        ):
            with self.subTest(case="measured pair", label=label), np.errstate(all="ignore"):
                expected = np.frombuffer(bytes.fromhex(expected_bits), dtype=np.float64)[0]
                observed = evaluate(A=np.array(left), B=np.array(right))
                self.assertEqual(observed.shape, ())
                self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="np.logaddexp agreement"), np.errstate(all="ignore"):
            for left, right in (
                (one, one),
                (pos_zero, neg_zero),
                (neg_inf, four),
                (signaling_nan, one),
            ):
                observed = evaluate(A=np.array(left), B=np.array(right))
                expected = np.logaddexp(left, right)
                self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="log2 and one-one bits"), np.errstate(all="ignore"):
            self.assertEqual(evaluate(A=np.array(pos_zero), B=np.array(neg_zero)).item().hex(), log_two.item().hex())
            self.assertEqual(evaluate(A=one, B=one).item().hex(), one_one.item().hex())
        with self.subTest(case="broadcast"), np.errstate(all="ignore"):
            left = np.array([[1.0], [0.0]], dtype=np.float64)
            right = np.array([-1.0, 0.0], dtype=np.float64)
            expected = np.logaddexp(left, right)
            observed = evaluate(A=left, B=right)
            np.testing.assert_array_equal(observed, expected)
            for i, (act, exp) in enumerate(zip(observed.ravel(), expected.ravel())):
                self.assertEqual(act.hex(), exp.hex(), msg=f"broadcast element {i}")
        with self.subTest(case="empty"), np.errstate(all="ignore"):
            empty = np.empty((0,), dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=empty, B=empty), np.logaddexp(empty, empty))
        with self.subTest(case="one argument"), self.assertRaises(ValueError):
            jj.prepare("numpy.logaddexp A")
        with self.subTest(case="shape mismatch"), self.assertRaisesRegex(ValueError, "broadcast shape mismatch"):
            jj.prepare("A numpy.logaddexp B")(A=np.ones(2), B=np.ones(3))

    def test_prepared_numpy_nextafter(self):
        evaluate = jj.prepare("A numpy.nextafter B")
        pos_zero = np.frombuffer((0x0).to_bytes(8, "little"), dtype=np.float64)[0]
        neg_zero = np.frombuffer((0x8000000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        payload_nan = np.frombuffer((0x7FF8000000000021).to_bytes(8, "little"), dtype=np.float64)[0]
        one = np.array(1.0, dtype=np.float64)
        neg_one = np.array(-1.0, dtype=np.float64)
        two = np.array(2.0, dtype=np.float64)
        pos_inf = np.array(np.inf, dtype=np.float64)
        neg_inf = np.array(-np.inf, dtype=np.float64)
        largest_finite = np.frombuffer((0x7FEFFFFFFFFFFFFF).to_bytes(8, "little"), dtype=np.float64)[0]
        for left_bits, right_bits, expected_bits, label in (
            (0x0, 0x0, 0x0, "x x pos_zero"),
            (0x8000000000000000, 0x8000000000000000, 0x8000000000000000, "x x neg_zero"),
            (0x7FF0000000000000, 0x7FF0000000000000, 0x7FF0000000000000, "x x pos_inf"),
            (0xFFF0000000000000, 0xFFF0000000000000, 0xFFF0000000000000, "x x neg_inf"),
            (0x7FF8000000000021, 0x7FF8000000000021, 0x7FF8000000000021, "x x payload_nan"),
            (0x0, 0x8000000000000000, 0x8000000000000000, "+0 -0"),
            (0x8000000000000000, 0x0, 0x0, "-0 +0"),
            (0x0, 0x3FF0000000000000, 0x1, "+0 1"),
            (0x8000000000000000, 0xBFF0000000000000, 0x8000000000000001, "-0 -1"),
            (0x3FF0000000000000, 0x4000000000000000, 0x3FF0000000000001, "1 2"),
            (0x3FF0000000000000, 0x0, 0x3FEFFFFFFFFFFFFF, "1 0"),
            (0x7FF0000000000000, 0x0, 0x7FEFFFFFFFFFFFFF, "+inf 0"),
            (0xFFF0000000000000, 0x0, 0xFFEFFFFFFFFFFFFF, "-inf 0"),
        ):
            with self.subTest(case="measured pair", label=label), np.errstate(all="ignore"):
                left = np.frombuffer(left_bits.to_bytes(8, "little"), dtype=np.float64)[0]
                right = np.frombuffer(right_bits.to_bytes(8, "little"), dtype=np.float64)[0]
                expected = np.frombuffer(expected_bits.to_bytes(8, "little"), dtype=np.float64)[0]
                observed = evaluate(A=np.array(left), B=np.array(right))
                self.assertEqual(observed.shape, ())
                self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="largest finite toward inf"), np.errstate(over="ignore"):
            expected = np.nextafter(largest_finite, pos_inf)
            observed = evaluate(A=np.array(largest_finite), B=pos_inf)
            self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="payload nan left"), np.errstate(all="ignore"):
            expected = np.nextafter(payload_nan, one)
            observed = evaluate(A=np.array(payload_nan), B=one)
            self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="payload nan right"), np.errstate(all="ignore"):
            expected = np.nextafter(one, payload_nan)
            observed = evaluate(A=one, B=np.array(payload_nan))
            self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="broadcast"), np.errstate(all="ignore"):
            left = np.array([[1.0], [-1.0]], dtype=np.float64)
            right = np.array([2.0, 0.0], dtype=np.float64)
            expected = np.nextafter(left, right)
            observed = evaluate(A=left, B=right)
            np.testing.assert_array_equal(observed, expected)
            for i, (act, exp) in enumerate(zip(observed.ravel(), expected.ravel())):
                self.assertEqual(act.hex(), exp.hex(), msg=f"broadcast element {i}")
        with self.subTest(case="empty"), np.errstate(all="ignore"):
            empty = np.empty((0,), dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=empty, B=empty), np.nextafter(empty, empty))
        with self.subTest(case="one argument"), self.assertRaises(ValueError):
            jj.prepare("numpy.nextafter A")
        with self.subTest(case="shape mismatch"), self.assertRaisesRegex(ValueError, "broadcast shape mismatch"):
            jj.prepare("A numpy.nextafter B")(A=np.ones(2), B=np.ones(3))

    def test_prepared_numpy_power(self):
        evaluate = jj.prepare("A numpy.power B")
        pos_zero = np.frombuffer((0x0).to_bytes(8, "little"), dtype=np.float64)[0]
        neg_zero = np.frombuffer((0x8000000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        one = np.array(1.0, dtype=np.float64)
        neg_one = np.array(-1.0, dtype=np.float64)
        two = np.array(2.0, dtype=np.float64)
        half = np.array(0.5, dtype=np.float64)
        four = np.array(4.0, dtype=np.float64)
        neg_two = np.array(-2.0, dtype=np.float64)
        three = np.array(3.0, dtype=np.float64)
        pos_inf = np.array(np.inf, dtype=np.float64)
        neg_inf = np.array(-np.inf, dtype=np.float64)
        quiet_nan_bits = (0x7FF8000000000000).to_bytes(8, "little")
        quiet_nan = np.frombuffer(quiet_nan_bits, dtype=np.float64)[0]
        signaling_nan = np.frombuffer((0xFFF3175CED3B817F).to_bytes(8, "little"), dtype=np.float64)[0]
        payload_nan = np.frombuffer((0x7FF8000000000021).to_bytes(8, "little"), dtype=np.float64)[0]
        one_bits = (0x3FF0000000000000).to_bytes(8, "little")
        neg_zero_bits = (0x8000000000000000).to_bytes(8, "little")
        neg_eight_bits = (0xC020000000000000).to_bytes(8, "little")
        for left, right, expected_bits, label in (
            (pos_zero, pos_zero, one_bits.hex(), "+0 +0"),
            (neg_zero, pos_zero, one_bits.hex(), "-0 +0"),
            (pos_zero, one, (0x0).to_bytes(8, "little").hex(), "+0 1"),
            (neg_zero, one, neg_zero_bits.hex(), "-0 1"),
            (neg_zero, two, (0x0).to_bytes(8, "little").hex(), "-0 2"),
            (pos_zero, neg_one, (0x7FF0000000000000).to_bytes(8, "little").hex(), "+0 -1"),
            (neg_zero, neg_one, (0xFFF0000000000000).to_bytes(8, "little").hex(), "-0 -1"),
            (neg_one, one, (0xBFF0000000000000).to_bytes(8, "little").hex(), "-1 1"),
            (neg_one, two, one_bits.hex(), "-1 2"),
            (neg_one, half, quiet_nan_bits.hex(), "-1 0.5"),
            (neg_two, two, (0x4010000000000000).to_bytes(8, "little").hex(), "-2 2"),
            (neg_two, three, neg_eight_bits.hex(), "-2 3"),
            (two, neg_one, (0x3FE0000000000000).to_bytes(8, "little").hex(), "2 -1"),
            (one, signaling_nan, one_bits.hex(), "1 nan"),
            (payload_nan, pos_zero, one_bits.hex(), "nan 0"),
            (signaling_nan, pos_zero, one_bits.hex(), "signaling nan 0"),
            (pos_inf, pos_zero, one_bits.hex(), "+inf 0"),
        ):
            with self.subTest(case="measured pair", label=label), np.errstate(all="ignore"):
                expected = np.frombuffer(bytes.fromhex(expected_bits), dtype=np.float64)[0]
                observed = evaluate(A=np.array(left), B=np.array(right))
                self.assertEqual(observed.shape, ())
                self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="np.power agreement"), np.errstate(all="ignore"):
            for left, right in (
                (one, one),
                (pos_zero, neg_zero),
                (neg_two, three),
                (quiet_nan, pos_zero),
            ):
                observed = evaluate(A=np.array(left), B=np.array(right))
                expected = np.power(left, right)
                self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="special bits"), np.errstate(all="ignore"):
            self.assertEqual(evaluate(A=np.array(pos_zero), B=np.array(pos_zero)).item().hex(), one.item().hex())
            self.assertEqual(evaluate(A=np.array(neg_zero), B=one).item().hex(), neg_zero.item().hex())
            self.assertEqual(evaluate(A=neg_two, B=three).item().hex(), np.frombuffer(neg_eight_bits, dtype=np.float64)[0].item().hex())
        with self.subTest(case="broadcast"), np.errstate(all="ignore"):
            left = np.array([[1.0], [2.0]], dtype=np.float64)
            right = np.array([-1.0, 0.0], dtype=np.float64)
            expected = np.power(left, right)
            observed = evaluate(A=left, B=right)
            np.testing.assert_array_equal(observed, expected)
            for i, (act, exp) in enumerate(zip(observed.ravel(), expected.ravel())):
                self.assertEqual(act.hex(), exp.hex(), msg=f"broadcast element {i}")
        with self.subTest(case="empty"), np.errstate(all="ignore"):
            empty = np.empty((0,), dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=empty, B=empty), np.power(empty, empty))
        with self.subTest(case="one argument"), self.assertRaises(ValueError):
            jj.prepare("numpy.power A")
        with self.subTest(case="shape mismatch"), self.assertRaisesRegex(ValueError, "broadcast shape mismatch"):
            jj.prepare("A numpy.power B")(A=np.ones(2), B=np.ones(3))

    def test_prepared_numpy_fmod(self):
        evaluate = jj.prepare("A numpy.fmod B")
        pos_zero = np.frombuffer((0x0).to_bytes(8, "little"), dtype=np.float64)[0]
        neg_zero = np.frombuffer((0x8000000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        quiet_nan = np.frombuffer((0x7FF8000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        payload_nan = np.frombuffer((0x7FF8000000000021).to_bytes(8, "little"), dtype=np.float64)[0]
        one = np.array(1.0, dtype=np.float64)
        neg_one = np.array(-1.0, dtype=np.float64)
        two = np.array(2.0, dtype=np.float64)
        three = np.array(3.0, dtype=np.float64)
        four = np.array(4.0, dtype=np.float64)
        five = np.array(5.0, dtype=np.float64)
        neg_four = np.array(-4.0, dtype=np.float64)
        neg_five = np.array(-5.0, dtype=np.float64)
        pos_inf = np.array(np.inf, dtype=np.float64)
        for left, right, expected_bits, label in (
            (five, three, 0x4000000000000000, "5 3"),
            (neg_five, three, 0xC000000000000000, "-5 3"),
            (neg_five, -three, 0xC000000000000000, "-5 -3"),
            (five, -three, 0x4000000000000000, "5 -3"),
            (four, two, 0x0, "4 2 +0"),
            (neg_four, two, 0x8000000000000000, "-4 2 -0"),
            (four, -two, 0x0, "4 -2 +0"),
            (two, -two, 0x0, "2 -2 +0"),
            (pos_zero, one, 0x0, "+0 1"),
            (neg_zero, one, 0x8000000000000000, "-0 1"),
            (neg_zero, neg_one, 0x8000000000000000, "-0 -1"),
            (one, pos_inf, 0x3FF0000000000000, "1 +inf"),
            (neg_one, pos_inf, 0xBFF0000000000000, "-1 +inf"),
            (pos_inf, one, 0x7FF8000000000000, "+inf 1"),
            (one, pos_zero, 0x7FF8000000000000, "1 +0"),
            (one, neg_zero, 0x7FF8000000000000, "1 -0"),
        ):
            with self.subTest(case="measured pair", label=label), np.errstate(all="ignore"):
                expected = np.frombuffer(expected_bits.to_bytes(8, "little"), dtype=np.float64)[0]
                observed = evaluate(A=np.array(left), B=np.array(right))
                self.assertEqual(observed.shape, ())
                self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="np.fmod agreement"), np.errstate(all="ignore"):
            for left, right in (
                (five, three),
                (neg_five, three),
                (neg_four, two),
                (one, pos_inf),
            ):
                observed = evaluate(A=np.array(left), B=np.array(right))
                expected = np.fmod(left, right)
                self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="payload nan left"), np.errstate(all="ignore"):
            expected = np.fmod(payload_nan, one)
            observed = evaluate(A=np.array(payload_nan), B=one)
            self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="payload nan right"), np.errstate(all="ignore"):
            expected = np.fmod(one, payload_nan)
            observed = evaluate(A=one, B=np.array(payload_nan))
            self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="broadcast"), np.errstate(all="ignore"):
            left = np.array([[5.0], [-5.0]], dtype=np.float64)
            right = np.array([3.0, -3.0], dtype=np.float64)
            expected = np.fmod(left, right)
            observed = evaluate(A=left, B=right)
            np.testing.assert_array_equal(observed, expected)
            for i, (act, exp) in enumerate(zip(observed.ravel(), expected.ravel())):
                self.assertEqual(act.hex(), exp.hex(), msg=f"broadcast element {i}")
        with self.subTest(case="empty"), np.errstate(all="ignore"):
            empty = np.empty((0,), dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=empty, B=empty), np.fmod(empty, empty))
        with self.subTest(case="one argument"), self.assertRaises(ValueError):
            jj.prepare("numpy.fmod A")
        with self.subTest(case="shape mismatch"), self.assertRaisesRegex(ValueError, "broadcast shape mismatch"):
            jj.prepare("A numpy.fmod B")(A=np.ones(2), B=np.ones(3))

    def test_prepared_numpy_heaviside(self):
        evaluate = jj.prepare("A numpy.heaviside B")
        pos_zero = np.frombuffer((0x0).to_bytes(8, "little"), dtype=np.float64)[0]
        neg_zero = np.frombuffer((0x8000000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        quiet_nan = np.frombuffer((0x7FF8000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        payload_nan = np.frombuffer((0x7FF8000000000021).to_bytes(8, "little"), dtype=np.float64)[0]
        neg_nan = np.frombuffer((0xFFF8000000000000).to_bytes(8, "little"), dtype=np.float64)[0]
        one = np.array(1.0, dtype=np.float64)
        pos_inf = np.array(np.inf, dtype=np.float64)
        neg_inf = np.array(-np.inf, dtype=np.float64)
        half = np.array(0.5, dtype=np.float64)
        for left_bits, right_bits, expected_bits, label in (
            (0x7FF8000000000021, 0x3FF0000000000000, 0x7FF8000000000000, "payload nan left"),
            (0xFFF8000000000000, 0x3FF0000000000000, 0x7FF8000000000000, "negative nan left"),
            (0x0000000000000001, 0x7FF8000000000000, 0x3FF0000000000000, "positive subnormal"),
            (0x7FF0000000000000, 0x8000000000000000, 0x3FF0000000000000, "positive inf left"),
            (0x3FF0000000000000, 0x7FF8000000000021, 0x3FF0000000000000, "positive x ignores h0 nan"),
            (0x8000000000000001, 0x7FF8000000000021, 0x0, "negative subnormal"),
            (0xFFF0000000000000, 0x7FF0000000000000, 0x0, "negative inf left"),
            (0x0, 0x8000000000000000, 0x8000000000000000, "heaviside(+0, -0)"),
            (0x8000000000000000, 0x0, 0x0, "heaviside(-0, +0)"),
            (0x0, 0x7FF0000000000000, 0x7FF0000000000000, "heaviside(+0, +inf)"),
            (0x8000000000000000, 0xFFF0000000000000, 0xFFF0000000000000, "heaviside(-0, -inf)"),
            (0x0, 0x7FF8000000000021, 0x7FF8000000000021, "zero x preserves signaling h0"),
            (0x8000000000000000, 0xFFF8000000000000, 0xFFF8000000000000, "zero x preserves negative nan h0"),
        ):
            with self.subTest(case="measured pair", label=label), np.errstate(all="ignore"):
                left = np.frombuffer(left_bits.to_bytes(8, "little"), dtype=np.float64)[0]
                right = np.frombuffer(right_bits.to_bytes(8, "little"), dtype=np.float64)[0]
                expected = np.frombuffer(expected_bits.to_bytes(8, "little"), dtype=np.float64)[0]
                observed = evaluate(A=np.array(left), B=np.array(right))
                self.assertEqual(observed.shape, ())
                self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="np.heaviside agreement"), np.errstate(all="ignore"):
            for left, right in (
                (one, half),
                (neg_inf, pos_inf),
                (pos_zero, neg_zero),
                (payload_nan, one),
            ):
                observed = evaluate(A=np.array(left), B=np.array(right))
                expected = np.heaviside(left, right)
                self.assertEqual(observed.item().hex(), expected.item().hex())
        with self.subTest(case="broadcast"), np.errstate(all="ignore"):
            left = np.array([[1.0], [0.0]], dtype=np.float64)
            right = np.array([0.5, quiet_nan], dtype=np.float64)
            expected = np.heaviside(left, right)
            observed = evaluate(A=left, B=right)
            np.testing.assert_array_equal(observed, expected)
            for i, (act, exp) in enumerate(zip(observed.ravel(), expected.ravel())):
                self.assertEqual(act.hex(), exp.hex(), msg=f"broadcast element {i}")
        with self.subTest(case="empty"), np.errstate(all="ignore"):
            empty = np.empty((0,), dtype=np.float64)
            np.testing.assert_array_equal(evaluate(A=empty, B=empty), np.heaviside(empty, empty))
        with self.subTest(case="one argument"), self.assertRaises(ValueError):
            jj.prepare("numpy.heaviside A")
        with self.subTest(case="shape mismatch"), self.assertRaisesRegex(ValueError, "broadcast shape mismatch"):
            jj.prepare("A numpy.heaviside B")(A=np.ones(2), B=np.ones(3))

    def test_prepared_unary_composition(self):
        evaluate = jj.prepare("numpy.sum axis 1 numpy.sqrt numpy.absolute A numpy.subtract offset")
        matrix = np.array([[-4., 3., 26.], [0., 8., -8.]])
        offset = np.array([0., -1., 1.])
        np.testing.assert_array_equal(evaluate(A=matrix, offset=offset), np.sqrt(np.abs(matrix - offset)).sum(axis=1))
        for source in ("numpy.exp axis 1 A", "A numpy.exp B"):
            with self.subTest(source=source), self.assertRaises(ValueError):
                jj.prepare(source)

    def test_prepared_unary_rebinding(self):
        evaluate = jj.prepare("numpy.sqrt samples")
        matrix = np.arange(12., dtype=np.float64).reshape(3, 4)
        view = matrix[:, ::-2]
        expected = np.sqrt(view)
        with patch.object(np, "sqrt", side_effect=AssertionError("called Python ufunc")):
            first = evaluate(samples=view)
            matrix.fill(16.)
            second = evaluate(samples=view)
        np.testing.assert_array_equal(first, expected)
        np.testing.assert_array_equal(second, np.full(view.shape, 4.))
        self.assertFalse(np.shares_memory(first, second))

    def test_prepared_mean_product(self):
        values = np.array([1.e16, 1., -1.e16, -0., 2., -.5, 1. + 2.**-52])
        matrix = np.resize(values, (3, 259))
        for operation in (np.mean, np.prod):
            for axis in (None, -3, -2, -1, 0, 1, 2):
                word = "numpy." + operation.__name__
                phrase = word if axis is None else f"{word} axis {str(axis).replace('-', '_')}"
                evaluate = jj.prepare(phrase + " samples")
                for array in (np.array(-0.), values, matrix[:, ::-2], matrix.T, matrix[:0], matrix[:, :0]):
                    with self.subTest(phrase=phrase, shape=array.shape), warnings.catch_warnings(), np.errstate(all="ignore"):
                        warnings.simplefilter("ignore", RuntimeWarning)
                        try:
                            expected = np.asarray(operation(np.array(array, order="C"), axis=axis))
                        except np.exceptions.AxisError:
                            with self.assertRaisesRegex(ValueError, "axis out of range"):
                                evaluate(samples=array)
                            continue
                        with patch.object(np, operation.__name__, side_effect=AssertionError("called Python reducer")):
                            actual = evaluate(samples=array)
                        self.assertEqual(actual.shape, expected.shape)
                        self.assertEqual(actual.dtype, expected.dtype)
                        self.assertTrue(actual.flags.owndata)
                        np.testing.assert_array_equal(np.isnan(actual), np.isnan(expected))
                        valid = ~np.isnan(expected)
                        np.testing.assert_array_equal(actual.view(np.uint64)[valid], expected.view(np.uint64)[valid])
            for source in (word + " axis A", word + " axis 0.5 A", "A " + word + " B"):
                with self.subTest(source=source), self.assertRaises(ValueError):
                    jj.prepare(source)

    def test_axis_reduction_after_difference_and_add(self):
        rng = np.random.default_rng(3947)
        matrix = rng.normal(size=(129, 7))[:, ::-1]
        offset = rng.normal(size=7)
        for operation in (np.sum, np.mean, np.prod):
            for axis in (0, 1):
                word = "numpy." + operation.__name__
                evaluate = jj.prepare(f"{word} axis {axis} numpy.diff axis _{2 - axis} A numpy.add offset")
                # The same prepared callable takes both the specialized matrix
                # + trailing vector path and the ordinary matrix + matrix path.
                for added in (offset, np.broadcast_to(offset, matrix.shape), offset[:1], offset):
                    with self.subTest(word=word, axis=axis, offset_shape=added.shape):
                        expected = operation(np.diff(np.array(matrix, order="C") + added, axis=axis), axis=axis)
                        actual = evaluate(A=matrix, offset=added)
                        np.testing.assert_array_equal(actual.view(np.uint64), expected.view(np.uint64))
                with self.assertRaisesRegex(ValueError, "broadcast shape mismatch"):
                    evaluate(A=matrix, offset=offset[:-1])

    def test_scientific_oracle(self):
        fixture = Path(__file__).resolve().parents[2] / "tests/numpy/fixtures.json"
        corpus = json.loads(fixture.read_text())

        def as_array(record):
            bits = np.array([int(word, 16) for word in record["bits"]], dtype=np.uint64)
            return bits.view(np.float64).reshape(record["shape"])

        def call(case):
            right = as_array(case["y"])
            verb = case["operation"]
            if "x" in case:
                return jj.prepare(f"A {verb} B")(B=right, A=as_array(case["x"]))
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

    def test_pilot_options_do_not_mutate_inputs_or_outputs(self):
        matrix = np.array([[1., 2., 4.], [3., 5., 8.]])
        offset = np.array([10., 20., 30.])
        original = matrix.copy()
        sentinel = np.full_like(matrix, -7.)
        cases = [
            ("A numpy.add B", dict(A=matrix, B=offset),
             dict(out=matrix, where=False, casting="unsafe", dtype=np.float32)),
            ("numpy.diff A", dict(A=matrix), dict(n=2, prepend=0., append=0., axis=0)),
            ("numpy.sum A", dict(A=matrix),
             dict(out=sentinel, axis=(0, 1), keepdims=True, initial=1., where=False, dtype=np.float32)),
        ]
        for phrase, bindings, options in cases:
            evaluate = jj.prepare(phrase)
            for name, value in options.items():
                with self.subTest(phrase=phrase, option=name):
                    with self.assertRaisesRegex(TypeError, "unexpected " + name):
                        evaluate(**bindings, **{name: value})
                    np.testing.assert_array_equal(matrix, original)
                    np.testing.assert_array_equal(offset, [10., 20., 30.])
                    np.testing.assert_array_equal(sentinel, -7.)

    def test_prepared_array_pipeline(self):
        pipeline = jj.prepare("numpy.sum axis 1 numpy.diff axis 1 A numpy.add offset")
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
                self.assertEqual(actual.dtype, expected.dtype)
                self.assertEqual(actual.shape, expected.shape)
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

    def test_closed_region_keeps_normalized_inputs_only_until_return(self):
        original_inputs = jj._arrays._inputs
        native_call = _native.library.mojj_python_run_array
        references = []

        def track_inputs(*args):
            owners, views = original_inputs(*args)
            references.extend(weakref.ref(array) for array in owners)
            return owners, views

        def collect_before_native_read(*args):
            gc.collect()
            self.assertTrue(all(ref() is not None for ref in references))
            return native_call(*args)

        phrase = jj.prepare("numpy.sum axis 1 A numpy.add v")
        matrix = np.arange(12., dtype=np.float64).reshape(3, 4)[:, ::-1]
        offsets = np.arange(4., dtype=np.float64)[::-1]
        with patch.object(jj._arrays, "_inputs", track_inputs), patch.object(
            _native.library, "mojj_python_run_array", collect_before_native_read
        ):
            result = phrase(A=matrix, v=offsets)
        gc.collect()
        self.assertEqual(len(references), 2)
        self.assertTrue(all(ref() is None for ref in references))
        self.assertTrue(result.flags.owndata)
        np.testing.assert_array_equal(result, [12., 28., 44.])

    def test_axis_region_competing_nan_payloads(self):
        matrix = np.arange(63, dtype=np.float64).reshape(9, 7)
        offsets = np.ones(7, dtype=np.float64)
        matrix.view(np.uint64).flat[::2] = 0x7ff8000000001234
        offsets.view(np.uint64)[::2] = 0xfff8000000005678
        matrix.view(np.uint64).flat[1::4] = 0xfff8000000004321
        matrix.view(np.uint64).flat[3::8] = 0x7ff0000000000031
        original_matrix = matrix.tobytes()
        original_offsets = offsets.tobytes()
        for axis in (0, 1):
            diff = f"numpy.diff axis {axis} "
            for op in ("sum", "prod", "mean"):
                for producer in ("A numpy.add offset", diff + "A numpy.add offset", diff + "A"):
                    expr = f"numpy.{op} axis {axis} {producer}"
                    with self.subTest(expression=expr):
                        fused = jj.prepare(expr)
                        with patch.object(jj._arrays, "_lower_axis_reduction", return_value=None):
                            eager = jj.prepare(expr)
                        args = {"A": matrix}
                        if "offset" in producer:
                            args["offset"] = offsets
                        np.testing.assert_array_equal(fused(**args).view(np.uint64),
                                                      eager(**args).view(np.uint64))
        self.assertEqual(matrix.tobytes(), original_matrix)
        self.assertEqual(offsets.tobytes(), original_offsets)

    def test_row_region_grouping_and_composition(self):
        rng = np.random.default_rng(18)
        additions = jj.prepare("A numpy.add offset")
        differences = jj.prepare("numpy.diff axis 1 A")
        sums = jj.prepare("numpy.sum axis 1 A")
        full = jj.prepare("numpy.sum axis 1 numpy.diff A numpy.add offset")
        add_only = jj.prepare("numpy.sum axis 1 A numpy.add offset")
        diff_only = jj.prepare("numpy.sum axis 1 numpy.diff A")
        nested = jj.prepare("(numpy.sum axis 1 numpy.diff A numpy.add offset) numpy.add bias")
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
        fallback = jj.prepare("numpy.sum axis _1 numpy.diff A numpy.add offset")
        np.testing.assert_array_equal(fallback(A=vector, offset=vector), 2.)
        # Singleton broadcast and full-matrix offset also take the eager path.
        matrix = np.arange(15.).reshape(3, 5)
        for offset in (np.ones(1), matrix):
            np.testing.assert_array_equal(full(A=matrix, offset=offset), np.diff(matrix + offset).sum(axis=1))

    def test_prepared_scan_rank_and_axis(self):
        for verb in (np.cumsum, np.cumprod):
            source = "numpy." + verb.__name__
            for array in (np.array(-0.), np.array([-0., 1.]), np.ones((3, 0))):
                for axis in (None, 0, -1):
                    phrase = source if axis is None else f"{source} axis {str(axis).replace('-', '_')}"
                    observed = jj.prepare(phrase + " A")(A=array)
                    expected = verb(array, axis=axis)
                    np.testing.assert_array_equal(observed.view(np.uint64), expected.view(np.uint64))
                    self.assertTrue(observed.flags.owndata)
                with self.assertRaises(ValueError):
                    jj.prepare(source + " axis 2 A")(A=array)

    def test_prepared_scan_of_broadcast_phrases(self):
        evaluate = jj.prepare("numpy.cumsum axis _1 (A numpy.subtract offset) numpy.divide scale")
        product = jj.prepare("numpy.cumprod A numpy.multiply scale")
        matrix = np.array([[-0., 1., -2.], [4., np.inf, -np.inf]])
        offset = np.array([-0., 2., 1.])
        scale = np.array(-2.)
        with np.errstate(invalid="ignore"):
            for values in (matrix, matrix[:, ::-1], matrix[:0], np.asfortranarray(matrix)):
                actual = evaluate(scale=scale, offset=offset, A=values)
                expected = np.cumsum((values - offset) / scale, axis=-1)
                np.testing.assert_array_equal(actual.view(np.uint64), expected.view(np.uint64))
                expected = np.cumprod(values * scale)
                observed = product(scale=scale, A=values)
                np.testing.assert_array_equal(observed.view(np.uint64), expected.view(np.uint64))
        with self.assertRaises(ValueError):
            evaluate(scale=scale, offset=np.ones(4), A=matrix)
        with self.assertRaises(TypeError):
            evaluate(scale=scale, A=matrix)

    def test_prepared_integer_arithmetic_dtype_boundary(self):
        # Computed Bool/Int64 nouns use the shared kernels. Data bindings stay Float64.
        a = np.array([[-1., 0., -2.], [1., -3., 0.]])
        b = np.array([3., 1., 2.])
        for op in (np.add, np.subtract, np.multiply):
            for reverse in (False, True):
                terms = ("numpy.signbit A", "numpy.argsort B")
                left, right = reversed(terms) if reverse else terms
                evaluate = jj.prepare(f"({left}) numpy.{op.__name__} ({right})")
                for x in (a, a[:0], a[:, ::-1]):
                    observed = evaluate(A=x, B=b)
                    mask, indices = np.signbit(x), np.argsort(b, kind="stable")
                    expected = op(indices, mask) if reverse else op(mask, indices)
                    self.assertEqual(observed.dtype, np.dtype(np.int64))
                    self.assertEqual(observed.shape, expected.shape)
                    np.testing.assert_array_equal(observed, expected)
                    self.assertTrue(observed.flags.owndata)
                with self.assertRaisesRegex(ValueError, "broadcast shape mismatch"):
                    evaluate(A=a, B=np.ones(2))

        direct = jj.prepare("A numpy.multiply B")
        np.testing.assert_array_equal(direct(A=a, B=b), np.multiply(a, b))
        integer_product = jj.prepare("(numpy.argsort A) numpy.multiply (numpy.argsort B)")
        indices = integer_product(A=a, B=b)
        self.assertEqual(indices.dtype, np.dtype(np.int64))
        np.testing.assert_array_equal(indices, np.argsort(a, kind="stable") * np.argsort(b, kind="stable"))
        for x, y in ((np.array([True, False]), np.array([30, -3], dtype=np.int64)),
                     (np.array([], dtype=np.bool_), np.array([], dtype=np.int64))):
            for left, right in ((x, y), (y, x)):
                with self.assertRaisesRegex(TypeError, "Float64 ndarray"):
                    direct(A=left, B=right)
        for source in ("(numpy.signbit A) numpy.multiply B",
                       "B numpy.multiply (numpy.signbit A)",
                       "(numpy.argsort A) numpy.multiply B",
                       "B numpy.multiply (numpy.argsort A)",
                       "(numpy.signbit A) numpy.subtract (numpy.signbit B)"):
            with self.assertRaisesRegex(ValueError, "same dtype"):
                jj.prepare(source)(A=a, B=b)

    def test_prepared_boolean_arithmetic_and_changes(self):
        a = np.array([[-0., 0., -2.], [1., -3., np.nan]])
        b = np.array([3., -1., 2.])
        for op in (np.add, np.multiply):
            phrase = f"(numpy.signbit A) numpy.{op.__name__} (numpy.signbit B)"
            evaluate = jj.prepare(phrase)
            for x in (a, a[:0], a[:, ::-1], a[:1]):
                expected = op(np.signbit(x), np.signbit(b))
                result = evaluate(A=x, B=b)
                np.testing.assert_array_equal(result, expected, strict=True)
                self.assertTrue(result.flags.owndata)
            with self.assertRaisesRegex(ValueError, "broadcast shape mismatch"):
                evaluate(A=a, B=b[:2])
        for axis, literal in ((0, "0"), (1, "1"), (-1, "_1"), (-2, "_2")):
            phrase = f"numpy.diff axis {literal} numpy.signbit A"
            evaluate = jj.prepare(phrase)
            count = jj.prepare(f"numpy.sum axis {literal} {phrase}")
            for x in (a, a[:0], a[:, :1], a[:, ::-1]):
                expected = np.diff(np.signbit(x), axis=axis)
                actual = evaluate(A=x)
                np.testing.assert_array_equal(actual, expected, strict=True)
                self.assertTrue(actual.flags.owndata)
                np.testing.assert_array_equal(count(A=x), expected.sum(axis=axis), strict=True)
        with self.assertRaises(ValueError):
            jj.prepare("numpy.diff numpy.signbit A")(A=np.array(-1.))

    def test_prepared_numpy_sort(self):
        sort_default = jj.prepare("numpy.sort A")
        sort_axis0 = jj.prepare("numpy.sort axis 0 A")
        sort_axis_1 = jj.prepare("numpy.sort axis _1 A")
        argsort_default = jj.prepare("numpy.argsort A")
        argsort_axis0 = jj.prepare("numpy.argsort axis 0 A")
        argsort_axis_1 = jj.prepare("numpy.argsort axis _1 A")
        cases = [
            np.array(-0.),
            np.array([-0., 0., -0., 1.5, 1.5, float("nan"), 2.]),
            np.arange(12., dtype=np.float64).reshape(3, 4),
        ]
        for array in cases:
            if array.ndim == 0:
                with self.assertRaises(ValueError):
                    sort_default(A=array)
                actual_argsort = argsort_default(A=array)
                np.testing.assert_array_equal(actual_argsort, np.argsort(array, kind="stable"))
                self.assertEqual(actual_argsort.dtype, np.int64)
                self.assertTrue(actual_argsort.flags.owndata)
                continue
            if array.ndim == 1:
                variants = [array, array[:0]]
            else:
                variants = [array, array.T, array[:0], array[:, :0]]
            for values in variants:
                for axis, sort_fn, argsort_fn, expected_axis in (
                    (None, sort_default, argsort_default, -1),
                    (0, sort_axis0, argsort_axis0, 0),
                    (-1, sort_axis_1, argsort_axis_1, -1),
                ):
                    with self.subTest(shape=values.shape, axis=axis):
                        expected_sort = np.sort(values, axis=expected_axis, kind="stable")
                        expected_argsort = np.argsort(values, axis=expected_axis, kind="stable")
                        actual_sort = sort_fn(A=values)
                        actual_argsort = argsort_fn(A=values)
                        self.assertEqual(actual_sort.dtype, np.float64)
                        self.assertEqual(actual_argsort.dtype, np.int64)
                        self.assertTrue(actual_sort.flags.owndata)
                        self.assertTrue(actual_argsort.flags.owndata)
                        np.testing.assert_array_equal(
                            actual_sort.view(np.uint64), expected_sort.view(np.uint64)
                        )
                        np.testing.assert_array_equal(actual_argsort, expected_argsort)
        for phrase, array in (
            ("numpy.sort axis 2 A", np.array([1., 2.])),
            ("numpy.sort axis _3 A", np.ones((2, 3))),
            ("numpy.argsort axis 2 A", np.array([1., 2.])),
            ("numpy.argsort axis _3 A", np.ones((2, 3))),
        ):
            with self.subTest(phrase=phrase):
                with self.assertRaisesRegex(ValueError, "axis out of range"):
                    jj.prepare(phrase)(A=array)

    def test_prepared_numpy_average(self):
        average_all = jj.prepare("numpy.average A")
        average_axis0 = jj.prepare("numpy.average axis 0 A")
        average_axis_1 = jj.prepare("numpy.average axis _1 A")
        cases = [
            np.array(-0.),
            np.array([-0., 0., -0., 1.5, 2.]),
            np.arange(12., dtype=np.float64).reshape(3, 4),
        ]
        for array in cases:
            if array.ndim == 0:
                actual = average_all(A=array)
                expected = np.average(array)
                np.testing.assert_array_equal(actual.view(np.uint64), np.asarray(expected).view(np.uint64))
                self.assertTrue(actual.flags.owndata)
                continue
            if array.ndim == 1:
                variants = [array, array[:0]]
            else:
                variants = [array, array.T, array[:0], array[:, :0]]
            for values in variants:
                for axis, evaluate, expected_axis in (
                    (None, average_all, None),
                    (0, average_axis0, 0),
                    (-1, average_axis_1, -1),
                ):
                    with self.subTest(shape=values.shape, axis=axis):
                        if expected_axis is not None:
                            normalized = expected_axis if expected_axis >= 0 else values.ndim + expected_axis
                            rest = values.shape[:normalized] + values.shape[normalized + 1:]
                            empty_lane = bool(rest) and int(np.prod(rest)) == 0
                        else:
                            empty_lane = False
                        if empty_lane:
                            with self.assertRaisesRegex(ValueError, "division by zero"):
                                evaluate(A=values)
                            continue
                        with warnings.catch_warnings():
                            warnings.simplefilter("ignore", RuntimeWarning)
                            expected = np.average(values, axis=expected_axis)
                        actual = evaluate(A=values)
                        self.assertEqual(actual.dtype, np.float64)
                        self.assertTrue(actual.flags.owndata)
                        np.testing.assert_allclose(actual, expected, rtol=0, atol=0, equal_nan=True)
        for phrase, array in (
            ("numpy.average axis 2 A", np.array([1., 2.])),
            ("numpy.average axis _3 A", np.ones((2, 3))),
        ):
            with self.subTest(phrase=phrase):
                with self.assertRaisesRegex(ValueError, "axis out of range"):
                    jj.prepare(phrase)(A=array)
        empty_rows = np.zeros((0, 3))
        with self.assertRaisesRegex(ValueError, "division by zero"):
            average_axis_1(A=empty_rows)

    @requires_scipy
    def test_prepared_scipy_special_logsumexp(self):
        from scipy import special

        logsumexp_all = jj.prepare("scipy.special.logsumexp A")
        logsumexp_axis0 = jj.prepare("scipy.special.logsumexp axis 0 A")
        logsumexp_axis_1 = jj.prepare("scipy.special.logsumexp axis _1 A")
        cases = [
            np.array(1.5, dtype=np.float64),
            np.array([], dtype=np.float64),
            np.array([-1., 0., 2.], dtype=np.float64),
            np.arange(12., dtype=np.float64).reshape(3, 4),
        ]
        for array in cases:
            if array.ndim == 0:
                actual = logsumexp_all(A=array)
                expected = special.logsumexp(array)
                self.assertEqual(actual.dtype, np.float64)
                self.assertTrue(actual.flags.owndata)
                np.testing.assert_allclose(actual, expected, rtol=0, atol=0, equal_nan=True)
                continue
            if array.ndim == 1:
                variants = [array]
            else:
                variants = [array, array.T, array[:0], array[:, :0]]
            for values in variants:
                for axis, evaluate, expected_axis in (
                    (None, logsumexp_all, None),
                    (0, logsumexp_axis0, 0),
                    (-1, logsumexp_axis_1, -1),
                ):
                    with self.subTest(shape=values.shape, axis=axis):
                        if expected_axis is None and values.size == 0 and values.ndim >= 2:
                            actual = evaluate(A=values)
                            self.assertEqual(actual.dtype, np.float64)
                            self.assertTrue(actual.flags.owndata)
                            np.testing.assert_allclose(
                                actual, -np.inf, rtol=0, atol=0, equal_nan=True
                            )
                            continue
                        expected = special.logsumexp(values, axis=expected_axis)
                        actual = evaluate(A=values)
                        self.assertEqual(actual.dtype, np.float64)
                        self.assertTrue(actual.flags.owndata)
                        np.testing.assert_allclose(actual, expected, rtol=0, atol=0, equal_nan=True)
        empty_two_by_zero = np.zeros((2, 0), dtype=np.float64)
        empty_zero_by_three = np.zeros((0, 3), dtype=np.float64)
        np.testing.assert_allclose(
            logsumexp_axis_1(A=empty_two_by_zero),
            special.logsumexp(empty_two_by_zero, axis=-1),
            rtol=0,
            atol=0,
            equal_nan=True,
        )
        np.testing.assert_allclose(
            logsumexp_axis0(A=empty_zero_by_three),
            special.logsumexp(empty_zero_by_three, axis=0),
            rtol=0,
            atol=0,
            equal_nan=True,
        )
        for phrase, array in (
            ("scipy.special.logsumexp axis 2 A", np.array([1., 2.])),
            ("scipy.special.logsumexp axis _3 A", np.ones((2, 3))),
        ):
            with self.subTest(phrase=phrase):
                with self.assertRaisesRegex(ValueError, "axis out of range"):
                    jj.prepare(phrase)(A=array)
        with self.subTest(phrase="A scipy.special.logsumexp B"):
            with self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
                jj.prepare("A scipy.special.logsumexp B")

    @requires_scipy
    def test_prepared_scipy_special_softmax(self):
        from scipy import special

        softmax_all = jj.prepare("scipy.special.softmax A")
        softmax_axis0 = jj.prepare("scipy.special.softmax axis 0 A")
        softmax_axis_1 = jj.prepare("scipy.special.softmax axis _1 A")
        cases = [
            np.array(1.5, dtype=np.float64),
            np.array([-1., 0., 2.], dtype=np.float64),
            np.arange(12., dtype=np.float64).reshape(3, 4),
        ]
        for array in cases:
            if array.ndim == 0:
                actual = softmax_all(A=array)
                expected = special.softmax(array)
                self.assertEqual(actual.dtype, np.float64)
                self.assertTrue(actual.flags.owndata)
                np.testing.assert_allclose(actual, expected, rtol=0, atol=0, equal_nan=True)
                continue
            if array.ndim == 1:
                variants = [array]
            else:
                variants = [array, array.T]
            for values in variants:
                for axis, evaluate, expected_axis in (
                    (None, softmax_all, None),
                    (0, softmax_axis0, 0),
                    (-1, softmax_axis_1, -1),
                ):
                    with self.subTest(shape=values.shape, axis=axis):
                        expected = special.softmax(values, axis=expected_axis)
                        actual = evaluate(A=values)
                        self.assertEqual(actual.dtype, np.float64)
                        self.assertTrue(actual.flags.owndata)
                        np.testing.assert_allclose(actual, expected, rtol=0, atol=0, equal_nan=True)
        for label, lane in (
            ("nan lane", np.array([1., np.nan, 2.], dtype=np.float64)),
            ("positive infinity lane", np.array([1., np.inf, 2.], dtype=np.float64)),
            ("all negative infinity lane", np.array([-np.inf, -np.inf], dtype=np.float64)),
        ):
            with self.subTest(case=label):
                expected = special.softmax(lane)
                actual = softmax_all(A=lane)
                self.assertTrue(actual.flags.owndata)
                np.testing.assert_allclose(actual, expected, rtol=0, atol=0, equal_nan=True)
                self.assertTrue(np.isnan(actual).all())
        empty_vector = np.array([], dtype=np.float64)
        empty_two_by_zero = np.zeros((2, 0), dtype=np.float64)
        empty_zero_by_three = np.zeros((0, 3), dtype=np.float64)
        empty_two_by_zero_matrix = np.zeros((0, 0), dtype=np.float64)
        for evaluate in (softmax_all,):
            with self.subTest(shape=empty_vector.shape, evaluate="all"):
                with self.assertRaisesRegex(ValueError, "softmax requires a nonempty reduction axis"):
                    evaluate(A=empty_vector)
        with self.subTest(shape=empty_two_by_zero.shape, axis=-1):
            with self.assertRaisesRegex(ValueError, "softmax requires a nonempty reduction axis"):
                softmax_axis_1(A=empty_two_by_zero)
        with self.subTest(shape=empty_zero_by_three.shape, axis=0):
            with self.assertRaisesRegex(ValueError, "softmax requires a nonempty reduction axis"):
                softmax_axis0(A=empty_zero_by_three)
        with self.subTest(shape=empty_two_by_zero_matrix.shape, evaluate="all"):
            with self.assertRaisesRegex(ValueError, "softmax requires a nonempty reduction axis"):
                softmax_all(A=empty_two_by_zero_matrix)
        np.testing.assert_allclose(
            softmax_axis_1(A=empty_zero_by_three),
            special.softmax(empty_zero_by_three, axis=-1),
            rtol=0,
            atol=0,
            equal_nan=True,
        )
        self.assertTrue(softmax_axis_1(A=empty_zero_by_three).flags.owndata)
        for phrase, array in (
            ("scipy.special.softmax axis 2 A", np.array([1., 2.])),
            ("scipy.special.softmax axis _3 A", np.ones((2, 3))),
        ):
            with self.subTest(phrase=phrase):
                with self.assertRaisesRegex(ValueError, "axis out of range"):
                    jj.prepare(phrase)(A=array)
        with self.subTest(phrase="A scipy.special.softmax B"):
            with self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
                jj.prepare("A scipy.special.softmax B")

    @requires_scipy
    def test_prepared_scipy_special_log_softmax(self):
        from scipy import special

        log_softmax_all = jj.prepare("scipy.special.log_softmax A")
        log_softmax_axis0 = jj.prepare("scipy.special.log_softmax axis 0 A")
        log_softmax_axis_1 = jj.prepare("scipy.special.log_softmax axis _1 A")
        cases = [
            np.array(1.5, dtype=np.float64),
            np.array([-1., 0., 2.], dtype=np.float64),
            np.arange(12., dtype=np.float64).reshape(3, 4),
        ]
        for array in cases:
            if array.ndim == 0:
                actual = log_softmax_all(A=array)
                expected = special.log_softmax(array)
                self.assertEqual(actual.dtype, np.float64)
                self.assertTrue(actual.flags.owndata)
                np.testing.assert_allclose(actual, expected, rtol=0, atol=0, equal_nan=True)
                self.assertEqual(actual.item(), 0.0)
                continue
            if array.ndim == 1:
                variants = [array]
            else:
                variants = [array, array.T]
            for values in variants:
                for axis, evaluate, expected_axis in (
                    (None, log_softmax_all, None),
                    (0, log_softmax_axis0, 0),
                    (-1, log_softmax_axis_1, -1),
                ):
                    with self.subTest(shape=values.shape, axis=axis):
                        expected = special.log_softmax(values, axis=expected_axis)
                        actual = evaluate(A=values)
                        self.assertEqual(actual.dtype, np.float64)
                        self.assertTrue(actual.flags.owndata)
                        np.testing.assert_allclose(
                            actual, expected, rtol=0, atol=1e-15, equal_nan=True
                        )
        for label, lane in (
            ("nan lane", np.array([1., np.nan, 2.], dtype=np.float64)),
            ("all negative infinity lane", np.array([-np.inf, -np.inf], dtype=np.float64)),
        ):
            with self.subTest(case=label):
                expected = special.log_softmax(lane)
                actual = log_softmax_all(A=lane)
                self.assertTrue(actual.flags.owndata)
                np.testing.assert_allclose(actual, expected, rtol=0, atol=0, equal_nan=True)
                self.assertTrue(np.isnan(actual).all())
        with self.subTest(case="positive infinity lane"):
            lane = np.array([0., np.inf, 1.], dtype=np.float64)
            expected = special.log_softmax(lane)
            actual = log_softmax_all(A=lane)
            self.assertTrue(actual.flags.owndata)
            np.testing.assert_allclose(actual, expected, rtol=0, atol=0, equal_nan=True)
            np.testing.assert_equal(actual[0], -np.inf)
            self.assertTrue(np.isnan(actual[1]))
            np.testing.assert_equal(actual[2], -np.inf)
        empty_vector = np.array([], dtype=np.float64)
        empty_two_by_zero = np.zeros((2, 0), dtype=np.float64)
        empty_zero_by_three = np.zeros((0, 3), dtype=np.float64)
        empty_two_by_zero_matrix = np.zeros((0, 0), dtype=np.float64)
        for evaluate in (log_softmax_all,):
            with self.subTest(shape=empty_vector.shape, evaluate="all"):
                with self.assertRaisesRegex(ValueError, "softmax requires a nonempty reduction axis"):
                    evaluate(A=empty_vector)
        with self.subTest(shape=empty_two_by_zero.shape, axis=-1):
            with self.assertRaisesRegex(ValueError, "softmax requires a nonempty reduction axis"):
                log_softmax_axis_1(A=empty_two_by_zero)
        with self.subTest(shape=empty_zero_by_three.shape, axis=0):
            with self.assertRaisesRegex(ValueError, "softmax requires a nonempty reduction axis"):
                log_softmax_axis0(A=empty_zero_by_three)
        with self.subTest(shape=empty_two_by_zero_matrix.shape, evaluate="all"):
            with self.assertRaisesRegex(ValueError, "softmax requires a nonempty reduction axis"):
                log_softmax_all(A=empty_two_by_zero_matrix)
        np.testing.assert_allclose(
            log_softmax_axis_1(A=empty_zero_by_three),
            special.log_softmax(empty_zero_by_three, axis=-1),
            rtol=0,
            atol=0,
            equal_nan=True,
        )
        self.assertTrue(log_softmax_axis_1(A=empty_zero_by_three).flags.owndata)
        for phrase, array in (
            ("scipy.special.log_softmax axis 2 A", np.array([1., 2.])),
            ("scipy.special.log_softmax axis _3 A", np.ones((2, 3))),
        ):
            with self.subTest(phrase=phrase):
                with self.assertRaisesRegex(ValueError, "axis out of range"):
                    jj.prepare(phrase)(A=array)
        with self.subTest(phrase="A scipy.special.log_softmax B"):
            with self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
                jj.prepare("A scipy.special.log_softmax B")

    def test_prepared_numpy_convolve(self):
        convolve = jj.prepare("A numpy.convolve B")
        signal = np.array([1., 2., 3.], dtype=np.float64)
        kernel = np.array([2., -1.], dtype=np.float64)
        expected = np.convolve(signal, kernel)
        actual = convolve(A=signal, B=kernel)
        self.assertEqual(actual.dtype, np.float64)
        self.assertTrue(actual.flags.owndata)
        np.testing.assert_allclose(actual, expected, rtol=0, atol=0, equal_nan=True)
        np.testing.assert_allclose(actual, [2., 3., 4., -3.], rtol=0, atol=0)

        short = np.array([2., -1.], dtype=np.float64)
        long = np.array([1., 2., 3.], dtype=np.float64)
        expected_swapped = np.convolve(short, long)
        actual_swapped = convolve(A=short, B=long)
        self.assertTrue(actual_swapped.flags.owndata)
        np.testing.assert_allclose(actual_swapped, expected_swapped, rtol=0, atol=0, equal_nan=True)

        empty = np.array([], dtype=np.float64)
        matrix = np.arange(6., dtype=np.float64).reshape(2, 3)
        with self.assertRaisesRegex(ValueError, "nonempty"):
            convolve(A=empty, B=kernel)
        with self.assertRaisesRegex(ValueError, "nonempty"):
            convolve(A=signal, B=empty)
        with self.assertRaisesRegex(ValueError, "one-dimensional"):
            convolve(A=matrix, B=kernel)
        with self.assertRaisesRegex(ValueError, "one-dimensional"):
            convolve(A=signal, B=matrix)
        with self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
            jj.prepare("numpy.convolve A")

    def test_prepared_numpy_correlate(self):
        correlate = jj.prepare("A numpy.correlate B")
        signal = np.array([1., 2., 3.], dtype=np.float64)
        kernel = np.array([2., -1.], dtype=np.float64)
        expected = np.correlate(signal, kernel)
        actual = correlate(A=signal, B=kernel)
        self.assertEqual(actual.dtype, np.float64)
        self.assertTrue(actual.flags.owndata)
        np.testing.assert_allclose(actual, expected, rtol=0, atol=0, equal_nan=True)
        np.testing.assert_allclose(actual, [0., 1.], rtol=0, atol=0)

        short = np.array([2., -1.], dtype=np.float64)
        long = np.array([1., 2., 3.], dtype=np.float64)
        expected_swapped = np.correlate(short, long)
        actual_swapped = correlate(A=short, B=long)
        self.assertTrue(actual_swapped.flags.owndata)
        np.testing.assert_allclose(actual_swapped, expected_swapped, rtol=0, atol=0, equal_nan=True)
        np.testing.assert_allclose(actual_swapped, [1., 0.], rtol=0, atol=0)

        empty = np.array([], dtype=np.float64)
        matrix = np.arange(6., dtype=np.float64).reshape(2, 3)
        with self.assertRaisesRegex(ValueError, "nonempty"):
            correlate(A=empty, B=kernel)
        with self.assertRaisesRegex(ValueError, "nonempty"):
            correlate(A=signal, B=empty)
        with self.assertRaisesRegex(ValueError, "one-dimensional"):
            correlate(A=matrix, B=kernel)
        with self.assertRaisesRegex(ValueError, "one-dimensional"):
            correlate(A=signal, B=matrix)
        with self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
            jj.prepare("numpy.correlate A")

    def test_prepared_matmul(self):
        matmul = jj.prepare("A matmul B")
        left = np.array([[0., 2.], [1., 1.]], dtype=np.float64)
        right = np.array([[1., 2.], [3., 4.]], dtype=np.float64)
        expected = np.matmul(left, right)
        actual = matmul(A=left, B=right)
        self.assertEqual(actual.dtype, np.float64)
        self.assertTrue(actual.flags.owndata)
        np.testing.assert_allclose(actual, expected, rtol=0, atol=0, equal_nan=True)
        np.testing.assert_allclose(actual, [[6., 8.], [4., 6.]], rtol=0, atol=0)

        swapped_left = np.array([[1., 2.], [3., 4.]], dtype=np.float64)
        swapped_right = np.array([[0., 2.], [1., 1.]], dtype=np.float64)
        expected_swapped = np.matmul(swapped_left, swapped_right)
        actual_swapped = matmul(A=swapped_left, B=swapped_right)
        self.assertTrue(actual_swapped.flags.owndata)
        np.testing.assert_allclose(actual_swapped, expected_swapped, rtol=0, atol=0, equal_nan=True)
        np.testing.assert_allclose(actual_swapped, [[2., 4.], [4., 10.]], rtol=0, atol=0)

        wide = np.array([[1., 2., 3.], [4., 5., 6.]], dtype=np.float64)
        column = np.array([[1.], [0.], [1.]], dtype=np.float64)
        expected_rect = np.matmul(wide, column)
        actual_rect = matmul(A=wide, B=column)
        self.assertTrue(actual_rect.flags.owndata)
        np.testing.assert_allclose(actual_rect, expected_rect, rtol=0, atol=0, equal_nan=True)
        self.assertEqual(actual_rect.shape, (2, 1))
        np.testing.assert_allclose(actual_rect, [[4.], [10.]], rtol=0, atol=0)

        vector = np.array([1., 2., 3.], dtype=np.float64)
        with self.assertRaisesRegex(ValueError, "rank-two"):
            matmul(A=vector, B=right)
        with self.assertRaisesRegex(ValueError, "rank-two"):
            matmul(A=left, B=vector)

        bad_left = np.array([[1., 2., 3.], [4., 5., 6.]], dtype=np.float64)
        bad_right = np.array([[1., 2.], [3., 4.]], dtype=np.float64)
        with self.assertRaisesRegex(ValueError, "inner dimensions"):
            matmul(A=bad_left, B=bad_right)

        empty_inner_left = np.zeros((2, 0), dtype=np.float64)
        empty_inner_right = np.zeros((0, 3), dtype=np.float64)
        expected_empty = np.matmul(empty_inner_left, empty_inner_right)
        actual_empty = matmul(A=empty_inner_left, B=empty_inner_right)
        self.assertTrue(actual_empty.flags.owndata)
        np.testing.assert_allclose(actual_empty, expected_empty, rtol=0, atol=0, equal_nan=True)
        self.assertEqual(actual_empty.shape, (2, 3))

        with self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
            jj.prepare("matmul A")

    def test_prepared_solve(self):
        solve = jj.prepare("A solve B")
        left = np.array([[0., 2.], [1., 1.]], dtype=np.float64)
        right = np.array([4., 3.], dtype=np.float64)
        expected = np.linalg.solve(left, right)
        actual = solve(A=left, B=right)
        self.assertEqual(actual.dtype, np.float64)
        self.assertTrue(actual.flags.owndata)
        np.testing.assert_allclose(actual, expected, rtol=0, atol=0, equal_nan=True)
        np.testing.assert_allclose(actual, [1., 2.], rtol=0, atol=0)
        np.testing.assert_array_equal(left, [[0., 2.], [1., 1.]])
        np.testing.assert_array_equal(right, [4., 3.])

        multi_rhs = np.array([[4., 1.], [3., 0.]], dtype=np.float64)
        expected_multi = np.linalg.solve(left, multi_rhs)
        actual_multi = solve(A=left, B=multi_rhs)
        self.assertEqual(actual_multi.shape, (2, 2))
        self.assertTrue(actual_multi.flags.owndata)
        np.testing.assert_allclose(actual_multi, expected_multi, rtol=0, atol=0, equal_nan=True)
        np.testing.assert_allclose(actual_multi, [[1., -0.5], [2., 0.5]], rtol=0, atol=0)
        np.testing.assert_array_equal(left, [[0., 2.], [1., 1.]])
        np.testing.assert_array_equal(multi_rhs, [[4., 1.], [3., 0.]])

        nonsquare = np.array([[1., 2., 3.], [4., 5., 6.]], dtype=np.float64)
        with self.assertRaisesRegex(ValueError, "square"):
            solve(A=nonsquare, B=right)

        mismatch = np.array([1., 2., 3.], dtype=np.float64)
        with self.assertRaisesRegex(ValueError, "leading axis"):
            solve(A=left, B=mismatch)

        singular = np.array([[1., 2.], [2., 4.]], dtype=np.float64)
        with self.assertRaisesRegex(ValueError, "singular"):
            solve(A=singular, B=np.array([3., 6.], dtype=np.float64))

        nan_left = np.array([[1., np.nan], [3., 4.]], dtype=np.float64)
        with self.assertRaisesRegex(ValueError, "finite"):
            solve(A=nan_left, B=right)

        empty_a = np.empty((0, 0), dtype=np.float64)
        empty_b = np.empty(0, dtype=np.float64)
        actual_empty = solve(A=empty_a, B=empty_b)
        self.assertEqual(actual_empty.dtype, np.float64)
        self.assertTrue(actual_empty.flags.owndata)
        np.testing.assert_array_equal(actual_empty, np.linalg.solve(empty_a, empty_b))
        self.assertEqual(actual_empty.shape, (0,))

        with self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
            jj.prepare("solve A")

    def test_prepared_numpy_take(self):
        take = jj.prepare("A numpy.take B")
        unaligned_data = np.ndarray((6,), dtype=np.float64, buffer=bytearray(49), offset=1)
        unaligned_data[:] = np.arange(6.)
        unaligned_indices = np.ndarray((3,), dtype=np.int64, buffer=bytearray(25), offset=1)
        unaligned_indices[:] = [0, -1, 0]
        readonly = np.array([0., -0., np.nan, np.inf, -np.inf, 3.])
        readonly.flags.writeable = False
        readonly_indices = np.array([0, -1], dtype=np.int64)
        readonly_indices.flags.writeable = False
        sources = (
            np.array(-0.), np.arange(6.), np.arange(6.)[::-2],
            np.arange(6.).reshape(2, 3), np.arange(6.).reshape(2, 3).T,
            np.arange(12.).reshape(3, 4)[::-1, ::2],
            np.broadcast_to(np.array(7.), (2, 3)), unaligned_data, readonly,
        )
        indices = (
            np.array(0, dtype=np.int64), np.array(-1, dtype=np.int64),
            np.array([0, -1, 0], dtype=np.int64),
            np.array([[0, -1], [-1, 0]], dtype=np.int64).T,
            np.array([0, -1, 0, -1], dtype=np.int64)[::-2],
            np.broadcast_to(np.array(-1, dtype=np.int64), (2, 3)),
            unaligned_indices, readonly_indices, np.empty((0,), dtype=np.int64),
            np.empty((2, 0), dtype=np.int64), np.empty((0, 3), dtype=np.int64),
        )
        for data in sources:
            before = data.copy()
            for index in indices:
                with self.subTest(shape=data.shape, strides=data.strides,
                                  index_shape=index.shape, index_strides=index.strides):
                    original = index.copy()
                    expected = np.asarray(np.take(data, index))
                    actual = take(B=index, A=data)
                    self.assertEqual(actual.dtype, np.float64)
                    self.assertEqual(actual.shape, expected.shape)
                    self.assertTrue(actual.flags.owndata)
                    self.assertFalse(np.shares_memory(actual, data))
                    self.assertFalse(np.shares_memory(actual, index))
                    np.testing.assert_array_equal(actual.view(np.uint64), expected.view(np.uint64))
                    np.testing.assert_array_equal(index, original)
            np.testing.assert_array_equal(data, before)

    def test_prepared_numpy_take_bounds_and_empty(self):
        take = jj.prepare("A numpy.take B")
        data = np.array([10., 20., 30.])
        np.testing.assert_array_equal(
            take(A=data, B=np.array([-3, -1, 2], dtype=np.int64)),
            np.take(data, [-3, -1, 2]),
        )
        for bad in (-4, 3, 2**53 + 1, -(2**53 + 1), np.iinfo(np.int64).min,
                    np.iinfo(np.int64).max):
            for index in (np.array(bad, dtype=np.int64), np.array([0, bad], dtype=np.int64)):
                with self.subTest(bad=bad, shape=index.shape):
                    with self.assertRaises(IndexError):
                        np.take(data, index)
                    with self.assertRaisesRegex(ValueError, f"index {bad} out of bounds for size 3"):
                        take(A=data, B=index)
        for data in (np.empty(0), np.empty((0, 3)), np.empty((2, 0))):
            for index in (np.empty(0, dtype=np.int64), np.empty((2, 0), dtype=np.int64)):
                actual = take(A=data, B=index)
                expected = np.take(data, index)
                self.assertEqual(actual.shape, expected.shape)
                self.assertTrue(actual.flags.owndata)
                np.testing.assert_array_equal(actual, expected)
            with self.assertRaises(IndexError):
                np.take(data, np.array([0], dtype=np.int64))
            with self.assertRaisesRegex(ValueError, "empty axis"):
                take(A=data, B=np.array([0], dtype=np.int64))
        # A domain error must not poison later evaluations of the callable.
        np.testing.assert_array_equal(take(A=np.array([4.]), B=np.array([0], dtype=np.int64)), [4.])

    def test_prepared_numpy_take_bindings_and_composition(self):
        data = np.array([10., 20., 30.])
        indices = np.array([2, 0, -1], dtype=np.int64)
        take = jj.prepare("values numpy.take positions")
        np.testing.assert_array_equal(take(positions=indices, values=data), np.take(data, indices))
        grouped = jj.prepare("A numpy.take (B)")
        np.testing.assert_array_equal(grouped(A=data, B=indices), np.take(data, indices))
        # Both name positions exceed one byte, including the new typed name.
        padded = jj.prepare(" " * 260 + "values numpy.take positions")
        np.testing.assert_array_equal(padded(positions=indices, values=data), np.take(data, indices))
        with self.assertRaisesRegex(TypeError, "missing positions"):
            take(values=data)
        with self.assertRaisesRegex(TypeError, "unexpected extra"):
            take(values=data, positions=indices, extra=data)
        with self.assertRaises(TypeError):
            take(data, indices)
        with self.assertRaisesRegex(ValueError, "requires both Float64 and Int64"):
            jj.prepare("A numpy.take A")
        with self.assertRaisesRegex(ValueError, "requires both Float64 and Int64"):
            jj.prepare("(A numpy.take B) numpy.take A")
        with self.assertRaises(ValueError):
            jj.prepare("numpy.take A")
        for phrase in ("A numpy.take axis 0 B", "A numpy.take mode wrap B"):
            with self.subTest(phrase=phrase), self.assertRaises(ValueError):
                jj.prepare(phrase)
        keys = np.array([3., 1., 2.])
        np.testing.assert_array_equal(
            jj.prepare("A numpy.take numpy.argsort B")(A=data, B=keys),
            np.take(data, np.argsort(keys, kind="stable")),
        )
        np.testing.assert_array_equal(
            jj.prepare("A numpy.take numpy.argsort A")(A=keys),
            np.take(keys, np.argsort(keys, kind="stable")),
        )
        np.testing.assert_array_equal(
            jj.prepare("numpy.sum A numpy.take B")(A=data, B=indices),
            np.sum(np.take(data, indices)),
        )
        np.testing.assert_array_equal(
            jj.prepare("(A numpy.take B) numpy.add (A numpy.take B)")(A=data, B=indices),
            2 * np.take(data, indices),
        )

    def test_prepared_numpy_take_dtype_and_shape_guards(self):
        take = jj.prepare("A numpy.take B")
        data = np.array([1., 2.])
        indices = np.array([0], dtype=np.int64)
        for dtype in (np.float64, np.float32, np.int32, np.uint64, np.bool_, object,
                      np.dtype(">i8" if sys.byteorder == "little" else "<i8")):
            with self.subTest(index_dtype=dtype), self.assertRaisesRegex(TypeError, "Int64"):
                take(A=data, B=np.zeros(1, dtype=dtype))
        for dtype in (np.int64, np.float32, np.bool_, np.complex128, object,
                      np.dtype(">f8" if sys.byteorder == "little" else "<f8")):
            with self.subTest(data_dtype=dtype), self.assertRaisesRegex(TypeError, "Float64"):
                take(A=np.zeros(2, dtype=dtype), B=indices)
        for value in ([0], 0, array("q", [0])):
            with self.assertRaisesRegex(TypeError, "Int64"):
                take(A=data, B=value)
        for bindings in ({"A": np.zeros((1, 1, 1)), "B": indices},
                         {"A": data, "B": np.zeros((1, 1, 1), dtype=np.int64)}):
            with self.assertRaisesRegex(ValueError, "rank zero, one or two"):
                take(**bindings)
        # Int64 acceptance belongs to a direct take index, not other operands.
        for phrase, bindings in (
            ("numpy.sum A", {"A": indices}),
            ("numpy.argsort A", {"A": indices}),
            ("A numpy.add B", {"A": data, "B": indices}),
            ("A numpy.searchsorted B", {"A": data, "B": indices}),
            ("A numpy.take numpy.argsort B", {"A": data, "B": indices}),
            ("A numpy.take (B numpy.add C)", {"A": data, "B": indices, "C": data}),
        ):
            with self.subTest(phrase=phrase), self.assertRaisesRegex(TypeError, "Float64"):
                jj.prepare(phrase)(**bindings)
        # Computed Float64 indices retain their dtype and are rejected by take.
        with self.assertRaisesRegex(ValueError, "Int64"):
            jj.prepare("A numpy.take numpy.positive B")(A=data, B=data)

    def test_prepared_numpy_take_ownership_and_boundary_copies(self):
        from mojj import _arrays

        take = jj.prepare("A numpy.take B")
        data = np.arange(6.)
        indices = np.array([5, 0, 2], dtype=np.int64)
        steps = [_arrays.Step.NAME, _arrays.Step.NAME_INT64]
        owners, views = _arrays._inputs(np, ["A", "B"], {"A": data, "B": indices}, steps)
        self.assertIs(owners[0], data)
        self.assertIs(owners[1], indices)
        self.assertEqual(views[1].data, indices.ctypes.data)
        for values in (indices[::-1], np.broadcast_to(indices[:1], (4,))):
            owners, views = _arrays._inputs(np, ["A", "B"], {"A": data, "B": values}, steps)
            self.assertFalse(np.shares_memory(owners[1], values))
            self.assertEqual(owners[1].dtype, np.int64)
            np.testing.assert_array_equal(owners[1], values)
        with patch.object(_arrays.ctypes, "memmove", wraps=ctypes.memmove) as copy:
            result = take(A=data, B=indices)
            copy.assert_called_once()
            self.assertEqual(copy.call_args.args[0], result.ctypes.data)
            self.assertEqual(copy.call_args.args[2], result.nbytes)
        refs = weakref.ref(data), weakref.ref(indices)
        del owners, views
        data[:] = -100.
        indices[:] = 0
        del data, indices, values
        gc.collect()
        self.assertIsNone(refs[0]())
        self.assertIsNone(refs[1]())
        np.testing.assert_array_equal(result, [5., 0., 2.])
        result[0] = 99.
        self.assertEqual(result[0], 99.)

    def test_prepared_numpy_take_matches_eager_bits_and_aliasing(self):
        direct = jj.prepare("A numpy.take B")
        eager = jj.prepare("numpy.positive (A numpy.take B)")
        bits = np.array([0, 0x8000000000000000, 0x7ff0000000000001,
                         0xfff8000000000023, 0x7ff0000000000000,
                         0xfff0000000000000], dtype=np.uint64)
        matrix = bits.view(np.float64).reshape(2, 3)
        for data in (matrix, matrix.T, matrix[::-1, ::-1]):
            for indices in (np.array(-1, dtype=np.int64),
                            np.array([[0, -1], [-data.size, 2]], dtype=np.int64),
                            np.empty((2, 0), dtype=np.int64)):
                expected = np.asarray(np.take(data, indices))
                for function in (direct, eager):
                    with self.subTest(shape=data.shape, strides=data.strides, index_shape=indices.shape):
                        actual = function(A=data, B=indices)
                        self.assertEqual(actual.shape, indices.shape)
                        np.testing.assert_array_equal(actual.view(np.uint64), expected.view(np.uint64))
                        self.assertTrue(actual.flags.owndata)
                        self.assertFalse(np.shares_memory(actual, data))
        # Data and indices can alias the same allocation under different dtypes.
        # Neither reading nor an OOB failure may write through either operand.
        storage = np.array([0, -1, 1, 0], dtype=np.int64)
        data, indices = storage.view(np.float64), storage[:2]
        expected = np.take(data, indices)
        original = storage.copy()
        data.flags.writeable = indices.flags.writeable = False
        for _ in range(3):
            with self.assertRaisesRegex(ValueError, "out of bounds"):
                direct(A=data, B=np.array(np.iinfo(np.int64).min, dtype=np.int64))
            actual = direct(A=data, B=indices)
            np.testing.assert_array_equal(actual.view(np.uint64), expected.view(np.uint64))
            np.testing.assert_array_equal(storage, original)
            self.assertFalse(np.shares_memory(actual, storage))
        storage[:] = 0
        np.testing.assert_array_equal(actual.view(np.uint64), expected.view(np.uint64))

    def test_prepared_numpy_take_along_axis(self):
        along = jj.prepare("A numpy.take_along_axis B")
        along0 = jj.prepare("A numpy.take_along_axis axis 0 B")
        along_last = jj.prepare("A numpy.take_along_axis axis _1 B")
        along1 = jj.prepare("A numpy.take_along_axis axis 1 B")
        along_first = jj.prepare("A numpy.take_along_axis axis _2 B")
        unaligned_data = np.ndarray((6,), dtype=np.float64, buffer=bytearray(49), offset=1)
        unaligned_data[:] = np.arange(6.)
        unaligned_indices = np.ndarray((3,), dtype=np.int64, buffer=bytearray(25), offset=1)
        unaligned_indices[:] = [0, 1, 0]
        readonly = np.array([0., -0., np.nan, np.inf, -np.inf, 3.])
        readonly.flags.writeable = False
        sources = (
            np.arange(6.), np.arange(6.).reshape(2, 3), np.arange(6.).reshape(2, 3).T,
            np.arange(12.).reshape(3, 4)[::-1, ::2],
            np.broadcast_to(np.array(7.), (2, 3)), unaligned_data, readonly,
        )
        indices = (
            np.array(0, dtype=np.int64), np.array(-1, dtype=np.int64),
            np.array([0, 1, 0], dtype=np.int64),
            np.array([[0, -1], [-1, 0]], dtype=np.int64),
            np.broadcast_to(np.array(1, dtype=np.int64), (2, 3)),
            unaligned_indices, np.empty((0,), dtype=np.int64),
            np.empty((2, 0), dtype=np.int64), np.empty((0, 3), dtype=np.int64),
        )
        for data in sources:
            before = data.copy()
            rank = data.ndim
            axis_cases = ((along, -1), (along0, 0), (along_last, -1))
            if rank == 2:
                axis_cases += ((along1, 1), (along_first, -2))
            for index in indices:
                if index.ndim != rank:
                    continue
                for fn, axis in axis_cases:
                    with self.subTest(shape=data.shape, index_shape=index.shape, axis=axis):
                        original = index.copy()
                        try:
                            expected = np.take_along_axis(data, index, axis=axis)
                        except (IndexError, ValueError):
                            with self.assertRaises(ValueError):
                                fn(A=data, B=index)
                            continue
                        actual = fn(A=data, B=index)
                        self.assertEqual(actual.dtype, np.float64)
                        self.assertEqual(actual.shape, expected.shape)
                        self.assertTrue(actual.flags.owndata)
                        self.assertFalse(np.shares_memory(actual, data))
                        self.assertFalse(np.shares_memory(actual, index))
                        np.testing.assert_array_equal(actual.view(np.uint64), expected.view(np.uint64))
                        np.testing.assert_array_equal(index, original)
            np.testing.assert_array_equal(data, before)

    def test_prepared_numpy_take_along_axis_borrowed_boundary_and_owned_result(self):
        from mojj import _arrays

        text = "A numpy.take_along_axis B"
        direct = jj.prepare(text)
        eager = jj.prepare("numpy.transpose numpy.transpose (" + text + ")")
        words = np.array([0, 0x8000000000000000, 0x7ff0000000000059,
                          0xfff8000000000023, 0x7ff0000000000000,
                          0xfff0000000000000], dtype=np.uint64)
        data = words.view(np.float64).reshape(2, 3)
        indices = np.array([[0, -1]], dtype=np.int64)
        steps = [_arrays.Step.NAME, _arrays.Step.NAME_INT64]
        owners, views = _arrays._inputs(np, ["A", "B"], {"A": data, "B": indices}, steps)
        self.assertIs(owners[0], data)
        self.assertIs(owners[1], indices)
        self.assertEqual(views[1].data, indices.ctypes.data)
        expected = np.take_along_axis(data, indices, axis=-1)
        for fn in (direct, eager):
            with patch.object(_arrays.ctypes, "memmove", wraps=ctypes.memmove) as copy:
                result = fn(A=data, B=indices)
                copy.assert_called_once()
                self.assertEqual(copy.call_args.args[0], result.ctypes.data)
                self.assertEqual(copy.call_args.args[2], result.nbytes)
            np.testing.assert_array_equal(result.view(np.uint64), expected.view(np.uint64))
            self.assertTrue(result.flags.owndata)
            self.assertFalse(np.shares_memory(result, data))
            self.assertFalse(np.shares_memory(result, indices))
        # The two input descriptors can view the same allocation with different
        # dtypes. Neither successful gather nor a bounds failure may modify it.
        storage = np.array([[0, -1, 1], [0, 0, -1]], dtype=np.int64)
        data, indices = storage.view(np.float64), storage[:1]
        original = storage.copy()
        expected = np.take_along_axis(data, indices, axis=-1)
        for fn in (direct, eager):
            with self.assertRaisesRegex(ValueError, "out of bounds"):
                fn(A=data, B=np.full((1, 1), np.iinfo(np.int64).max, dtype=np.int64))
            result = fn(A=data, B=indices)
            np.testing.assert_array_equal(result.view(np.uint64), expected.view(np.uint64))
            np.testing.assert_array_equal(storage, original)
        storage[:] = 0
        np.testing.assert_array_equal(result.view(np.uint64), expected.view(np.uint64))

    def test_prepared_numpy_take_along_axis_argsort_and_bounds(self):
        along = jj.prepare("A numpy.take_along_axis B")
        along_sort = jj.prepare("A numpy.take_along_axis numpy.argsort B")
        along_axis_sort = jj.prepare("A numpy.take_along_axis axis 0 (numpy.argsort axis 0 B)")
        data = np.array([[3., 1., 2.], [6., 5., 4.]])
        keys = np.array([[3., 1., 2.], [2., 3., 1.]])
        np.testing.assert_array_equal(
            along_sort(A=data, B=keys),
            np.take_along_axis(data, np.argsort(keys, axis=-1, kind="stable"), axis=-1),
        )
        np.testing.assert_array_equal(
            along_axis_sort(A=data, B=keys),
            np.take_along_axis(data, np.argsort(keys, axis=0, kind="stable"), axis=0),
        )
        lane = np.array([10., 20., 30.])
        for bad in (3, -4, 2**53 + 1, -(2**53 + 1), np.iinfo(np.int64).min, np.iinfo(np.int64).max):
            idx = np.array([0, bad], dtype=np.int64)
            with self.subTest(bad=bad):
                with self.assertRaises(IndexError):
                    np.take_along_axis(lane, idx, axis=-1)
                with self.assertRaisesRegex(ValueError, f"index {bad} out of bounds"):
                    along(A=lane, B=idx)
        for data, index in (
            (np.empty((0, 3)), np.empty((0, 3), dtype=np.int64)),
            (np.empty((2, 0)), np.empty((2, 0), dtype=np.int64)),
        ):
            actual = along(A=data, B=index)
            expected = np.take_along_axis(data, index, axis=-1)
            self.assertEqual(actual.shape, expected.shape)
            np.testing.assert_array_equal(actual, expected)
        np.testing.assert_array_equal(along(A=np.array([4.]), B=np.array([0], dtype=np.int64)), [4.])

    def test_prepared_numpy_take_along_axis_guards(self):
        data = np.array([1., 2.])
        indices = np.array([0], dtype=np.int64)
        take = jj.prepare("A numpy.take B")
        along = jj.prepare("A numpy.take_along_axis B")
        with self.assertRaisesRegex(ValueError, "axis out of range"):
            along(A=np.array(5.0), B=np.array(0, dtype=np.int64))
        for dtype in (np.float64, np.float32, np.int32, object):
            with self.subTest(index_dtype=dtype), self.assertRaisesRegex(TypeError, "Int64"):
                along(A=data, B=np.zeros(1, dtype=dtype))
        for bindings in ({"A": np.zeros((1, 1, 1)), "B": indices},
                         {"A": data, "B": np.zeros((1, 1, 1), dtype=np.int64)}):
            with self.assertRaisesRegex(ValueError, "rank zero, one or two"):
                along(**bindings)
        with self.assertRaisesRegex(ValueError, "requires both Float64 and Int64"):
            jj.prepare("A numpy.take_along_axis A")
        for phrase in ("numpy.take_along_axis A", "A numpy.take_along_axis mode wrap B"):
            with self.subTest(phrase=phrase), self.assertRaises(ValueError):
                jj.prepare(phrase)
        with self.assertRaisesRegex(ValueError, "axis out of range"):
            jj.prepare("A numpy.take_along_axis axis 2 B")(A=data, B=indices)
        np.testing.assert_array_equal(
            along(A=data, B=indices),
            np.take_along_axis(data, indices, axis=-1),
        )
        np.testing.assert_array_equal(take(A=data, B=indices), np.take(data, indices))

    def test_prepared_numpy_searchsorted(self):
        searchsorted = jj.prepare("A numpy.searchsorted B")
        sorted_vec = np.array([1, 2, 2, 3], dtype=np.float64)
        keys = np.array([2, 3], dtype=np.float64)
        expected = np.searchsorted(sorted_vec, keys, side="left")
        actual = searchsorted(A=sorted_vec, B=keys)
        self.assertEqual(actual.dtype, np.int64)
        self.assertTrue(actual.flags.owndata)
        np.testing.assert_array_equal(actual, expected)
        np.testing.assert_array_equal(actual, [1, 3])
        np.testing.assert_array_equal(
            np.searchsorted(sorted_vec, keys, side="right"), [3, 4]
        )

        scalar = searchsorted(A=sorted_vec, B=np.array(2., dtype=np.float64))
        self.assertEqual(scalar.dtype, np.int64)
        self.assertEqual(scalar.shape, ())
        self.assertEqual(int(scalar), 1)

        empty = np.array([], dtype=np.float64)
        zero = searchsorted(A=empty, B=np.array(0., dtype=np.float64))
        self.assertEqual(int(zero), 0)

        matrix = np.arange(6., dtype=np.float64).reshape(2, 3)
        with self.assertRaisesRegex(ValueError, "one-dimensional"):
            searchsorted(A=matrix, B=keys)
        with self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
            jj.prepare("numpy.searchsorted A")

    def test_prepared_numpy_gradient(self):
        gradient = jj.prepare("numpy.gradient A")
        square = np.array([0., 1., 4., 9.], dtype=np.float64)
        expected = np.gradient(square)
        actual = gradient(A=square)
        self.assertEqual(actual.dtype, np.float64)
        self.assertTrue(actual.flags.owndata)
        np.testing.assert_allclose(actual, expected, rtol=0, atol=0, equal_nan=True)
        np.testing.assert_allclose(actual, [1., 2., 4., 5.], rtol=0, atol=0)

        pair = np.array([1., 2.], dtype=np.float64)
        np.testing.assert_allclose(gradient(A=pair), np.gradient(pair), rtol=0, atol=0)
        np.testing.assert_allclose(gradient(A=pair), [1., 1.], rtol=0, atol=0)

        with self.assertRaisesRegex(ValueError, "at least"):
            gradient(A=np.array([0.], dtype=np.float64))
        matrix = np.arange(6., dtype=np.float64).reshape(2, 3)
        with self.assertRaisesRegex(ValueError, "one-dimensional"):
            gradient(A=matrix)
        with self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
            jj.prepare("A numpy.gradient B")

    def test_prepared_numpy_flipud(self):
        flipud = jj.prepare("numpy.flipud A")
        matrix = np.array([[1., 2., 3.], [4., 5., 6.]], dtype=np.float64)
        expected = np.flipud(matrix)
        self.assertEqual(expected.flat[0], 4.)
        actual = flipud(A=matrix)
        self.assertEqual(actual.dtype, np.float64)
        self.assertTrue(actual.flags.owndata)
        np.testing.assert_array_equal(actual, expected)

        vector = np.array([1., 2., 3.], dtype=np.float64)
        np.testing.assert_array_equal(flipud(A=vector), np.flipud(vector))
        np.testing.assert_array_equal(flipud(A=vector), [3., 2., 1.])

        with self.assertRaisesRegex(ValueError, "axis out of range"):
            flipud(A=np.array(1., dtype=np.float64))
        with self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
            jj.prepare("A numpy.flipud B")

    def test_prepared_numpy_fliplr(self):
        fliplr = jj.prepare("numpy.fliplr A")
        matrix = np.array([[1., 2., 3.], [4., 5., 6.]], dtype=np.float64)
        expected = np.fliplr(matrix)
        self.assertEqual(expected.flat[0], 3.)
        actual = fliplr(A=matrix)
        self.assertEqual(actual.dtype, np.float64)
        self.assertTrue(actual.flags.owndata)
        np.testing.assert_array_equal(actual, expected)

        with self.assertRaisesRegex(ValueError, "axis out of range"):
            fliplr(A=np.array([1., 2., 3.], dtype=np.float64))
        with self.assertRaisesRegex(ValueError, "axis out of range"):
            fliplr(A=np.array(1., dtype=np.float64))
        with self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
            jj.prepare("A numpy.fliplr B")

    def test_prepared_numpy_transpose(self):
        transpose = jj.prepare("numpy.transpose A")
        matrix = np.array([[1., 2., 3.], [4., 5., 6.]], dtype=np.float64)
        expected = np.transpose(matrix)
        self.assertEqual(expected.flat[0], 1.)
        actual = transpose(A=matrix)
        self.assertEqual(actual.dtype, np.float64)
        self.assertTrue(actual.flags.owndata)
        np.testing.assert_array_equal(actual, expected)

        vector = np.array([9., 17.], dtype=np.float64)
        np.testing.assert_array_equal(transpose(A=vector), np.transpose(vector))
        np.testing.assert_array_equal(transpose(A=vector), [9., 17.])

        scalar = np.array(7., dtype=np.float64)
        np.testing.assert_array_equal(transpose(A=scalar), np.transpose(scalar))

        self.assertEqual(
            np.transpose(np.empty((2, 0, 3), dtype=np.float64)).shape, (3, 0, 2)
        )

        empty = np.empty((2, 0), dtype=np.float64)
        np.testing.assert_array_equal(transpose(A=empty), np.transpose(empty))
        self.assertEqual(transpose(A=empty).shape, (0, 2))

        with self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
            jj.prepare("A numpy.transpose B")

    def test_prepared_diagonal(self):
        diagonal = jj.prepare("diagonal A")
        matrix = np.array([[1., 2., 3.], [4., 5., 6.]], dtype=np.float64)
        expected = np.diagonal(matrix)
        self.assertEqual(expected.flat[0], 1.)
        self.assertEqual(list(expected), [1., 5.])
        actual = diagonal(A=matrix)
        self.assertEqual(actual.dtype, np.float64)
        self.assertTrue(actual.flags.owndata)
        np.testing.assert_array_equal(actual, expected)

        tall = np.array([[1., 2.], [3., 4.], [5., 6.]], dtype=np.float64)
        np.testing.assert_array_equal(diagonal(A=tall), np.diagonal(tall))
        np.testing.assert_array_equal(diagonal(A=tall), [1., 4.])

        with self.assertRaisesRegex(ValueError, "rank-two"):
            diagonal(A=np.array([1., 2., 3.], dtype=np.float64))
        with self.assertRaisesRegex(ValueError, "rank-two"):
            diagonal(A=np.array(1., dtype=np.float64))

        empty_rows = np.empty((2, 0), dtype=np.float64)
        empty_cols = np.empty((0, 3), dtype=np.float64)
        np.testing.assert_array_equal(diagonal(A=empty_rows), np.diagonal(empty_rows))
        np.testing.assert_array_equal(diagonal(A=empty_cols), np.diagonal(empty_cols))
        self.assertEqual(diagonal(A=empty_rows).shape, (0,))
        self.assertEqual(diagonal(A=empty_cols).shape, (0,))

        with self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
            jj.prepare("A diagonal B")

    @requires_scipy
    def test_prepared_scipy_integrate_simpson(self):
        from scipy import integrate

        simpson = integrate.simpson
        integrate_default = jj.prepare("scipy.integrate.simpson A")
        integrate_axis0 = jj.prepare("scipy.integrate.simpson axis 0 A")
        integrate_axis_1 = jj.prepare("scipy.integrate.simpson axis _1 A")

        vector = np.array([1., 2., 3., 4.], dtype=np.float64)
        actual = integrate_default(A=vector)
        self.assertEqual(actual.dtype, np.float64)
        self.assertTrue(actual.flags.owndata)
        np.testing.assert_allclose(actual, simpson(vector, dx=1.0))
        self.assertEqual(actual.item(), 7.5)

        cubic = np.array([0., 1., 8., 27., 64.], dtype=np.float64)
        np.testing.assert_allclose(integrate_default(A=cubic), simpson(cubic, dx=1.0))
        self.assertEqual(integrate_default(A=cubic).item(), 64.)

        matrix = np.array([[1., 2.], [3., 4.]], dtype=np.float64)
        for evaluate, axis in (
            (integrate_default, -1),
            (integrate_axis_1, -1),
            (integrate_axis0, 0),
        ):
            with self.subTest(axis=axis):
                actual = evaluate(A=matrix)
                self.assertEqual(actual.dtype, np.float64)
                self.assertTrue(actual.flags.owndata)
                np.testing.assert_allclose(actual, simpson(matrix, axis=axis, dx=1.0))
        np.testing.assert_allclose(integrate_default(A=matrix), [1.5, 3.5])
        np.testing.assert_allclose(integrate_axis_1(A=matrix), [1.5, 3.5])
        np.testing.assert_allclose(integrate_axis0(A=matrix), [2., 3.])

        with self.assertRaisesRegex(ValueError, "axis out of range"):
            integrate_default(A=np.array(1., dtype=np.float64))
        with self.assertRaisesRegex(ValueError, "at least one sample"):
            integrate_default(A=np.array([], dtype=np.float64))

        for phrase in (
            "scipy.integrate.simpson axis 2 A",
            "scipy.integrate.simpson axis _3 A",
        ):
            with self.subTest(phrase=phrase):
                with self.assertRaisesRegex(ValueError, "axis out of range"):
                    jj.prepare(phrase)(A=matrix)
        with self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
            jj.prepare("A scipy.integrate.simpson B")

    @requires_scipy
    def test_prepared_scipy_integrate_cumulative_trapezoid(self):
        from scipy import integrate

        cumulative_trapezoid = integrate.cumulative_trapezoid
        integrate_default = jj.prepare("scipy.integrate.cumulative_trapezoid A")
        integrate_axis0 = jj.prepare("scipy.integrate.cumulative_trapezoid axis 0 A")
        integrate_axis_1 = jj.prepare("scipy.integrate.cumulative_trapezoid axis _1 A")

        vector = np.array([1., 5., -2., 4.], dtype=np.float64)
        actual = integrate_default(A=vector)
        self.assertEqual(actual.dtype, np.float64)
        self.assertTrue(actual.flags.owndata)
        np.testing.assert_allclose(actual, cumulative_trapezoid(vector, dx=1.0))
        self.assertEqual(actual.shape, (3,))
        np.testing.assert_allclose(actual, [3., 4.5, 5.5])

        panel = np.array([[1., -1.], [5., -5.], [-2., 2.], [4., -4.]], dtype=np.float64)
        for evaluate, axis in (
            (integrate_default, -1),
            (integrate_axis_1, -1),
        ):
            with self.subTest(axis=axis):
                actual = evaluate(A=panel)
                self.assertEqual(actual.dtype, np.float64)
                self.assertTrue(actual.flags.owndata)
                self.assertEqual(actual.shape, (4, 1))
                np.testing.assert_allclose(actual, cumulative_trapezoid(panel, axis=axis, dx=1.0))
                np.testing.assert_allclose(actual, [[0.], [0.], [0.], [0.]])

        actual = integrate_axis0(A=panel)
        self.assertEqual(actual.dtype, np.float64)
        self.assertTrue(actual.flags.owndata)
        self.assertEqual(actual.shape, (3, 2))
        np.testing.assert_allclose(actual, cumulative_trapezoid(panel, axis=0, dx=1.0))
        np.testing.assert_allclose(actual, [[3., -3.], [4.5, -4.5], [5.5, -5.5]])

        one_sample = np.array([[13.]], dtype=np.float64)
        actual = integrate_axis0(A=one_sample)
        self.assertEqual(actual.shape, (0, 1))
        np.testing.assert_allclose(actual, cumulative_trapezoid(one_sample, axis=0, dx=1.0))

        with self.assertRaisesRegex(ValueError, "axis out of range"):
            integrate_default(A=np.array(1., dtype=np.float64))
        with self.assertRaisesRegex(ValueError, "at least one"):
            integrate_default(A=np.array([], dtype=np.float64))

        for phrase in (
            "scipy.integrate.cumulative_trapezoid axis 2 A",
            "scipy.integrate.cumulative_trapezoid axis _3 A",
        ):
            with self.subTest(phrase=phrase):
                with self.assertRaisesRegex(ValueError, "axis out of range"):
                    jj.prepare(phrase)(A=panel)
        with self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
            jj.prepare("A scipy.integrate.cumulative_trapezoid B")

    def test_prepared_numpy_trapezoid(self):
        matrix = np.array([[1., 3., 8.], [-2., 4., -5.]])
        for name in ("numpy.trapezoid", "scipy.integrate.trapezoid"):
            for modifier, axis in (("", -1), (" axis 0", 0), (" axis 1", 1),
                                   (" axis _1", -1), (" axis _2", -2)):
                evaluate = jj.prepare(f"{name}{modifier} A")
                for values in (matrix, matrix.T, matrix[::-1, ::-1], matrix[:0],
                               matrix[:, :0], np.array([[np.nan]])):
                    with self.subTest(name=name, axis=modifier, shape=values.shape):
                        actual = evaluate(A=values)
                        expected = np.trapezoid(values, axis=axis)
                        self.assertEqual(actual.dtype, np.float64)
                        self.assertTrue(actual.flags.owndata)
                        np.testing.assert_array_equal(actual.view(np.uint64), expected.view(np.uint64))
            evaluate = jj.prepare(f"{name} A")
            for values in (matrix[0], matrix[0, :0], np.array([np.nan])):
                actual = evaluate(A=values)
                self.assertEqual(np.shape(actual), ())
                np.testing.assert_array_equal(np.float64(actual).view(np.uint64),
                                              np.trapezoid(values).view(np.uint64))
            with self.assertRaisesRegex(ValueError, "axis out of range"):
                evaluate(A=np.array(1.))
            with self.assertRaises(ValueError):
                evaluate(A=matrix[None])
            with self.assertRaises(TypeError):
                evaluate(A=matrix.astype(np.float32))
            for invalid in ("2", "_3"):
                with self.assertRaisesRegex(ValueError, "axis out of range"):
                    jj.prepare(f"{name} axis {invalid} A")(A=matrix)
            with self.assertRaisesRegex(ValueError, "unsupported scientific operation"):
                jj.prepare(f"A {name} B")

    @requires_scipy
    def test_prepared_scipy_trapezoid_reference(self):
        from scipy.integrate import trapezoid

        values = np.array([[3., 5., -1.], [7., 2., 4.]])
        actual = jj.prepare("scipy.integrate.trapezoid axis 0 A")(A=values)
        np.testing.assert_array_equal(actual, trapezoid(values, axis=0))

    def test_prepared_numpy_average_weighted(self):
        average_all = jj.prepare("A numpy.average B")
        average_axis0 = jj.prepare("A numpy.average axis 0 B")
        average_axis_1 = jj.prepare("A numpy.average axis _1 B")
        matrix = np.arange(12., dtype=np.float64).reshape(3, 4)
        full = np.arange(12., dtype=np.float64).reshape(3, 4) + 1.
        row_weights = np.array([1., 2., 3., 4.], dtype=np.float64)
        col_weights = np.array([1., 2., 3.], dtype=np.float64)
        for data, weights, evaluate, axis in (
            (matrix, full, average_all, None),
            (matrix, row_weights, average_axis_1, -1),
            (matrix, col_weights, average_axis0, 0),
        ):
            with self.subTest(shape=data.shape, axis=axis):
                with warnings.catch_warnings():
                    warnings.simplefilter("ignore", RuntimeWarning)
                    expected = np.average(data, axis=axis, weights=weights)
                actual = evaluate(A=data, B=weights)
                self.assertEqual(actual.dtype, np.float64)
                self.assertTrue(actual.flags.owndata)
                np.testing.assert_allclose(actual, expected, rtol=0, atol=0, equal_nan=True)
        vector = np.array([1., 2., 3., 4.], dtype=np.float64)
        same_shape = np.array([1., 1., 1., 2.], dtype=np.float64)
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", RuntimeWarning)
            expected = np.average(vector, weights=same_shape)
        actual = average_all(A=vector, B=same_shape)
        self.assertTrue(actual.flags.owndata)
        np.testing.assert_allclose(actual, expected, rtol=0, atol=0, equal_nan=True)
        with self.assertRaisesRegex(ValueError, "weight shape"):
            average_axis0(A=matrix, B=row_weights)
        with self.assertRaisesRegex(ValueError, "weights sum to zero"):
            average_all(A=np.array([1., 2.]), B=np.array([1., -1.]))
        for phrase, array in (
            ("A numpy.average axis 2 B", matrix),
            ("A numpy.average axis _3 B", matrix),
        ):
            with self.subTest(phrase=phrase):
                with self.assertRaisesRegex(ValueError, "axis out of range"):
                    jj.prepare(phrase)(A=array, B=full)

    def test_prepared_numpy_flip(self):
        flip_all = jj.prepare("numpy.flip A")
        flip_axis0 = jj.prepare("numpy.flip axis 0 A")
        flip_axis_1 = jj.prepare("numpy.flip axis _1 A")
        cases = [
            np.array(-0.),
            np.array([-0., float("nan"), 1.5, 2.]),
            np.arange(12., dtype=np.float64).reshape(3, 4),
        ]
        for array in cases:
            if array.ndim == 0:
                variants = [array]
            elif array.ndim == 1:
                variants = [array, array[:0]]
            else:
                variants = [array, array.T, array[:0], array[:, :0]]
            for values in variants:
                for axis, evaluate, expected_axis in (
                    (None, flip_all, None),
                    (0, flip_axis0, 0),
                    (-1, flip_axis_1, -1),
                ):
                    with self.subTest(shape=values.shape, axis=axis):
                        try:
                            expected = np.flip(values, axis=expected_axis)
                        except np.exceptions.AxisError:
                            with self.assertRaises(ValueError):
                                evaluate(A=values)
                            continue
                        actual = evaluate(A=values)
                        self.assertEqual(actual.dtype, np.float64)
                        self.assertTrue(actual.flags.owndata)
                        np.testing.assert_array_equal(actual.view(np.uint64), expected.view(np.uint64))
        for phrase, array in (
            ("numpy.flip axis 2 A", np.array([1., 2.])),
            ("numpy.flip axis _3 A", np.ones((2, 3))),
        ):
            with self.subTest(phrase=phrase):
                with self.assertRaisesRegex(ValueError, "axis out of range"):
                    jj.prepare(phrase)(A=array)

    def test_prepared_array_names_and_expression_order(self):
        values = np.array([[3., 5., 9.], [1., 2., 4.]])
        fn = jj.prepare("(numpy.sum axis 0 samples) numpy.add (numpy.diff weights)")
        weights = np.array([5., 2., 3., 1.])
        np.testing.assert_array_equal(fn(samples=values, weights=weights), [1., 8., 11.])
        twice = jj.prepare("samples numpy.add samples")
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
