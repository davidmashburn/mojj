"""Laboratory alternatives for one signed-axis reduction of a total classifier."""

from std.sys import size_of

from mojj import Noun
from mojj._numpy_layout import _axis, _numpy_shape_size
from mojj.nouns import VECTOR_RANK
from mojj.numpy_predicates import _classify, _negative, _Predicate, _test, _validate_predicate_input
from mojj.numpy_truth import _reduce, _scalar, _truth, _Truth


struct Arm:
    comptime EAGER = 0
    comptime DIRECT = 1
    comptime TILED = 2
    comptime CONSTANT = 3
    comptime GUARDED = 4
    comptime STREAM = 5
    comptime PUBLIC = 6
    comptime MATERIALIZED = 7


def constant[value: Bool, T: ImplicitlyCopyable](x: T) -> Bool:
    return value


def tiled[
    stream: Bool, kind: Int, T: ImplicitlyCopyable & Deinitable, test: def(T) thin -> Bool
](y: Noun, scalar: T, data: List[T], axis: Int,) raises -> Noun:
    if y.rank <= VECTOR_RANK:
        return _reduce[kind, T, test](y, scalar, data, axis, False)
    var selected = _axis(y.rank, axis)
    var dims = List[Int]()
    var inner = 1
    for k in range(y.rank):
        if k != selected:
            dims.append(y._axis_length(k))
        if k > selected:
            inner *= y._axis_length(k)
    var extent = y._axis_length(selected)
    comptime item_bytes = size_of[Int]() if kind == _Truth.COUNT else size_of[Bool]()
    var count = _numpy_shape_size["numpy truth result"](dims, item_bytes)
    var result = _scalar[kind](0)
    result.rank = VECTOR_RANK
    comptime if kind == _Truth.COUNT:
        result.int_values = List[Int](length=count, fill=0)
    else:
        result.bool_values = List[Bool](length=count, fill=kind == _Truth.ALL)
    if count and extent:
        for base in range(0, count, inner):
            var block = inner if stream else 64
            for col in range(0, inner, block):
                var stop = col + min(inner - col, block)
                var undecided = stop - col
                for row in range(extent):
                    var start = base * extent + row * inner
                    for i in range(col, stop):
                        var matched = test(data[start + i])
                        comptime if kind == _Truth.COUNT:
                            result.int_values[base + i] += Int(matched)
                        elif kind == _Truth.ANY:
                            undecided -= Int(matched and not result.bool_values[base + i])
                            result.bool_values[base + i] = matched or result.bool_values[base + i]
                        else:
                            undecided -= Int(not matched and result.bool_values[base + i])
                            result.bool_values[base + i] = matched and result.bool_values[base + i]
                    comptime if kind != _Truth.COUNT:
                        if undecided == 0:
                            break
    result.set_shape(dims)
    return result^


def constant_axis[kind: Int, value: Bool](y: Noun, axis: Int) raises -> Noun:
    var selected = _axis(max(1, y.rank), axis)
    if y.is_scalar():
        return _scalar[kind](Int(value))
    var extent = y._axis_length(selected)
    var reduced: Int
    comptime if kind == _Truth.COUNT:
        reduced = extent if value else 0
    elif kind == _Truth.ALL:
        reduced = Int(value or extent == 0)
    else:
        reduced = Int(value and extent != 0)
    if y.is_vector():
        return _scalar[kind](reduced)
    var dims = List[Int]()
    for k in range(y.rank):
        if k != selected:
            dims.append(y._axis_length(k))
    comptime item_bytes = size_of[Int]() if kind == _Truth.COUNT else size_of[Bool]()
    var count = _numpy_shape_size["numpy truth result"](dims, item_bytes)
    var result = _scalar[kind](0)
    result.rank = VECTOR_RANK
    comptime if kind == _Truth.COUNT:
        result.int_values = List[Int](length=count, fill=reduced)
    else:
        result.bool_values = List[Bool](length=count, fill=Bool(reduced))
    result.set_shape(dims)
    return result^


def mapped[
    arm: Int, kind: Int, T: ImplicitlyCopyable & Deinitable, test: def(T) thin -> Bool
](y: Noun, scalar: T, data: List[T], axis: Int,) raises -> Noun:
    comptime if arm != Arm.TILED and arm != Arm.STREAM:
        return _reduce[kind, T, test](y, scalar, data, axis, False)
    else:
        return tiled[arm == Arm.STREAM, kind, T, test](y, scalar, data, axis)


def evaluate[arm: Int, predicate: Int, kind: Int](y: Noun, axis: Int) raises -> Noun:
    comptime if arm == Arm.GUARDED:
        if y.is_float64() or (y.is_int() and predicate == _Predicate.SIGN):
            if y.rank > 1:
                var selected = axis if axis >= 0 else y.rank + axis
                if selected < 0 or selected >= y.rank or len(y._dimensions) != y.rank:
                    return evaluate[Arm.EAGER, predicate, kind](y, axis)
                for i in range(selected + 1, y.rank):
                    if y._dimensions[i] != 1:
                        return evaluate[Arm.EAGER, predicate, kind](y, axis)
        return evaluate[Arm.CONSTANT, predicate, kind](y, axis)
    elif arm == Arm.EAGER:
        return _truth[kind](_classify[predicate](y), axis, False)
    else:
        _validate_predicate_input(y)
        if y.is_float64():
            return mapped[arm, kind, Float64, _test[predicate]](y, y.float_value, y.float_values, axis)
        comptime if arm == Arm.CONSTANT:
            if y.is_bool() or (y.is_int() and predicate != _Predicate.SIGN):
                return constant_axis[kind, predicate == _Predicate.FINITE](y, axis)
        if y.is_int():
            comptime if predicate == _Predicate.SIGN:
                return mapped[arm, kind, Int, _negative](y, y.int_value, y.int_values, axis)
            else:
                return mapped[arm, kind, Int, constant[predicate == _Predicate.FINITE, Int]](
                    y, y.int_value, y.int_values, axis
                )
        return mapped[arm, kind, Bool, constant[predicate == _Predicate.FINITE, Bool]](
            y, y.bool_value, y.bool_values, axis
        )
