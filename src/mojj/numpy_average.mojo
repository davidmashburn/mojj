"""Weighted or unweighted Float64 averages over all atoms or one signed axis."""

from std.sys import size_of

from ._float64 import _rounded_product
from ._numpy_layout import _axis, _numpy_shape_size, _validate_float64
from ._pairwise_sum import _Float64Source, _ListSource, _pairwise_sum
from .nouns import Noun, shape_size
from .numpy_reductions import _reduce, _Reduction, numpy_mean, numpy_sum


comptime _ZERO_WEIGHTS = "numpy_average weights sum to zero"


@fieldwise_init
struct _Products[
    data_origin: Origin[mut=False], weight_origin: Origin[mut=False],
](_Float64Source):
    var data: _ListSource[Self.data_origin]
    var weights: _ListSource[Self.weight_origin]
    var start: Int
    var stride: Int
    var weight_start: Int
    var weight_stride: Int

    def at(self, i: Int) -> Float64:
        return _rounded_product(
            self.data.at(self.start + i * self.stride),
            self.weights.at(self.weight_start + i * self.weight_stride),
        )


@fieldwise_init
struct _WeightedSum[origin: Origin[mut=False]](_Reduction):
    comptime accepts_scalar_axis = False
    var weights: Pointer[List[Float64], Self.origin]
    var scalar_weight: Float64
    var axis_weights: Bool

    def scalar(self, value: Float64) -> Float64:
        return 0.0 + _rounded_product(value, self.scalar_weight)

    def lane(self, values: List[Float64], start: Int, extent: Int, inner: Int) -> Float64:
        var products = _Products(
            _ListSource(values), _ListSource(self.weights[]), start, inner,
            0 if self.axis_weights else start, 1 if self.axis_weights else inner,
        )
        if inner == 1:
            return 0.0 + _pairwise_sum(products, 0, extent)
        var total = Float64(0.0)
        for i in range(extent):
            total += products.at(i)
        return total


def _check_input(y: Noun) raises:
    _validate_float64(y)
    _ = _numpy_shape_size["numpy_average input"](y.dims(), size_of[Float64]())


def numpy_average(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Average all atoms or each axis lane using NumPy's unweighted convention."""
    _check_input(y)
    var result = numpy_mean(y, axis, keepdims=keepdims)
    if result.length() == 0:
        # NumPy computes the implied weight count from input size / output size.
        raise Error("numpy_average division by zero for an empty output")
    return result^


def numpy_average(
    y: Noun, axis: Optional[Int], weights: Noun, *, keepdims: Bool = False,
) raises -> Noun:
    """Use full-shape weights or a weight vector matching the selected axis."""
    _check_input(y)
    _check_input(weights)
    var selected = _axis(y.rank, axis.value()) if axis else 0
    var axis_weights = not y.same_shape(weights)
    if axis_weights:
        if not axis:
            raise Error("numpy_average requires an axis when weight and data shapes differ")
        if not weights.is_vector() or weights.length() != y._axis_length(selected):
            raise Error("numpy_average weight shape must match the selected axis")
    elif weights.length() == 0 and axis:
        # An enormous number of empty lanes still has a known zero denominator.
        var lane_dims = weights.dims()
        lane_dims[selected] = 1
        if shape_size(lane_dims):
            raise Error(_ZERO_WEIGHTS)
    # Check every denominator before evaluating a single weighted product.
    var scale = numpy_sum(weights) if axis_weights else numpy_sum(weights, axis, keepdims=keepdims)
    for i in range(scale.length()):
        if (scale.float_value if scale.is_scalar() else scale.float_values[i]) == 0.0:
            raise Error(_ZERO_WEIGHTS)
    var result = _reduce(
        _WeightedSum(Pointer(to=weights.float_values), weights.float_value, axis_weights),
        y, axis, keepdims,
    )
    if result.is_scalar():
        result.float_value /= scale.float_value
    else:
        for i in range(result.length()):
            result.float_values[i] /= scale.float_value if scale.is_scalar() else scale.float_values[i]
    return result^


def numpy_average(y: Noun, *, weights: Noun, keepdims: Bool = False) raises -> Noun:
    """Average all atoms using weights of the same shape."""
    return numpy_average(y, None, weights, keepdims=keepdims)
