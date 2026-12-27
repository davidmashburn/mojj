"""Compose ordered Float64 maps with NumPy's existing sum kernel."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast

from ._float64 import _rounded_intermediate
from ._numpy_layout import _validate_float64
from ._optimizer import _FoldPlan, _fold_plan, _mapped_value
from ._pairwise_sum import _Float64Source
from ._syntax import Kind, Syntax
from .core import ScalarOp
from .nouns import Noun
from .numpy_reductions import _Sum
from .numpy_unary import _MappedUnaryRegistry, _WordAbsolute, _WordSquare
from .scipy_entropy import _WordEntr


def _map_codes[count: Int](maps: List[Kind]) -> Array[Int, count]:
    # A List embedded in a generic source type can expand into a linker
    # symbol larger than the Mach-O limit. Keep just the fixed operation codes.
    var codes = Array[Int, count](fill=0)
    for i in range(count):
        codes[i] = maps[i].code
    return codes^


@fieldwise_init
struct _MappedValues[
    Op: ScalarOp, origin: Origin[mut=False],
    count: Int = 0, codes: Array[Int, count] = Array[Int, count](fill=0),
](_Float64Source):
    var values: Pointer[Float64, Self.origin]

    def at(self, index: Int) -> Float64:
        var value = self.values[unsafe_offset=index]
        comptime for i in range(Self.count):
            value = _mapped_value[Self.codes[i]](value)
        return _rounded_intermediate(Self.Op.apply(value))


def _supports_mapped_numpy_sum(ast: Syntax, index: Int) -> Bool:
    return _fold_plan(ast, index).input == _FoldPlan.PAIRWISE


@always_inline
def _conflicting_nan(x: Float64, result: UInt64) -> Bool:
    # IEEE binary64 NaNs have magnitude above infinity and quiet bit 51.
    var bits = bitcast[DType.uint64](x)
    var magnitude = bits & 0x7fffffffffffffff
    var quiet = bits | 0x0008000000000000
    return (magnitude > 0x7ff0000000000000) & (quiet != result)


def _single_nan_payload[S: _Float64Source](source: S, count: Int, value: Float64) -> Bool:
    # Squares and magnitudes are nonnegative. Entr is bounded above.
    # None of these reductions can combine opposite infinities.
    # Every addition quiets NaNs. A different payload or sign can make operand
    # selection visible, requiring the original eager loop.
    var result = bitcast[DType.uint64](value)
    # Check a block at once to keep the exceptional scan vectorizable.
    var full = count - count % 8
    for start in range(0, full, 8):
        var conflict = False
        comptime for lane in range(8):
            conflict |= _conflicting_nan(source.at(start + lane), result)
        if conflict:
            return False
    for i in range(full, count):
        if _conflicting_nan(source.at(i), result):
            return False
    return True


def _mapped_numpy_sum_kernel[mean: Bool, Op: ScalarOp, maps: List[Kind]](y: Noun) raises -> Optional[Float64]:
    # Integer maps have their own dtype and overflow rules.
    if y.is_scalar() or not y.is_float64():
        return None
    # Primitive maps may ignore malformed inactive storage or fail during
    # shape agreement. Replay the original path when validation fails.
    try:
        _validate_float64(y)
    except:
        return None
    comptime count_maps = len(maps)
    comptime codes = _map_codes[count_maps](maps)
    var source = _MappedValues[Op, origin_of(y.float_values), count_maps, codes](
        y.float_values.unsafe_ptr()
    )
    var count = y.length()
    var value = _Sum[mean].source_lane(source, 0, count, 1)
    if isnan(value) and not _single_nan_payload(source, count, value):
        return None
    return value


def _mapped_numpy_sum[mean: Bool, producer_index: Int, maps: List[Kind] = List[Kind]()](y: Noun) raises -> Optional[Float64]:
    comptime if producer_index == _MappedUnaryRegistry.index(_WordAbsolute.describe()):
        return _mapped_numpy_sum_kernel[mean, _WordAbsolute.Op, maps](y)
    elif producer_index == _MappedUnaryRegistry.index(_WordEntr.describe()):
        return _mapped_numpy_sum_kernel[mean, _WordEntr.Op, maps](y)
    else:
        comptime assert producer_index == _MappedUnaryRegistry.index(_WordSquare.describe())
        return _mapped_numpy_sum_kernel[mean, _WordSquare.Op, maps](y)
