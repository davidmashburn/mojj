from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj


def vector(bits: List[UInt64]) -> List[Float64]:
    var values = List[Float64](capacity=len(bits))
    for pattern in bits:
        values.append(bitcast[DType.float64](pattern))
    return values^


def cycle(pattern: List[Float64], count: Int) -> List[Float64]:
    var values = List[Float64](capacity=count)
    for i in range(count):
        values.append(pattern[i % len(pattern)])
    return values^


def _check[
    metric: def(List[Float64], List[Float64]) raises thin -> Float64
](
    name: String,
    u: List[Float64],
    v: List[Float64],
    expected: Optional[UInt64],
    error: String = "",
) raises:
    if expected:
        var actual = metric(u, v)
        if isnan(bitcast[DType.float64](expected.value())):
            assert_true(isnan(actual), name)
        else:
            assert_equal(bitcast[DType.uint64](actual), expected.value(), name)
    else:
        with assert_raises(contains=error):
            _ = metric(u, v)


def check_pair(
    name: String,
    u: List[Float64],
    v: List[Float64],
    cityblock: UInt64,
    euclidean: Optional[UInt64],
    chebyshev: Optional[UInt64],
    canberra: UInt64,
    braycurtis: UInt64,
) raises:
    _check[jj.scipy_spatial_distance_cityblock](
        name + " cityblock", u, v, cityblock
    )
    _check[jj.scipy_spatial_distance_euclidean](
        name + " euclidean", u, v, euclidean, "finite coordinate differences"
    )
    _check[jj.scipy_spatial_distance_chebyshev](
        name + " chebyshev", u, v, chebyshev, "at least one coordinate"
    )
    _check[jj.scipy_spatial_distance_canberra](
        name + " canberra", u, v, canberra
    )
    _check[jj.scipy_spatial_distance_braycurtis](
        name + " braycurtis", u, v, braycurtis
    )


def check_lengths() raises:
    var u: List[Float64] = [1.0]
    var v: List[Float64] = [1.0, 2.0]
    _check[jj.scipy_spatial_distance_cityblock](
        "cityblock", u, v, None, "equal-length"
    )
    _check[jj.scipy_spatial_distance_euclidean](
        "euclidean", v, u, None, "equal-length"
    )
    _check[jj.scipy_spatial_distance_chebyshev](
        "chebyshev", u, v, None, "equal-length"
    )
    _check[jj.scipy_spatial_distance_canberra](
        "canberra", v, u, None, "equal-length"
    )
    _check[jj.scipy_spatial_distance_braycurtis](
        "braycurtis", u, v, None, "equal-length"
    )
