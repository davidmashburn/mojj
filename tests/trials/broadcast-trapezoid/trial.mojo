"""Trial-only lane assembly around the existing typed trapezoid calls."""

from std.sys import size_of

import mojj as jj
from mojj._numpy_layout import _axis, _numpy_shape_size, _owned_array, _validate_float64


struct Rule(Equatable, ImplicitlyCopyable):
    var tag: Int

    def __init__(out self, tag: Int):
        self.tag = tag

    def __eq__(self, other: Self) -> Bool:
        return self.tag == other.tag

    def __ne__(self, other: Self) -> Bool:
        return not self == other

    comptime TOTAL = Self(0)
    comptime PREFIX = Self(1)
    comptime PREFIX_ZERO = Self(2)


def integrate(y: jj.Noun, x: jj.Noun, rule: Rule, axis: Int = -1) raises -> jj.Noun:
    """Borrow rank-1..3 Float64 operands; coordinates broadcast into y's lanes.

    This deliberately copies one ordinate/coordinate lane at a time. Numerical
    evaluation belongs to Mojj's typed calls, not to a second integration kernel.
    Empty samples are valid for totals only. Sample lengths must match exactly.
    """
    _validate_float64(y)
    _validate_float64(x)
    if y.rank < 1 or y.rank > 3:
        raise Error("trial y must have rank 1 through 3")
    var selected = _axis(y.rank, axis)
    var dims = y.dims()
    var xd = x.dims()
    _ = _numpy_shape_size["broadcast trapezoid y"](dims, size_of[Float64]())
    _ = _numpy_shape_size["broadcast trapezoid x"](xd, size_of[Float64]())
    var samples = dims[selected]
    if x.rank != 1 and x.rank != y.rank:
        raise Error("trial x must be a vector or have the same rank as y")
    if xd[0 if x.rank == 1 else selected] != samples:
        raise Error("trial needs exactly one coordinate per sample")
    if x.rank != 1:
        for d in range(y.rank):
            if d != selected and xd[d] != 1 and xd[d] != dims[d]:
                raise Error("trial x must broadcast into existing y lanes")
    if rule != Rule.TOTAL and samples == 0:
        raise Error("cumulative trapezoid needs at least one sample")

    var lane_dims = List[Int]()
    var out_dims = List[Int]()
    var extent = samples - 1 + Int(rule == Rule.PREFIX_ZERO)
    for d in range(y.rank):
        if d != selected:
            lane_dims.append(dims[d])
        if rule != Rule.TOTAL or d != selected:
            out_dims.append(extent if d == selected else dims[d])
    var lanes = _numpy_shape_size["broadcast trapezoid lanes"](lane_dims, size_of[Float64]())
    var count = _numpy_shape_size["broadcast trapezoid output"](out_dims, size_of[Float64]())
    var output = List[Float64](length=count, fill=0.)

    # Flatten only nonintegrated dimensions; C-order scatter preserves the axis.
    var stride = 1
    var x_sample_stride = 1
    for d in range(selected + 1, y.rank):
        stride *= dims[d]
        if x.rank != 1:
            x_sample_stride *= xd[d]
    for lane in range(lanes):
        var outer = lane // stride
        var inner = lane % stride
        var y_base = outer * samples * stride + inner
        var x_base = 0
        if x.rank != 1:
            var remaining = lane
            var x_stride = 1
            for d in range(y.rank - 1, -1, -1):
                if d != selected:
                    var coordinate = remaining % dims[d]
                    remaining //= dims[d]
                    if xd[d] != 1:
                        x_base += coordinate * x_stride
                x_stride *= xd[d]
        var values = List[Float64](capacity=samples)
        var coordinates = List[Float64](capacity=samples)
        for i in range(samples):
            values.append(y.float_values[y_base + i * stride])
            coordinates.append(x.float_values[x_base + i * x_sample_stride])
        var lane_y = jj.Noun.from_owned_float64(values^)
        var lane_x = jj.Noun.from_owned_float64(coordinates^)
        if rule == Rule.TOTAL:
            output[lane] = jj.numpy_trapezoid(lane_y, x=lane_x).float_value
        else:
            var initial: Optional[Float64] = None
            if rule == Rule.PREFIX_ZERO:
                initial = Float64(0.)
            var prefix = jj.scipy_integrate_cumulative_trapezoid(lane_y, lane_x, initial=initial)
            for i in range(extent):
                output[outer * extent * stride + i * stride + inner] = prefix.float_values[i]
    return _owned_array(output^, out_dims)


def recording() raises -> Tuple[jj.Noun, jj.Noun]:
    """Two independent clocks, six readings, two power channels (seconds/watts)."""
    var power = List[Float64]([
        3., 2., 4., 1., 6., 3., 5., 4., 4., 2., 9., 5.,
        2., 1., 3., 2., 1., 4., 5., 3., 6., 5., 4., 2.,
    ])
    var time = List[Float64]([
        0., .125, .5, 1.25, 2., 3.,
        0., .25, .75, 1.5, 2.25, 3.5,
    ])
    return (_owned_array(power^, [2, 6, 2]), _owned_array(time^, [2, 6, 1]))
