"""Compiled square and mean, and runtime-prepared phrases over Float64 data.

Calls run compiled Mojj in this Python process.
NumPy is optional. See python/README.md for the supported local installation.
"""
from __future__ import annotations

import ctypes
import sys
from collections.abc import Callable
from typing import NamedTuple

from . import _arrays, _native, _prepared
from ._native import Operation as _Operation

__all__ = ["square", "mean", "prepare"]


class _Input(NamedTuple):
    storage: ctypes.Array
    scalar: bool
    numpy: object | None


_MAX_VALUES = sys.maxsize // ctypes.sizeof(ctypes.c_double)
_NATIVE_FORMATS = {"d", "@d", "=d", "<d" if sys.byteorder == "little" else ">d"}


def _check_count(count: int) -> None:
    if count < 0:
        raise ValueError("Float64 buffer dimensions must be nonnegative")
    if count > _MAX_VALUES:
        raise OverflowError("Float64 storage byte count overflows the native index type")


def _number(value: object) -> float:
    if type(value) not in (int, float):
        raise TypeError("Mojj requires built-in int or float values; bool is unsupported")
    result = float(value)
    if type(value) is int and int(result) != value:
        raise OverflowError("integer cannot round-trip exactly through Float64")
    return result


def _prepare(value: object) -> _Input:
    if type(value) in (int, float):
        return _Input((ctypes.c_double * 1)(_number(value)), True, None)
    _arrays.reject_masked(value)
    try:
        view = memoryview(value)
    except TypeError:
        if not isinstance(value, (list, tuple)):
            raise TypeError("Mojj requires a number, flat list/tuple, or native Float64 buffer") from None
        _check_count(len(value))
        numbers = []
        for item in value:
            if isinstance(item, (list, tuple)):
                raise ValueError("Mojj requires a flat sequence; nested or ragged data is unsupported")
            numbers.append(_number(item))
        return _Input((ctypes.c_double * len(numbers))(*numbers), False, None)
    try:
        if view.format not in _NATIVE_FORMATS or view.itemsize != 8:
            raise TypeError("Mojj requires native-endian Float64 buffers (PEP 3118 format 'd')")
        if view.ndim not in (0, 1):
            raise ValueError("Mojj accepts only rank-zero or rank-one buffers")
        if view.suboffsets and any(offset >= 0 for offset in view.suboffsets):
            raise ValueError("Mojj does not support indirect buffers")
        if view.shape is None or len(view.shape) != view.ndim:
            raise ValueError("Float64 buffer has inconsistent dimensions")
        count = 1 if view.ndim == 0 else view.shape[0]
        _check_count(count)
        if view.nbytes != count * 8:
            raise ValueError("Float64 buffer byte count does not match its shape")
        if view.strides is not None and len(view.strides) != view.ndim:
            raise ValueError("Float64 buffer has inconsistent byte strides")
        # memoryview follows signed/zero byte strides and supports unaligned data.
        # Keep the exporter alive until this copy into aligned caller storage ends.
        storage = (ctypes.c_double * count).from_buffer_copy(view if view.c_contiguous else view.tobytes(order="C"))
        numpy = sys.modules.get("numpy")
        if numpy is None or not isinstance(value, numpy.ndarray):
            numpy = None
        return _Input(storage, view.ndim == 0, numpy)
    finally:
        view.release()


def _evaluate(operation: _Operation, value: object):
    data = _prepare(value)
    count = len(data.storage)
    output_count = 1 if data.scalar or operation is _Operation.MEAN else count
    output = (ctypes.c_double * output_count)()
    diagnostic = (ctypes.c_uint8 * _native.DIAGNOSTIC_CAPACITY)()
    if data.scalar:
        function = getattr(_native.library, f"mojj_python_{operation.value}_{_native.Form.SCALAR.value}")
        status = function(data.storage[0], output, output_count, diagnostic, len(diagnostic))
    else:
        function = getattr(_native.library, f"mojj_python_{operation.value}_{_native.Form.VECTOR.value}")
        status = function(data.storage, count, output, output_count, diagnostic, len(diagnostic))
    _native.check_status(status, diagnostic)
    if data.scalar or operation is _Operation.MEAN:
        return float(output[0])
    if data.numpy is not None:
        return data.numpy.frombuffer(output, dtype=data.numpy.float64).copy()
    return list(output)


def square(value: object):
    """Square a scalar or each vector element using compiled Mojj ``Expr['*:']``.

    A scalar produces a float. A list, tuple or Float64 buffer produces a fresh
    list; a rank-one NumPy ndarray produces a fresh Float64 ndarray. Only exact
    built-in int/float scalars and native-endian Float64 buffers are supported.
    Integers must round-trip exactly through Float64; bool is rejected.
    """
    return _evaluate(_Operation.SQUARE, value)


def mean(value: object) -> float:
    """Return compiled Mojj ``Expr['mean']`` over a scalar or flat vector.

    The result is a float, including NaN for an empty vector. Input conversion
    follows :func:`square`. Mojj's right-fold sum determines rounding order.
    """
    return _evaluate(_Operation.MEAN, value)


def _vector_storage(value: object) -> ctypes.Array:
    data = _prepare(value)
    if data.scalar:
        raise ValueError("a prepared phrase requires a rank-one vector")
    return data.storage


def _vector_output(value: object, count: int):
    numpy = sys.modules.get("numpy")
    if numpy is not None and isinstance(value, numpy.ndarray):
        return numpy.empty(count, dtype=numpy.float64), False
    return (ctypes.c_double * count)(), True


def prepare(source: str) -> Callable[..., object]:
    """Prepare a vector verb, scalar derivative verb, or named scientific sentence.

    Scientific sentences take keyword bindings and return an owned ndarray.
    Named inputs are Float64, except direct numpy.take and
    numpy.take_along_axis indices are Int64.
    Vector verb reductions return a float.

    Vector results are owned Float64 ndarrays for ndarray inputs and fresh
    lists of floats for other inputs.
    """
    if not isinstance(source, str):
        raise TypeError("Mojj prepare requires a string")
    if len(source) > 512:
        raise ValueError("Mojj syntax at byte 512: expression exceeds 512 ASCII bytes")
    encoded = source.encode("utf-8")
    buffer = (ctypes.c_uint8 * _native.PROGRAM_CAPACITY)()
    written = ctypes.c_ssize_t()
    diagnostic = (ctypes.c_uint8 * _native.DIAGNOSTIC_CAPACITY)()
    status = _native.library.mojj_python_prepare(
        encoded, len(encoded), buffer, len(buffer), ctypes.byref(written), diagnostic, len(diagnostic)
    )
    _native.check_status(status, diagnostic)
    program = bytes(buffer[:written.value])
    if program[0] == _arrays.Step.PROGRAM:
        return _arrays.bind(source, program)

    scalar = program[0] == _native.PreparedMarker.SCALAR

    def convert_and_reduce(value: object) -> float:
        if scalar:
            data = _prepare(value)
            if not data.scalar:
                raise ValueError("a prepared scalar derivative requires a scalar argument")
            storage = data.storage
        else:
            storage = _vector_storage(value)
        output = ctypes.c_double()
        diagnostic = (ctypes.c_uint8 * _native.DIAGNOSTIC_CAPACITY)()
        status = _native.library.mojj_python_run_prepared(
            program, len(program), storage, len(storage), ctypes.byref(output), 1,
            diagnostic, len(diagnostic),
        )
        _native.check_status(status, diagnostic)
        return output.value

    if scalar:
        return convert_and_reduce
    bound = _prepared.bind(program, convert_and_reduce, _native.check_status, _vector_storage, _vector_output)

    def evaluate(value):
        # Contiguous buffers can go straight to the native kernel without _prepare.
        _arrays.reject_masked(value)
        return bound(value)

    return evaluate
