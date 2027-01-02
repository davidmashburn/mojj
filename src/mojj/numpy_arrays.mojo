"""Trailing-axis broadcasting and first differences for owned NumPy nouns."""

from std.collections import List
from std.ffi import external_call
from std.math import isinf, isnan
from std.memory import bitcast

from ._numpy_layout import _axis, _output_size, _owned_array, _validate_bool, _validate_float64, _validate_int64
from ._verb_base import WHOLE_NOUN_RANK, Verb
from .verbs import Divide, Minus, Plus, Times
from .scientific import diff
from .nouns import Noun
from .numpy_reductions import _Float64Source, _source_axis_sum, numpy_sum


@always_inline
def _add_int64(left: Int, right: Int) raises -> Int:
    return Int(bitcast[DType.int64](UInt64(left) + UInt64(right)))


@always_inline
def _subtract_int64(left: Int, right: Int) raises -> Int:
    return Int(bitcast[DType.int64](UInt64(left) - UInt64(right)))


@always_inline
def _multiply_int64(left: Int, right: Int) raises -> Int:
    return Int(bitcast[DType.int64](UInt64(left) * UInt64(right)))


@always_inline
def _apply_mask[op: def(Int, Int) raises thin -> Int, mask_left: Bool](
    mask: Bool, value: Int,
) raises -> Int:
    comptime if mask_left:
        return op(Int(mask), value)
    else:
        return op(value, Int(mask))


def _mixed_integer[op: def(Int, Int) raises thin -> Int, mask_left: Bool](
    mask: Noun, values: Noun,
) raises -> Noun:
    _validate_bool(mask)
    _validate_int64(values)
    if mask.is_scalar() and values.is_scalar():
        return Noun(_apply_mask[op, mask_left](mask.bool_value, values.int_value))
    # Read Bool atoms in place. Only the result needs Int64 storage.
    var dims = List[Int]()
    var data = _broadcast_arrays[Bool, Int, Int, _apply_mask[op, mask_left]](
        mask, values, mask.bool_value, values.int_value, mask.bool_values, values.int_values, 0, dims
    )
    return _owned_array(data^, dims)


@always_inline
def _either(left: Bool, right: Bool) raises -> Bool:
    return left or right


@always_inline
def _both(left: Bool, right: Bool) raises -> Bool:
    return left and right


@always_inline
def _changed(left: Bool, right: Bool) raises -> Bool:
    return left != right


def _boolean_broadcast[op: def(Bool, Bool) raises thin -> Bool](x: Noun, y: Noun) raises -> Noun:
    _validate_bool(x)
    _validate_bool(y)
    if x.is_scalar() and y.is_scalar():
        return Noun(op(x.bool_value, y.bool_value))
    var dims = List[Int]()
    var data = _broadcast_arrays[Bool, Bool, Bool, op](
        x, y, x.bool_value, y.bool_value, x.bool_values, y.bool_values, False, dims
    )
    return _owned_array(data^, dims)


def _numeric_broadcast[Op: Verb, int_op: def(Int, Int) raises thin -> Int](
    x: Noun, y: Noun,
) raises -> Noun:
    if x.is_int() and y.is_int():
        _validate_int64(x)
        _validate_int64(y)
        if x.is_scalar() and y.is_scalar():
            return Noun(int_op(x.int_value, y.int_value))
        var dims = List[Int]()
        var data = _broadcast_arrays[Int, Int, Int, int_op](
            x, y, x.int_value, y.int_value, x.int_values, y.int_values, 0, dims
        )
        return _owned_array(data^, dims)
    if x.is_bool() and y.is_int():
        return _mixed_integer[int_op, True](x, y)
    if x.is_int() and y.is_bool():
        return _mixed_integer[int_op, False](y, x)
    if not x.is_float64() or not y.is_float64():
        raise Error(
            "NumPy arithmetic operands require Float64 or Int64 nouns of the same dtype"
            " or one Bool and one Int64 noun"
        )
    return _broadcast[Op](x, y)


def numpy_add(x: Noun, y: Noun) raises -> Noun:
    """Add numeric nouns with Int64 wraparound, or take the logical OR of two masks."""
    if x.is_bool() and y.is_bool():
        return _boolean_broadcast[_either](x, y)
    return _numeric_broadcast[Plus, _add_int64](x, y)


def numpy_subtract(x: Noun, y: Noun) raises -> Noun:
    """Subtract like-typed Float64/Int64 or mixed Bool/Int64 nouns. Integer results wrap modulo 2**64."""
    return _numeric_broadcast[Minus, _subtract_int64](x, y)


def numpy_multiply(x: Noun, y: Noun) raises -> Noun:
    """Multiply numeric nouns with Int64 wraparound, or take the logical AND of two masks."""
    if x.is_bool() and y.is_bool():
        return _boolean_broadcast[_both](x, y)
    return _numeric_broadcast[Times, _multiply_int64](x, y)


def numpy_divide(x: Noun, y: Noun) raises -> Noun:
    """Divide Float64 nouns using NumPy trailing-axis broadcasting."""
    return _broadcast[Divide](x, y)


comptime _QuietNanBit = UInt64(1) << 51


@always_inline
def _nan[signaling_only: Bool](value: Float64) -> Bool:
    var magnitude = bitcast[DType.uint64](value) & 0x7fffffffffffffff
    return (magnitude > 0x7ff0000000000000) & (not signaling_only or (magnitude & _QuietNanBit) == 0)


def _has_nan[signaling_only: Bool = False](y: Noun) -> Bool:
    if y.is_scalar():
        return _nan[signaling_only](y.float_value)
    for value in y.float_values:
        if _nan[signaling_only](value):
            return True
    return False


def _all_finite(y: Noun) -> Bool:
    """Inspect validated Float64 storage without evaluating a signaling NaN."""
    comptime exponent = UInt64(0x7ff0000000000000)
    if y.is_scalar():
        return (bitcast[DType.uint64](y.float_value) & exponent) != exponent
    for value in y.float_values:
        if (bitcast[DType.uint64](value) & exponent) == exponent:
            return False
    return True


def _has_signaling_nan(y: Noun) -> Bool:
    return _has_nan[True](y)


@always_inline
def _maximum_float64(left: Float64, right: Float64) raises -> Float64:
    # Sign reversal exchanges the two zero preferences. Flipping the selected
    # NaN back restores its sign while retaining the quiet bit set by minimum.
    return -_minimum_float64(-left, -right)


struct _NumpyMaximum(Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("numpy_maximum requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error("numpy_maximum requires two arguments")

    @staticmethod
    def describe() -> String:
        return "numpy_maximum"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def has_float64_dyad() -> Bool:
        return True

    @staticmethod
    def float64_dyad(left: Float64, right: Float64) raises -> Float64:
        return _maximum_float64(left, right)


def numpy_maximum(x: Noun, y: Noun) raises -> Noun:
    """Elementwise maximum of two broadcastable Float64 nouns."""
    return _broadcast[_NumpyMaximum](x, y)


@always_inline
def _minimum_float64(left: Float64, right: Float64) raises -> Float64:
    if isnan(left):
        return bitcast[DType.float64](bitcast[DType.uint64](left) | _QuietNanBit)
    if isnan(right):
        return bitcast[DType.float64](bitcast[DType.uint64](right) | _QuietNanBit)
    if left < right:
        return left
    if right < left:
        return right
    if bitcast[DType.uint64](right) >> 63:
        return right
    return left


struct _NumpyMinimum(Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("numpy_minimum requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error("numpy_minimum requires two arguments")

    @staticmethod
    def describe() -> String:
        return "numpy_minimum"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def has_float64_dyad() -> Bool:
        return True

    @staticmethod
    def float64_dyad(left: Float64, right: Float64) raises -> Float64:
        return _minimum_float64(left, right)


def numpy_minimum(x: Noun, y: Noun) raises -> Noun:
    """Elementwise minimum of two broadcastable Float64 nouns."""
    return _broadcast[_NumpyMinimum](x, y)


@always_inline
def _copysign_float64(magnitude: Float64, sign: Float64) -> Float64:
    return external_call["copysign", Float64](magnitude, sign)


struct _NumpyCopysign(Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("numpy_copysign requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error("numpy_copysign requires two arguments")

    @staticmethod
    def describe() -> String:
        return "numpy_copysign"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def has_float64_dyad() -> Bool:
        return True

    @staticmethod
    def float64_dyad(left: Float64, right: Float64) raises -> Float64:
        return _copysign_float64(left, right)


def numpy_copysign(x: Noun, y: Noun) raises -> Noun:
    """Elementwise copysign of two broadcastable Float64 nouns."""
    return _broadcast[_NumpyCopysign](x, y)


@always_inline
def _arctan2_float64(y: Float64, x: Float64) -> Float64:
    return external_call["atan2", Float64](y, x)


struct _NumpyArctan2(Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("numpy_arctan2 requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error("numpy_arctan2 requires two arguments")

    @staticmethod
    def describe() -> String:
        return "numpy_arctan2"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def has_float64_dyad() -> Bool:
        return True

    @staticmethod
    def float64_dyad(left: Float64, right: Float64) raises -> Float64:
        return _arctan2_float64(left, right)


def numpy_arctan2(x: Noun, y: Noun) raises -> Noun:
    """Elementwise arctan2 of two broadcastable Float64 nouns."""
    return _broadcast[_NumpyArctan2](x, y)


@always_inline
def _hypot_float64(left: Float64, right: Float64) -> Float64:
    return external_call["hypot", Float64](left, right)


struct _NumpyHypot(Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("numpy_hypot requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error("numpy_hypot requires two arguments")

    @staticmethod
    def describe() -> String:
        return "numpy_hypot"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def has_float64_dyad() -> Bool:
        return True

    @staticmethod
    def float64_dyad(left: Float64, right: Float64) raises -> Float64:
        return _hypot_float64(left, right)


def numpy_hypot(x: Noun, y: Noun) raises -> Noun:
    """Elementwise hypot of two broadcastable Float64 nouns."""
    return _broadcast[_NumpyHypot](x, y)


@always_inline
def _logaddexp_float64(left: Float64, right: Float64) raises -> Float64:
    if isnan(left):
        return bitcast[DType.float64](bitcast[DType.uint64](left) | _QuietNanBit)
    if isnan(right):
        return bitcast[DType.float64](bitcast[DType.uint64](right) | _QuietNanBit)
    if left == right:
        if isinf(left):
            return left
        return left + external_call["log", Float64](2.0)
    if left > right:
        return left + external_call["log1p", Float64](external_call["exp", Float64](right - left))
    return right + external_call["log1p", Float64](external_call["exp", Float64](left - right))


struct _NumpyLogaddexp(Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("numpy_logaddexp requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error("numpy_logaddexp requires two arguments")

    @staticmethod
    def describe() -> String:
        return "numpy_logaddexp"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def has_float64_dyad() -> Bool:
        return True

    @staticmethod
    def float64_dyad(left: Float64, right: Float64) raises -> Float64:
        return _logaddexp_float64(left, right)


def numpy_logaddexp(x: Noun, y: Noun) raises -> Noun:
    """Elementwise logaddexp of two broadcastable Float64 nouns."""
    return _broadcast[_NumpyLogaddexp](x, y)


@always_inline
def _nextafter_float64(left: Float64, right: Float64) -> Float64:
    return external_call["nextafter", Float64](left, right)


struct _NumpyNextafter(Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("numpy_nextafter requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error("numpy_nextafter requires two arguments")

    @staticmethod
    def describe() -> String:
        return "numpy_nextafter"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def has_float64_dyad() -> Bool:
        return True

    @staticmethod
    def float64_dyad(left: Float64, right: Float64) raises -> Float64:
        return _nextafter_float64(left, right)


def numpy_nextafter(x: Noun, y: Noun) raises -> Noun:
    """Elementwise nextafter of two broadcastable Float64 nouns."""
    return _broadcast[_NumpyNextafter](x, y)


@always_inline
def _power_float64(left: Float64, right: Float64) -> Float64:
    # Keep the two power identities even for a signaling NaN on glibc.
    if left == 1.0 or right == 0.0:
        return 1.0
    return external_call["pow", Float64](left, right)


struct _NumpyPower(Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("numpy_power requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error("numpy_power requires two arguments")

    @staticmethod
    def describe() -> String:
        return "numpy_power"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def has_float64_dyad() -> Bool:
        return True

    @staticmethod
    def float64_dyad(left: Float64, right: Float64) raises -> Float64:
        return _power_float64(left, right)


def numpy_power(x: Noun, y: Noun) raises -> Noun:
    """Elementwise power of two broadcastable Float64 nouns (base, exponent)."""
    return _broadcast[_NumpyPower](x, y)


@always_inline
def _fmod_float64(left: Float64, right: Float64) -> Float64:
    return external_call["fmod", Float64](left, right)


struct _NumpyFmod(Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("numpy_fmod requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error("numpy_fmod requires two arguments")

    @staticmethod
    def describe() -> String:
        return "numpy_fmod"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def has_float64_dyad() -> Bool:
        return True

    @staticmethod
    def float64_dyad(left: Float64, right: Float64) raises -> Float64:
        return _fmod_float64(left, right)


def numpy_fmod(x: Noun, y: Noun) raises -> Noun:
    """Elementwise fmod of two broadcastable Float64 nouns."""
    return _broadcast[_NumpyFmod](x, y)


comptime _QUIET_NAN_BITS = UInt64(0x7ff8000000000000)


@always_inline
def _heaviside_float64(x: Float64, h0: Float64) -> Float64:
    if isnan(x):
        return bitcast[DType.float64](_QUIET_NAN_BITS)
    if x > 0.0:
        return 1.0
    if x < 0.0:
        return 0.0
    return h0


struct _NumpyHeaviside(Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("numpy_heaviside requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error("numpy_heaviside requires two arguments")

    @staticmethod
    def describe() -> String:
        return "numpy_heaviside"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def has_float64_dyad() -> Bool:
        return True

    @staticmethod
    def float64_dyad(left: Float64, right: Float64) raises -> Float64:
        return _heaviside_float64(left, right)


def numpy_heaviside(x: Noun, y: Noun) raises -> Noun:
    """Elementwise heaviside of two broadcastable Float64 nouns."""
    return _broadcast[_NumpyHeaviside](x, y)


def _broadcast[Op: Verb](x: Noun, y: Noun) raises -> Noun:
    _validate_float64(x)
    _validate_float64(y)
    if x.is_scalar() and y.is_scalar():
        return Noun(Op.float64_dyad(x.float_value, y.float_value))
    var dims = List[Int]()
    var data = _broadcast_arrays[Float64, Float64, Float64, Op.float64_dyad](
        x, y, x.float_value, y.float_value, x.float_values, y.float_values, 0.0, dims
    )
    return _owned_array(data^, dims)


@fieldwise_init
struct _BroadcastAxis(ImplicitlyCopyable):
    var extent: Int
    var left: Int
    var right: Int
    var coordinate: Int


def _broadcast_arrays[
    L: ImplicitlyCopyable & Deinitable,
    R: ImplicitlyCopyable & Deinitable,
    T: ImplicitlyCopyable & Deinitable,
    op: def(L, R) raises thin -> T,
](
    x: Noun, y: Noun, x_scalar: L, y_scalar: R, left_data: List[L], right_data: List[R], zero: T,
    mut dims: List[Int],
) raises -> List[T]:
    var left_dims = x.dims()
    var right_dims = y.dims()
    var rank = max(x.rank, y.rank)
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
    var data = List[T](length=count, fill=zero)
    # Empty shapes may have enormous axes: no strides are needed for them.
    if count == 0:
        return data^
    if x.is_scalar():
        for flat in range(count):
            data[flat] = op(x_scalar, right_data[flat])
        return data^
    if y.is_scalar():
        for flat in range(count):
            data[flat] = op(left_data[flat], y_scalar)
        return data^
    if x.same_shape(y):
        for flat in range(count):
            data[flat] = op(left_data[flat], right_data[flat])
        return data^
    if count == 1:
        data[0] = op(left_data[0], right_data[0])
        return data^
    # Iterate contiguous inner runs. Carry source offsets over the remaining
    # dimensions once per run. Singleton dimensions consume no coordinates.
    var axes = List[_BroadcastAxis](capacity=rank)
    var left_stride = 1
    var right_stride = 1
    for k in range(rank - 1, -1, -1):
        var li = k - (rank - x.rank)
        var ri = k - (rank - y.rank)
        var le = left_dims[li] if li >= 0 else 1
        var re = right_dims[ri] if ri >= 0 else 1
        if dims[k] > 1:
            var ls = left_stride if le > 1 else 0
            var rs = right_stride if re > 1 else 0
            var merge = False
            if len(axes):
                var last = axes[len(axes) - 1]
                merge = ls == last.left * last.extent and rs == last.right * last.extent
            if merge:
                axes[len(axes) - 1].extent *= dims[k]
            else:
                axes.append(_BroadcastAxis(dims[k], ls, rs, 0))
        left_stride *= le
        right_stride *= re
    var inner = axes[0]
    var left = 0
    var right = 0
    for offset in range(0, count, inner.extent):
        if inner.left == 0:
            for j in range(inner.extent):
                data[offset + j] = op(left_data[left], right_data[right + j])
        elif inner.right == 0:
            for j in range(inner.extent):
                data[offset + j] = op(left_data[left + j], right_data[right])
        else:
            for j in range(inner.extent):
                data[offset + j] = op(left_data[left + j], right_data[right + j])
        for i in range(1, len(axes)):
            var axis = axes[i]
            if axis.coordinate + 1 < axis.extent:
                axes[i].coordinate += 1
                left += axis.left
                right += axis.right
                break
            left -= axis.coordinate * axis.left
            right -= axis.coordinate * axis.right
            axes[i].coordinate = 0
    return data^


def _difference_values[T: ImplicitlyCopyable & Deinitable, subtract: def(T, T) raises thin -> T](
    values: List[T], dims: List[Int], selected: Int, zero: T,
) raises -> List[T]:
    var count = _output_size(dims)
    var data = List[T](length=count, fill=zero)
    if count:
        var inner = 1
        for trailing in range(selected + 1, len(dims)):
            inner *= dims[trailing]
        var output_block = dims[selected] * inner
        for flat in range(count):
            var source = flat + (flat // output_block) * inner
            data[flat] = subtract(values[source + inner], values[source])
    return data^


def _validate_diff_input(y: Noun) raises:
    if y.is_bool():
        _validate_bool(y)
    elif y.is_int():
        _validate_int64(y)
    else:
        _validate_float64(y)
    if y.is_scalar():
        raise Error("numpy_diff requires an array with at least one axis")


def numpy_diff(y: Noun, axis: Int = -1) raises -> Noun:
    """Return forward differences along one axis, or adjacent changes for a Boolean mask."""
    _validate_diff_input(y)
    var selected = _axis(y.rank, axis)
    if y.is_vector() and y.is_float64():
        return Noun.from_owned_float64(diff(y.float_values))
    var dims = y.dims()
    dims[selected] = max(dims[selected] - 1, 0)
    if y.is_bool():
        return _owned_array(_difference_values[Bool, _changed](y.bool_values, dims, selected, False), dims)
    if y.is_int():
        return _owned_array(_difference_values[Int, _subtract_int64](y.int_values, dims, selected, 0), dims)
    return _owned_array(_difference_values[Float64, Minus.float64_dyad](y.float_values, dims, selected, 0.0), dims)
