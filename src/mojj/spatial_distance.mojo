"""Unweighted SciPy spatial distances between equal-length Float64 vectors."""

from std.collections import List
from std.math import fma, isfinite, isnan, sqrt

from ._accelerate import ACCELERATE_LIBRARY, load_ddot, open_ddot_library
from ._float64 import _rounded_product
from ._pairwise_sum import _Float64Source, _pairwise_sum


def _check_lengths(u: List[Float64], v: List[Float64]) raises:
    if len(u) != len(v):
        raise Error("spatial distance requires equal-length vectors")


def _absolute_difference(u: Float64, v: Float64) -> Float64:
    return abs(u - v)


def _absolute_sum(u: Float64, v: Float64) -> Float64:
    return abs(u + v)


def _square_difference(u: Float64, v: Float64) -> Float64:
    var difference = u - v
    return _rounded_product(difference, difference)


def _canberra_term(u: Float64, v: Float64) -> Float64:
    var ratio = abs(u - v) / (abs(u) + abs(v))
    # SciPy uses nansum, so every NaN term contributes zero, including 0/0.
    return 0.0 if isnan(ratio) else ratio


@fieldwise_init
struct _DistanceTerms[
    term: def(Float64, Float64) thin -> Float64,
    u_origin: Origin[mut=False],
    v_origin: Origin[mut=False],
](_Float64Source):
    var u: Pointer[Float64, Self.u_origin]
    var v: Pointer[Float64, Self.v_origin]

    def at(self, index: Int) -> Float64:
        return Self.term(
            self.u[unsafe_offset=index], self.v[unsafe_offset=index]
        )


def _sum_terms[
    term: def(Float64, Float64) thin -> Float64
](u: List[Float64], v: List[Float64]) -> Float64:
    # Callers check both lengths before the reduction borrows the storage.
    var terms = _DistanceTerms[term, origin_of(u), origin_of(v)](
        u.unsafe_ptr(), v.unsafe_ptr()
    )
    return 0.0 + _pairwise_sum(terms, 0, len(u))


def scipy_spatial_distance_cityblock(
    u: List[Float64], v: List[Float64]
) raises -> Float64:
    """Sum absolute differences, returning +0 for empty vectors."""
    _check_lengths(u, v)
    return _sum_terms[_absolute_difference](u, v)


def scipy_spatial_distance_canberra(
    u: List[Float64], v: List[Float64]
) raises -> Float64:
    """Sum |u-v|/(|u|+|v|) per coordinate, treating NaN terms as zero."""
    _check_lengths(u, v)
    return _sum_terms[_canberra_term](u, v)


def scipy_spatial_distance_braycurtis(
    u: List[Float64], v: List[Float64]
) raises -> Float64:
    """Divide the sum of |u-v| by the sum of |u+v|, with IEEE zero division."""
    _check_lengths(u, v)
    return _sum_terms[_absolute_difference](u, v) / _sum_terms[_absolute_sum](
        u, v
    )


def scipy_spatial_distance_chebyshev(
    u: List[Float64], v: List[Float64]
) raises -> Float64:
    """Largest absolute difference. Empty vectors raise. A first NaN persists.
    """
    _check_lengths(u, v)
    if len(u) == 0:
        raise Error("Chebyshev distance requires at least one coordinate")
    var largest = abs(u[0] - v[0])
    for i in range(1, len(u)):
        var difference = abs(u[i] - v[i])
        if difference > largest:
            largest = difference
    return largest


def scipy_spatial_distance_euclidean(
    u: List[Float64], v: List[Float64]
) raises -> Float64:
    """SciPy 1.18 vector 2-norm. Nonfinite differences raise before norm overflow.
    """
    _check_lengths(u, v)
    var squared = _sum_terms[_square_difference](u, v)
    if not isfinite(squared):
        # Finite differences can overflow on squaring or summing. SciPy accepts
        # those inputs, but rejects an already-nonfinite coordinate difference.
        for i in range(len(u)):
            if not isfinite(u[i] - v[i]):
                raise Error(
                    "Euclidean distance requires finite coordinate differences"
                )
    return sqrt(squared)


def _sqeuclidean(
    u: List[Float64], v: List[Float64], library_path: String,
) raises -> Float64:
    _check_lengths(u, v)
    if 1 < len(u) <= Int(Int32.MAX):
        var handle = open_ddot_library(library_path)
        if handle:
            var dot = load_ddot(handle.value())
            # SciPy takes vecdot of a single materialized difference vector.
            var differences = List[Float64](capacity=len(u))
            for i in range(len(u)):
                differences.append(u[i] - v[i])
            return dot.apply(differences, 0, differences, 0, len(u))
    var total = Float64(0.0)
    for i in range(len(u)):
        var difference = u[i] - v[i]
        total = fma(difference, difference, total)
    return total


def scipy_spatial_distance_sqeuclidean(
    u: List[Float64], v: List[Float64],
) raises -> Float64:
    """Dot product of coordinate differences with themselves, including IEEE nonfinites.

    Uses Accelerate LP64 ddot when available for supported lengths.
    The portable sequential fused sum can round or overflow differently.
    """
    return _sqeuclidean(u, v, ACCELERATE_LIBRARY)
