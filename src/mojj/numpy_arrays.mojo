"""Native Float64 kernels for the bounded NumPy interoperability surface.

Storage is row-major and owned by the returned noun. Contiguous sums use
eight-lane, 128-element pairwise blocks; strided axis sums run in input order.
Every reduction starts with positive zero, including scalar reductions.
"""

from std.collections import List
from std.sys import size_of

from .scientific import diff
from .nouns import Noun, SCALAR_RANK, VECTOR_RANK, shape_size


def _validate_float64(noun: Noun) raises:
    """Reject malformed public noun fields before any unchecked indexing."""
    if not noun.is_float64():
        raise Error("numpy kernels require Float64 nouns")
    if noun.rank < SCALAR_RANK:
        raise Error("malformed Float64 noun rank")
    if len(noun.int_values) != 0 or len(noun.bool_values) != 0:
        raise Error("malformed Float64 noun storage")
    if noun.rank <= VECTOR_RANK:
        if len(noun._dimensions) != 0:
            raise Error("malformed Float64 noun shape")
        if noun.is_scalar() and len(noun.float_values) != 0:
            raise Error("malformed Float64 noun storage")
        return
    if len(noun._dimensions) != noun.rank:
        raise Error("malformed Float64 noun shape")
    if shape_size(noun._dimensions) != len(noun.float_values):
        raise Error("malformed Float64 noun shape")


def _output_size(dims: List[Int]) raises -> Int:
    var count = shape_size(dims)
    if count > Int.MAX // size_of[Float64]():
        raise Error("numpy result storage byte count overflows Int")
    return count


def _owned_array(var data: List[Float64], dims: List[Int]) raises -> Noun:
    var result = Noun.from_owned_float64(data^)
    result.set_shape(dims)
    return result^


def _axis(rank: Int, axis: Int) raises -> Int:
    if axis < -rank or axis >= rank:
        raise Error("numpy axis out of range")
    if axis < 0:
        return axis + rank
    return axis


def numpy_add(x: Noun, y: Noun) raises -> Noun:
    """Add Float64 nouns using NumPy trailing-axis broadcasting."""
    _validate_float64(x)
    _validate_float64(y)
    if x.is_scalar() and y.is_scalar():
        return Noun(x.float_value + y.float_value)
    var left_dims = x.dims()
    var right_dims = y.dims()
    var rank = max(x.rank, y.rank)
    var dims = List[Int]()
    for axis in range(rank):
        var left = 1
        var right = 1
        if axis >= rank - x.rank:
            left = left_dims[axis - (rank - x.rank)]
        if axis >= rank - y.rank:
            right = right_dims[axis - (rank - y.rank)]
        if left == right or right == 1:
            dims.append(left)
        elif left == 1:
            dims.append(right)
        else:
            raise Error("numpy broadcast shape mismatch")
    var count = _output_size(dims)
    var data = List[Float64](length=count, fill=0.0)
    # Empty shapes may have enormous axes: no strides are needed for them.
    if count == 0:
        return _owned_array(data^, dims)
    if x.is_scalar():
        for flat in range(count):
            data[flat] = x.float_value + y.float_values[flat]
        return _owned_array(data^, dims)
    if y.is_scalar():
        for flat in range(count):
            data[flat] = x.float_values[flat] + y.float_value
        return _owned_array(data^, dims)
    if x.same_shape(y):
        for flat in range(count):
            data[flat] = x.float_values[flat] + y.float_values[flat]
        return _owned_array(data^, dims)
    if x.is_vector() and y.rank > VECTOR_RANK:
        if left_dims[0] == right_dims[y.rank - 1]:
            for flat in range(count):
                data[flat] = x.float_values[flat % left_dims[0]] + y.float_values[flat]
            return _owned_array(data^, dims)
    if y.is_vector() and x.rank > VECTOR_RANK:
        if right_dims[0] == left_dims[x.rank - 1]:
            for flat in range(count):
                data[flat] = x.float_values[flat] + y.float_values[flat % right_dims[0]]
            return _owned_array(data^, dims)
    for flat in range(count):
        var remaining = flat
        var left_index = 0
        var right_index = 0
        var left_stride = 1
        var right_stride = 1
        for axis in range(rank - 1, -1, -1):
            var coordinate = remaining % dims[axis]
            remaining //= dims[axis]
            var left_axis = axis - (rank - x.rank)
            if left_axis >= 0:
                var extent = left_dims[left_axis]
                if extent != 1:
                    left_index += coordinate * left_stride
                left_stride *= extent
            var right_axis = axis - (rank - y.rank)
            if right_axis >= 0:
                var extent = right_dims[right_axis]
                if extent != 1:
                    right_index += coordinate * right_stride
                right_stride *= extent
        data[flat] = x.float_values[left_index] + y.float_values[right_index]
    return _owned_array(data^, dims)


def numpy_diff(y: Noun, axis: Int = -1) raises -> Noun:
    """Return the first forward difference along one signed axis."""
    _validate_float64(y)
    if y.is_scalar():
        raise Error("numpy_diff requires an array with at least one axis")
    var normalized = _axis(y.rank, axis)
    if y.is_vector():
        return Noun.from_owned_float64(diff(y.float_values))
    var dims = y.dims()
    var extent = dims[normalized]
    dims[normalized] = max(extent - 1, 0)
    var count = _output_size(dims)
    var data = List[Float64](length=count, fill=0.0)
    if count == 0:
        return _owned_array(data^, dims)
    var inner = 1
    for trailing in range(normalized + 1, y.rank):
        inner *= dims[trailing]
    var output_block = dims[normalized] * inner
    for flat in range(count):
        var source = flat + (flat // output_block) * inner
        data[flat] = y.float_values[source + inner] - y.float_values[source]
    return _owned_array(data^, dims)


trait _Float64Source:
    def at(self, index: Int) -> Float64:
        ...


struct _ListSource[origin: Origin[mut=False]](_Float64Source):
    var data: Pointer[List[Float64], Self.origin]

    def __init__(out self, ref[Self.origin] values: List[Float64]):
        self.data = Pointer(to=values)

    def at(self, index: Int) -> Float64:
        return self.data[][index]


def _pairwise_sum[S: _Float64Source](source: S, start: Int, count: Int) -> Float64:
    """Fixed grouping matching NumPy's contiguous Float64 pairwise kernel.

    Algorithm reference: numpy/_core/src/umath/loops_utils.h.src.
    No temporary element buffers are allocated by the reduction.
    """
    if count < 8:
        var total = Float64(-0.0)
        for index in range(count):
            total += source.at(start + index)
        return total
    if count <= 128:
        var lane0 = source.at(start)
        var lane1 = source.at(start + 1)
        var lane2 = source.at(start + 2)
        var lane3 = source.at(start + 3)
        var lane4 = source.at(start + 4)
        var lane5 = source.at(start + 5)
        var lane6 = source.at(start + 6)
        var lane7 = source.at(start + 7)
        var block_end = count - count % 8
        for index in range(8, block_end, 8):
            lane0 += source.at(start + index)
            lane1 += source.at(start + index + 1)
            lane2 += source.at(start + index + 2)
            lane3 += source.at(start + index + 3)
            lane4 += source.at(start + index + 4)
            lane5 += source.at(start + index + 5)
            lane6 += source.at(start + index + 6)
            lane7 += source.at(start + index + 7)
        var total = ((lane0 + lane1) + (lane2 + lane3)) + (
            (lane4 + lane5) + (lane6 + lane7)
        )
        for index in range(block_end, count):
            total += source.at(start + index)
        return total
    var split = count // 2
    split -= split % 8
    return _pairwise_sum(source, start, split) + _pairwise_sum(
        source, start + split, count - split
    )


def numpy_sum(y: Noun) raises -> Noun:
    """Sum all Float64 atoms, returning a Float64 scalar and empty identity 0."""
    _validate_float64(y)
    if y.is_scalar():
        return Noun(0.0 + y.float_value)
    var source = _ListSource(y.float_values)
    return Noun(0.0 + _pairwise_sum(source, 0, len(y.float_values)))


def _source_axis_sum[S: _Float64Source](
    source: S, start: Int, extent: Int, inner: Int,
) -> Float64:
    if inner == 1:
        return 0.0 + _pairwise_sum(source, start, extent)
    var total = Float64(0.0)
    for coordinate in range(extent):
        total += source.at(start + coordinate * inner)
    return total


def numpy_sum(y: Noun, axis: Int) raises -> Noun:
    """Sum one signed axis; scalar nouns accept NumPy's axes 0 and -1."""
    _validate_float64(y)
    if y.is_scalar():
        if axis != 0 and axis != -1:
            raise Error("numpy axis out of range")
        return Noun(0.0 + y.float_value)
    var normalized = _axis(y.rank, axis)
    var input_dims = y.dims()
    var dims = List[Int]()
    for current in range(y.rank):
        if current != normalized:
            dims.append(input_dims[current])
    var count = _output_size(dims)
    var extent = input_dims[normalized]
    if len(dims) == 0:
        return Noun(0.0 + _pairwise_sum(_ListSource(y.float_values), 0, extent))
    var data = List[Float64](length=count, fill=0.0)
    if count == 0 or extent == 0:
        return _owned_array(data^, dims)
    var inner = 1
    for trailing in range(normalized + 1, y.rank):
        inner *= input_dims[trailing]
    var source = _ListSource(y.float_values)
    for flat in range(count):
        var start = (flat // inner) * extent * inner + flat % inner
        data[flat] = _source_axis_sum(source, start, extent, inner)
    return _owned_array(data^, dims)
