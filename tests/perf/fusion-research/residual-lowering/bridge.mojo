"""Dispatch an extracted four-byte plan to the existing residual trial kernel.

No expression is supplied here. The Python matcher derives operand slots and
axis from the actual prepared callable. Refusal always asks for eager replay.
"""
from std.math import isfinite
from array_runtime import ArrayResult, ArrayView
from native import mojj_python_release_array
from trial import _run, _eligible


struct Region(ImplicitlyCopyable):
    var code: UInt8

    def __init__(out self, code: UInt8):
        self.code = code

    comptime RESIDUAL_ROW_SUM = Self(1)


comptime REPLAY = Int32(5)
comptime AXIS_LAST = UInt8(1)
comptime AXIS_ROWS = UInt8(3)


@export
def lowered_run(
    plan: Optional[Pointer[UInt8, ImmutAnyOrigin]], size: Int,
    views: Optional[Pointer[ArrayView, ImmutAnyOrigin]], nviews: Int,
    output: Optional[Pointer[ArrayResult, MutAnyOrigin]],
    diagnostic: Optional[Pointer[UInt8, MutAnyOrigin]], capacity: Int,
) abi("C") -> Int32:
    if not plan or size != 4 or not views or not output or nviews < 1 or nviews > 2:
        return REPLAY
    if UInt(views.value()) % 8 or UInt(output.value()) % 8:
        return REPLAY
    var code = plan.value()
    if code[] != Region.RESIDUAL_ROW_SUM.code:
        return REPLAY
    var left = Int(code[unsafe_offset=1])
    var right = Int(code[unsafe_offset=2])
    var axis = code[unsafe_offset=3]
    if left >= nviews or right >= nviews or (axis != AXIS_LAST and axis != AXIS_ROWS):
        return REPLAY
    try:
        # Do not skip descriptor guards for empty results. On any failure, the
        # original evaluator determines the public exception and its order.
        for slot in range(nviews):
            _ = views.value()[unsafe_offset=slot].validated_shape()
        var a = views.value()[unsafe_offset=left].copy()
        var b = views.value()[unsafe_offset=right].copy()
        if not _eligible(a, b):
            return REPLAY
        # Conservative: replay ALL nonfinite inputs, even in zero output rows.
        # The prior kernel additionally replays a NaN result. No NaN payload
        # contract is inferred from the finite loop or a few payload samples.
        for slot in range(nviews):
            var view = views.value()[unsafe_offset=slot].copy()
            for i in range(view.count):
                if not isfinite(view.data.value()[unsafe_offset=i]):
                    return REPLAY
        var ordered = List[ArrayView]()
        ordered.append(a^)
        ordered.append(b^)
        # _run's existing ABI erases origins. This table is private to this
        # synchronous call; keep its owner in use until the call has returned.
        var borrowed = Pointer[ArrayView, ImmutAnyOrigin](
            unsafe_from_address=Int(UInt(ordered.unsafe_ptr()))
        )
        var status = _run(borrowed, 2, output, diagnostic, capacity, True)
        ordered.clear()
        return status
    except:
        return REPLAY


@export
def lowered_release(address: UInt) abi("C"):
    mojj_python_release_array(address)
