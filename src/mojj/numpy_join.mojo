"""Concatenate and stack sequences of owned Bool, Int64 and Float64 nouns."""

from std.sys import size_of

from ._noun_storage import _validate_owned
from ._numpy_layout import _axis, _numpy_shape_size
from .arrays import _promote, _write_block, _zero_vector
from .nouns import Noun, NounDType


def _item_bytes(dtype: NounDType) -> Int:
    return size_of[Bool]() if dtype == NounDType.BOOL else size_of[Float64]()


def _join_shape[stack: Bool](inputs: List[Noun], axis: Optional[Int]) raises -> Tuple[List[Int], Int]:
    ref first = inputs[0]
    var dims = first.dims()
    comptime if stack:
        var selected = _axis(first.rank + 1, axis.value())
        for j in range(len(inputs)):
            ref y = inputs[j]
            if not first.same_shape(y):
                raise Error("numpy_stack requires matching shapes")
        dims.insert(selected, len(inputs))
        return (dims^, selected)
    var selected = 0
    if axis:
        if first.is_scalar():
            raise Error("numpy_concatenate requires arrays with at least one dimension")
        selected = _axis(first.rank, axis.value())
    else:
        dims = [0]
    var total = 0
    for j in range(len(inputs)):
        ref y = inputs[j]
        var extent = y.length()
        if axis:
            if y.rank != first.rank:
                raise Error("numpy_concatenate requires matching ranks")
            for i in range(first.rank):
                if i != selected and first._axis_length(i) != y._axis_length(i):
                    raise Error("numpy_concatenate requires matching non-concatenation axes")
            extent = y._axis_length(selected)
        if extent > Int.MAX - total:
            raise Error("numpy_concatenate axis length overflows Int")
        total += extent
    dims[selected] = total
    return (dims^, selected)


def _copy_blocks(inputs: List[Noun], outer: Int, mut out: Noun) raises:
    var chunks = List[Int](capacity=len(inputs))
    for j in range(len(inputs)):
        chunks.append(inputs[j].length() // outer)
    var dest = 0
    for block in range(outer):
        for j in range(len(inputs)):
            var count = chunks[j]
            if count:
                _write_block(inputs[j], block * count, count, out, dest)
                dest += count


def _join[stack: Bool](inputs: List[Noun], axis: Optional[Int]) raises -> Noun:
    if len(inputs) == 0:
        raise Error("numpy join requires at least one input")
    var dtype = NounDType.BOOL
    for j in range(len(inputs)):
        ref y = inputs[j]
        _validate_owned(y)
        _ = _numpy_shape_size["numpy join input"](y.dims(), _item_bytes(y.dtype))
        dtype = _promote(dtype, y.dtype)
    var layout = _join_shape[stack](inputs, axis)
    ref dims = layout[0]
    var selected = layout[1]
    var size = _numpy_shape_size["numpy join output"](dims, _item_bytes(dtype))
    var result = _zero_vector(dtype, size)
    if size:
        # Each common prefix selects one contiguous block from every source.
        var outer = 1
        for i in range(selected):
            outer *= dims[i]
        _copy_blocks(inputs, outer, result)
    result.set_shape(dims)
    return result^


def numpy_concatenate(inputs: List[Noun], axis: Optional[Int] = 0) raises -> Noun:
    """Join along an existing axis. None flattens each input in C order."""
    return _join[False](inputs, axis)


def numpy_stack(inputs: List[Noun], axis: Int = 0) raises -> Noun:
    """Insert an axis at the signed position and stack equal-shaped inputs."""
    return _join[True](inputs, axis)
