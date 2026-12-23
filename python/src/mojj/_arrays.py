"""Boundary for the prepared scientific subset. Mojo owns the arithmetic."""
import ctypes
from enum import IntEnum
import re
import sys

from . import _native


class Step(IntEnum):
    PROGRAM = 16
    NAME = 17
    ADD = 18
    DIFF = 19
    SUM = 20
    SUM_AXIS = 21
    SUBTRACT = 25
    MULTIPLY = 26
    DIVIDE = 27
    CUMSUM = 28
    CUMPROD = 29
    CUMSUM_AXIS = 30
    CUMPROD_AXIS = 31
    SCIENTIFIC_UNARY = 32
    MEAN = 33
    MEAN_AXIS = 34
    PROD = 35
    PROD_AXIS = 36
    AXIS_REGION = 37
    REDUCTION = 38
    SCIENTIFIC_PREDICATE = 39
    FLIP = 40
    SCIENTIFIC_DYAD = 41
    NUMPY_SORT = 42
    NUMPY_ARGSORT = 43
    NUMPY_AVERAGE = 44
    NUMPY_AVERAGE_WEIGHTED = 45
    SCIPY_SPECIAL_LOGSUMEXP = 46
    SCIPY_SPECIAL_SOFTMAX = 47
    SCIPY_SPECIAL_LOG_SOFTMAX = 48
    NUMPY_CONVOLVE = 49
    NUMPY_CORRELATE = 50
    NUMPY_GRADIENT = 51
    NUMPY_SEARCHSORTED = 52
    NUMPY_FLIPUD = 53
    NUMPY_FLIPLR = 54
    NUMPY_TRANSPOSE = 55
    DIAGONAL = 56
    MATMUL = 57
    SOLVE = 58
    SCIPY_INTEGRATE_SIMPSON = 59
    SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID = 60
    NUMPY_TAKE = 61
    NAME_INT64 = 62
    NUMPY_TAKE_ALONG_AXIS = 63
    NUMPY_TRAPEZOID = 64


_AXIS_OPERAND_MAX = 4
_IDENTIFIER = re.compile(r"[A-Za-z][A-Za-z0-9_]*")


def reject_masked(value):
    """Neither the buffer protocol nor np.asarray carries a NumPy mask."""
    if isinstance(value, memoryview):
        value = value.obj
    # A mask may be created after prepare(). Keep NumPy optional for plain buffers.
    masked = getattr(sys.modules.get("numpy.ma"), "MaskedArray", None)
    if masked is not None and isinstance(value, masked):
        raise TypeError("Mojj does not support masked arrays. Fill or remove masked values first.")


def _inputs(np, names, arguments, name_steps=None):
    owners = []
    views = (_native.ArrayView * len(names))()
    for index, name in enumerate(names):
        value = arguments[name]
        integer = name_steps is not None and name_steps[index] is Step.NAME_INT64
        dtype = np.int64 if integer else np.float64
        label = "Int64" if integer else "Float64"
        if not isinstance(value, np.ndarray):
            raise TypeError(f"{name} requires a native {label} ndarray")
        reject_masked(value)
        array = np.asarray(value)
        if array.dtype != np.dtype(dtype):
            raise TypeError(f"{name} requires a native-endian {label} ndarray")
        if array.ndim > 2:
            raise ValueError(f"{name} requires rank zero, one or two")
        if not (array.flags.c_contiguous and array.flags.aligned):
            array = np.require(array, requirements=["C", "A"])
        owners.append(array)
        first, second = (array.shape + (0, 0))[:2]
        views[index] = _native.ArrayView(array.ctypes.data, array.size, array.ndim, first, second)
    return owners, views


def _output(np, result):
    shape = (result.first, result.second)[:result.rank]
    if result.storage == 1:
        array = np.empty(shape, dtype=np.bool_)
        if array.size:
            ctypes.memmove(array.ctypes.data, result.data, array.nbytes)
        return array
    if result.storage == 2:
        array = np.empty(shape, dtype=np.int64)
        if array.size:
            ctypes.memmove(array.ctypes.data, result.data, array.nbytes)
        return array
    array = np.empty(shape, dtype=np.float64)
    if array.size:
        ctypes.memmove(array.ctypes.data, result.data, array.nbytes)
    return array


def _lower_axis_reduction(instructions) -> int | None:
    """Mark an optional addition and/or same-axis difference feeding a reducer.

    Return the marker position so bind() can move it ahead of direct operands.
    Keep the original instructions for calls that require eager evaluation.
    """
    axis = instructions[-1][1]
    if axis >= 4:
        return
    start = len(instructions) - 1
    if start and instructions[start - 1][0] is Step.DIFF:
        diff_axis = instructions[start - 1][1]
        # The parser encodes signed axes as axis + 2. On a matrix, the low
        # bit selects the axis for all four valid encodings.
        if diff_axis >= 4 or (diff_axis % 2 != axis % 2):
            return
        start -= 1
    if start and instructions[start - 1][0] is Step.ADD:
        start -= 1
    if start != len(instructions) - 1:
        instructions.insert(start, [Step.AXIS_REGION])
        return start


def bind(source, parsed):
    """Replace parsed name positions with indices into the call's input table."""
    names = []
    name_steps = []
    instructions = []
    pc = 1
    while pc < len(parsed):
        step = Step(parsed[pc])
        pc += 1
        instruction = [step]
        if step in (Step.NAME, Step.NAME_INT64):
            position = int.from_bytes(parsed[pc:pc + 2], "little")
            pc += 2
            name = _IDENTIFIER.match(source, position).group()
            if name not in names:
                names.append(name)
                name_steps.append(step)
            elif name_steps[names.index(name)] is not step:
                raise ValueError(f"scientific input {name} requires both Float64 and Int64")
            instruction.append(names.index(name))
        elif step is Step.REDUCTION:
            if parsed[pc] == 77:
                instruction.extend(parsed[pc:pc + 3])
                pc += 3
            else:
                instruction.extend(parsed[pc:pc + 2])
                pc += 2
        elif step is Step.FLIP:
            if pc < len(parsed) and parsed[pc] <= _AXIS_OPERAND_MAX:
                instruction.append(parsed[pc])
                pc += 1
        elif step in (Step.DIFF, Step.NUMPY_SORT, Step.NUMPY_ARGSORT,
                      Step.SCIPY_INTEGRATE_SIMPSON, Step.SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID,
                      Step.NUMPY_TRAPEZOID,
                      Step.NUMPY_AVERAGE,
                      Step.NUMPY_AVERAGE_WEIGHTED, Step.SCIPY_SPECIAL_LOGSUMEXP,
                      Step.SCIPY_SPECIAL_SOFTMAX, Step.SCIPY_SPECIAL_LOG_SOFTMAX,
                      Step.NUMPY_TAKE_ALONG_AXIS,
                      Step.SUM_AXIS,
                      Step.MEAN_AXIS, Step.PROD_AXIS, Step.CUMSUM_AXIS, Step.CUMPROD_AXIS,
                      Step.SCIENTIFIC_UNARY, Step.SCIENTIFIC_PREDICATE, Step.SCIENTIFIC_DYAD):
            instruction.append(parsed[pc])
            pc += 1
        instructions.append(instruction)
        if step in (Step.SUM_AXIS, Step.MEAN_AXIS, Step.PROD_AXIS):
            marker = _lower_axis_reduction(instructions)
            if pc == len(parsed) and marker is not None:
                # A complete closed region may borrow its direct named operands.
                arity = 2 if instructions[marker + 1][0] is Step.ADD else 1
                if marker == arity and all(op[0] is Step.NAME for op in instructions[:marker]):
                    instructions.insert(0, instructions.pop(marker))
    program = bytes(byte for instruction in instructions for byte in instruction)
    required = frozenset(names)

    def evaluate(**arguments):
        if arguments.keys() != required:
            missing = sorted(required - arguments.keys())
            extra = sorted(arguments.keys() - required)
            details = []
            if missing:
                details.append("missing " + ", ".join(missing))
            if extra:
                details.append("unexpected " + ", ".join(extra))
            raise TypeError("invalid scientific bindings: " + "; ".join(details))
        import numpy as np

        owners, views = _inputs(np, names, arguments, name_steps)
        result = _native.ArrayResult()
        diagnostic = (ctypes.c_uint8 * _native.DIAGNOSTIC_CAPACITY)()
        status = _native.library.mojj_python_run_array(
            program, len(program), views, len(owners), ctypes.byref(result), diagnostic, len(diagnostic)
        )
        _native.check_status(status, diagnostic)
        try:
            return _output(np, result)
        finally:
            _native.library.mojj_python_release_array(result.owner)

    return evaluate
