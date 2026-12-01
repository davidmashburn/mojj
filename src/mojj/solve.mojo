"""Finite Float64 square systems with value-owned inputs and partial pivoting."""

from std.collections import List
from std.math import isinf, isnan

from ._accelerate import DenseBackend, try_dgesv
from .nouns import Noun, NounDType, VECTOR_RANK, shape_size


comptime _MATRIX_RANK = 2
# Packaged-call measurements in tests/perf/dense/dispatch-solve select this
# conservative crossover. The native path remains available on every platform.
comptime _SOLVE_ACCELERATE_MIN_N = 48
comptime _SOLVE_ACCELERATE_MIN_MAGNITUDE: Float64 = 1.0e-150
comptime _SOLVE_ACCELERATE_MAX_MAGNITUDE: Float64 = 1.0e150


def _validate_solve_storage(value: Noun) raises:
    """Check public mutable Noun fields before indexing their shape or storage."""
    if value.dtype != NounDType.FLOAT64:
        raise Error("solve requires Float64 nouns")
    if value.rank != VECTOR_RANK and value.rank != _MATRIX_RANK:
        raise Error("solve requires vector or matrix nouns")
    if len(value.int_values) != 0 or len(value.bool_values) != 0:
        raise Error("solve noun has inconsistent storage")
    if value.rank == VECTOR_RANK:
        if len(value._dimensions) != 0:
            raise Error("solve vector has inconsistent dimensions")
    else:
        if len(value._dimensions) != _MATRIX_RANK:
            raise Error("solve matrix has inconsistent dimensions")
        if shape_size(value._dimensions) != len(value.float_values):
            raise Error("solve shape does not match storage")


def _finite_and_accelerate_safe(values: List[Float64]) raises -> Bool:
    """Reject nonfinite inputs and keep extreme finite scales on direct divides.

    The conservative range is a dispatch guard, not a conditioning estimate or
    a guarantee against intermediate overflow. Accelerated results are checked
    separately because finite ordinary inputs can still create extreme pivots.
    """
    var safe = True
    for value in values:
        if isnan(value) or isinf(value):
            raise Error("solve requires finite inputs")
        var magnitude = abs(value)
        if magnitude != 0.0 and (
            magnitude < _SOLVE_ACCELERATE_MIN_MAGNITUDE
            or magnitude > _SOLVE_ACCELERATE_MAX_MAGNITUDE
        ):
            safe = False
    return safe


def _all_finite(values: List[Float64]) -> Bool:
    for value in values:
        if isnan(value) or isinf(value):
            return False
    return True


def _column_major(values: List[Float64], rows: Int, columns: Int) -> List[Float64]:
    var result = List[Float64](length=len(values), fill=0.0)
    for row in range(rows):
        for column in range(columns):
            result[row + column * rows] = values[row * columns + column]
    return result^


@no_inline
def _native_solve(mut a: List[Float64], mut b: List[Float64], n: Int, nrhs: Int) -> Int:
    """Column-major Gaussian elimination, returning a one-based zero pivot."""
    for k in range(n):
        var pivot = k
        var largest = abs(a[k + k * n])
        for row in range(k + 1, n):
            var candidate = abs(a[row + k * n])
            if candidate > largest:
                largest = candidate
                pivot = row
        if largest == 0.0:
            return k + 1
        if pivot != k:
            for column in range(n):
                var hold = a[k + column * n]
                a[k + column * n] = a[pivot + column * n]
                a[pivot + column * n] = hold
            for rhs in range(nrhs):
                var hold = b[k + rhs * n]
                b[k + rhs * n] = b[pivot + rhs * n]
                b[pivot + rhs * n] = hold
        var diagonal = a[k + k * n]
        # Direct division avoids an overflowing reciprocal of a valid tiny pivot.
        for row in range(k + 1, n):
            a[row + k * n] = a[row + k * n] / diagonal
        for column in range(k + 1, n):
            var pivot_value = a[k + column * n]
            for row in range(k + 1, n):
                a[row + column * n] -= a[row + k * n] * pivot_value
        for rhs in range(nrhs):
            var pivot_value = b[k + rhs * n]
            for row in range(k + 1, n):
                b[row + rhs * n] -= a[row + k * n] * pivot_value
    for rhs in range(nrhs):
        for reverse_row in range(n):
            var row = n - 1 - reverse_row
            var value = b[row + rhs * n]
            for column in range(row + 1, n):
                value -= a[row + column * n] * b[column + rhs * n]
            b[row + rhs * n] = value / a[row + row * n]
    return 0


def _solve_with_backend(a: Noun, b: Noun, backend: DenseBackend) raises -> Noun:
    """Internal test/measurement hook; unsafe ranges always use native divides."""
    _validate_solve_storage(a)
    _validate_solve_storage(b)
    if a.rank != _MATRIX_RANK:
        raise Error("solve requires a square matrix A")
    var n = a._dimensions[0]
    if a._dimensions[1] != n:
        raise Error("solve requires a square matrix A")
    var rhs_rows = len(b.float_values)
    var nrhs = 1
    if b.rank == _MATRIX_RANK:
        rhs_rows = b._dimensions[0]
        nrhs = b._dimensions[1]
    if rhs_rows != n:
        raise Error("solve right-hand side leading axis must match A")

    var safe_a = _finite_and_accelerate_safe(a.float_values)
    var safe_b = _finite_and_accelerate_safe(b.float_values)
    # Empty systems and matrices with no RHS columns retain their exact shape.
    if n == 0 or nrhs == 0:
        return b.copy()

    var work_a = _column_major(a.float_values, n, n)
    var work_b = _column_major(b.float_values, n, nrhs)
    var info = 0
    var accelerated = False
    if (
        backend != DenseBackend.NATIVE
        and (backend == DenseBackend.ACCELERATE or n >= _SOLVE_ACCELERATE_MIN_N)
        and safe_a and safe_b
    ):
        var pivots = List[Int32](length=n, fill=0)
        var attempt = try_dgesv(n, nrhs, work_a, work_b, pivots)
        accelerated = attempt[0]
        info = attempt[1]
        if accelerated and (not _all_finite(work_a) or not _all_finite(work_b)):
            # A provider can return INFO=0 with nonfinite results. Restart from
            # pristine inputs; its in-place LU buffers cannot be reused.
            work_a = _column_major(a.float_values, n, n)
            work_b = _column_major(b.float_values, n, nrhs)
            accelerated = False
    if not accelerated:
        info = _native_solve(work_a, work_b, n, nrhs)
    if not _all_finite(work_a) or not _all_finite(work_b):
        raise Error("solve produced a nonfinite solution or factorization")
    if info > 0:
        raise Error("solve singular matrix: zero pivot " + String(info))
    if info < 0:
        raise Error("solve accelerated provider rejected argument " + String(-info))
    var result = Noun.from_owned_float64(_column_major(work_b, nrhs, n))
    if b.rank == _MATRIX_RANK:
        result.set_shape(b._dimensions)
    return result^


def solve(a: Noun, b: Noun) raises -> Noun:
    """Solve square ``A x = b`` for finite, row-major Float64 nouns.

    ``A`` has shape ``[n, n]``; ``b`` has shape ``[n]`` or ``[n, nrhs]``.
    The owned result preserves the shape of ``b`` and inputs remain unchanged.
    Empty systems are allowed. A zero-column RHS returns empty without checking
    singularity. Invalid storage, unsupported types/shapes,
    nonfinite inputs, a zero pivot, or a nonfinite factorization/solution raise
    ``Error``.
    Partial pivoting does not estimate conditioning or guarantee forward error.
    """
    return _solve_with_backend(a, b, DenseBackend.AUTO)
