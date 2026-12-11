"""Trial-local specialization; no public lowering or ABI changes.

The Python harness binds exactly the existing unary-composition sentence.
Both descriptors are validated before the narrow rank/shape gate, even when
the result is empty. Unsupported broadcasts and NaN results request replay
in the installed wheel, using the original descriptors and program.
"""
from std.benchmark import keep
from std.math import isnan
from std.memory import bitcast
from std.memory.alloc import Layout, alloc
from std.time import perf_counter_ns
from array_runtime import ArrayResult, ArrayView, _array_data, _array_storage
from native import Status, _fail, mojj_python_release_array
from mojj import Noun, numpy_absolute, numpy_sqrt, numpy_subtract, numpy_sum
from mojj.core import Sqrt
from mojj.numpy_unary import _Absolute
from mojj.numpy_reductions import _source_axis_sum
from mojj._pairwise_sum import _Float64Source

comptime REPLAY = Int32(5)  # Consumed only by the experiment's Python adapter.


@fieldwise_init
struct _Residual[a: Origin[mut=False], b: Origin[mut=False]](_Float64Source):
    var values: Pointer[Float64, Self.a]
    var offsets: Pointer[Float64, Self.b]

    def at(self, index: Int) -> Float64:
        # Retain the public scalar operations, their order, and rounding.
        return Sqrt.apply(_Absolute.apply(
            self.values[unsafe_offset=index] - self.offsets[unsafe_offset=index]
        ))


def _eligible(a: ArrayView, offset: ArrayView) -> Bool:
    return a.rank == 2 and offset.rank == 1 and offset.first == a.second


def _fused(a: ArrayView, offset: ArrayView) raises -> Noun:
    if a.first > Int.MAX // 8:
        raise Error("numpy result storage byte count overflows Int")
    var values = List[Float64](capacity=a.first)
    for row in range(a.first):
        # Empty rows never dereference either input, including null buffers.
        var value = Float64(0.0)
        if a.second:
            var source = _Residual(
                a.data.value().unsafe_offset(row * a.second), offset.data.value()
            )
            value = _source_axis_sum(source, 0, a.second, 1)
        values.append(value)
    return Noun.from_owned_float64(values^)


def _has_nan(y: Noun) -> Bool:
    for value in y.float_values:
        if isnan(value):
            return True
    return False


def _eager(x: Noun, y: Noun) raises -> Noun:
    return numpy_sum(numpy_sqrt(numpy_absolute(numpy_subtract(x, y))), 1)


def _run(
    views: Optional[Pointer[ArrayView, ImmutAnyOrigin]], nviews: Int,
    output: Optional[Pointer[ArrayResult, MutAnyOrigin]],
    diagnostic: Optional[Pointer[UInt8, MutAnyOrigin]], capacity: Int,
    guard: Bool,
) -> Int32:
    if capacity < 0 or (capacity > 0 and not diagnostic):
        return Status.INVALID_ARGUMENT.code
    if not views or nviews != 2 or not output:
        return _fail(Status.INVALID_ARGUMENT, "invalid trial descriptors", diagnostic, capacity)
    if UInt(views.value()) % 8 or UInt(output.value()) % 8:
        return _fail(Status.INVALID_ARGUMENT, "unaligned trial descriptors", diagnostic, capacity)
    try:
        var a = views.value()[].copy()
        var offset = views.value()[unsafe_offset=1].copy()
        _ = a.validated_shape()
        _ = offset.validated_shape()
        if not _eligible(a, offset):
            return REPLAY
        var result = _fused(a, offset)
        if guard and _has_nan(result):
            return REPLAY
        # Match the existing ArrayResult ownership protocol exactly.
        var allocation = alloc(Layout[Noun].single())
        var owner = allocation^.unsafe_leak()
        owner.unsafe_write(result^)
        output.value()[] = ArrayResult(
            UInt(owner), _array_data(owner[]), 1, a.first, 0, _array_storage(owner[])
        )
        return Status.OK.code
    except error:
        return _fail(Status.DOMAIN_ERROR, String(error), diagnostic, capacity)


@export
def trial_run_array(
    program: Optional[Pointer[UInt8, ImmutAnyOrigin]], size: Int,
    views: Optional[Pointer[ArrayView, ImmutAnyOrigin]], nviews: Int,
    output: Optional[Pointer[ArrayResult, MutAnyOrigin]],
    diagnostic: Optional[Pointer[UInt8, MutAnyOrigin]], capacity: Int,
) abi("C") -> Int32:
    return _run(views, nviews, output, diagnostic, capacity, True)


@export
def trial_raw_array(
    program: Optional[Pointer[UInt8, ImmutAnyOrigin]], size: Int,
    views: Optional[Pointer[ArrayView, ImmutAnyOrigin]], nviews: Int,
    output: Optional[Pointer[ArrayResult, MutAnyOrigin]],
    diagnostic: Optional[Pointer[UInt8, MutAnyOrigin]], capacity: Int,
) abi("C") -> Int32:
    return _run(views, nviews, output, diagnostic, capacity, False)


@export
def trial_release_array(address: UInt) abi("C"):
    mojj_python_release_array(address)


struct KernelMode(ImplicitlyCopyable, Equatable):
    var code: Int32

    def __init__(out self, code: Int32):
        self.code = code

    comptime EAGER = Self(0)
    comptime FUSED = Self(1)
    comptime INPUT_COPIES = Self(2)


@export
def trial_repeat(
    views: Pointer[ArrayView, ImmutAnyOrigin], repeats: Int, mode_code: Int32,
    checksum: Pointer[Float64, MutAnyOrigin],
) abi("C") -> Int64:
    # A finite-input diagnostic only. All methods return/keep owned Nouns.
    # Copying the two inputs for the arithmetic controls is outside the timer.
    try:
        var a = views[].copy()
        var offset = views[unsafe_offset=1].copy()
        _ = a.validated_shape()
        _ = offset.validated_shape()
        var mode = KernelMode(mode_code)
        if not _eligible(a, offset) or a.first == 0 or repeats < 1:
            return -1
        var x = a.noun()
        var y = offset.noun()
        if mode != KernelMode.INPUT_COPIES:
            # Whole-output control, outside timing. The harness separately
            # compares the fused output to the installed wheel and NumPy.
            var eager_check = _eager(x, y)
            var fused_check = _fused(a, offset)
            for row in range(a.first):
                if bitcast[DType.uint64](eager_check.float_values[row]) != bitcast[DType.uint64](fused_check.float_values[row]):
                    return -1
        var sink = Float64(0.0)
        var start = perf_counter_ns()
        for index in range(repeats):
            if mode == KernelMode.INPUT_COPIES:
                var ca = a.noun()
                var cb = offset.noun()
                keep(ca)
                keep(cb)
                sink += Float64(ca.length() + cb.length())
            else:
                var result: Noun
                if mode == KernelMode.EAGER:
                    result = _eager(x, y)
                elif mode == KernelMode.FUSED:
                    result = _fused(a, offset)
                    if _has_nan(result):
                        return -1
                else:
                    return -1
                keep(result)
                sink += result.float_values[index % a.first]
        var elapsed = perf_counter_ns() - start
        checksum[] = sink
        return Int64(elapsed)
    except:
        return -1
