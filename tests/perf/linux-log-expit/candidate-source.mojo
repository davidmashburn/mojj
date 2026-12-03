"""Compose a unary Float64 map with NumPy's existing sum kernel."""

from std.math import isnan
from std.memory import bitcast

from ._float64 import _rounded_intermediate
from ._numpy_layout import _validate_float64
from ._pairwise_sum import _Float64Source
from ._syntax import Kind, Syntax
from .core import ScalarOp
from .nouns import Noun
from .numpy_reductions import _Sum
from .numpy_unary import _Absolute, _Registry, _WordAbsolute
from .scipy_entropy import Entr, _WordEntr
from .scipy_special import LogExpit, _WordLogExpit


@fieldwise_init
struct _MappedValues[Op: ScalarOp, origin: Origin[mut=False]](_Float64Source):
    var values: Pointer[Float64, Self.origin]

    def at(self, index: Int) -> Float64:
        return _rounded_intermediate(Self.Op.apply(self.values[unsafe_offset=index]))


comptime _MappedUnaryRegistry = _Registry[_WordAbsolute, _WordEntr, _WordLogExpit]


def _mapped_producer_index(ast: Syntax, index: Int) -> Int:
    var n = ast.nodes[index]
    var producer = ast.nodes[n.b]
    return _MappedUnaryRegistry.index(ast.name_at(producer.position))


def _supports_mapped_numpy_sum(ast: Syntax, index: Int) -> Bool:
    var n = ast.nodes[index]
    if n.kind != Kind.COMPOSE:
        return False
    var consumer = ast.nodes[n.a]
    if consumer.kind not in (Kind.NUMPY_SUM, Kind.NUMPY_MEAN) or consumer.a != 0:
        return False
    var producer = ast.nodes[n.b]
    if producer.kind != Kind.SCIENTIFIC_UNARY:
        return False
    return _MappedUnaryRegistry.index(ast.name_at(producer.position)) >= 0


@always_inline
def _conflicting_nan(x: Float64, result: UInt64) -> Bool:
    # IEEE binary64 NaNs have magnitude above infinity and quiet bit 51.
    var bits = bitcast[DType.uint64](x)
    var magnitude = bits & 0x7fffffffffffffff
    var quiet = bits | 0x0008000000000000
    return (magnitude > 0x7ff0000000000000) & (quiet != result)


def _single_nan_payload[S: _Float64Source](source: S, count: Int, value: Float64) -> Bool:
    # These maps cannot produce opposing infinities, so a NaN sum comes from NaN data.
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


def _raw_nan_payloads_agree[Op: ScalarOp, origin: Origin[mut=False]](
    values: Pointer[Float64, origin], count: Int,
) -> Bool:
    # LogExpit only; actual mapped NaN bits determine conflict identity.
    var found = False
    var result = UInt64(0)
    for i in range(count):
        var raw = values[unsafe_offset=i]
        var bits = bitcast[DType.uint64](raw)
        if (bits & 0x7fffffffffffffff) > 0x7ff0000000000000:
            var mapped = _rounded_intermediate(Op.apply(raw))
            var quiet = bitcast[DType.uint64](mapped) | 0x0008000000000000
            if found and quiet != result:
                return False
            result = quiet
            found = True
    return True


def _mapped_numpy_sum_kernel[mean: Bool, Op: ScalarOp](y: Noun) raises -> Optional[Float64]:
    if y.is_scalar():
        return None
    _validate_float64(y)
    var source = _MappedValues[Op, origin_of(y.float_values)](
        y.float_values.unsafe_ptr()
    )
    var count = y.length()
    comptime if Op == LogExpit:
        if not _raw_nan_payloads_agree[Op](source.values, count):
            return None
    var value = _Sum[mean].source_lane(source, 0, count, 1)
    comptime if Op != LogExpit:
        if isnan(value) and not _single_nan_payload(source, count, value):
            return None
    return value


def _mapped_numpy_sum[mean: Bool, producer_index: Int](y: Noun) raises -> Optional[Float64]:
    comptime if producer_index == 0:
        return _mapped_numpy_sum_kernel[mean, _Absolute](y)
    elif producer_index == 1:
        return _mapped_numpy_sum_kernel[mean, Entr](y)
    else:
        return _mapped_numpy_sum_kernel[mean, LogExpit](y)
