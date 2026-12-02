"""Private C ABI, version 4. Never lets a Mojo error cross the C boundary."""
import mojj as jj
from array_runtime import ArrayResult, ArrayView
from mojj.nouns import Noun
from std.memory.alloc import Allocation, Layout, alloc, dealloc
from std.collections import List


struct Status(ImplicitlyCopyable):
    var code: Int32

    def __init__(out self, code: Int32):
        self.code = code

    comptime OK = Self(0)
    comptime INVALID_ARGUMENT = Self(1)
    comptime SIZE_OVERFLOW = Self(2)
    comptime DOMAIN_ERROR = Self(3)
    comptime NATIVE_ERROR = Self(4)


comptime MAX_VALUES = Int.MAX // 8


def _fail(
    status: Status,
    message: String,
    diagnostic: Optional[Pointer[UInt8, MutAnyOrigin]],
    capacity: Int,
) -> Int32:
    if capacity > 0 and diagnostic:
        var count = min(len(message.as_bytes()), capacity - 1)
        for index in range(count):
            diagnostic.value()[unsafe_offset=index] = message.as_bytes()[index]
        diagnostic.value()[unsafe_offset=count] = 0
    return status.code


def _validate(
    src: Optional[Pointer[Float64, ImmutAnyOrigin]],
    count: Int,
    dst: Optional[Pointer[Float64, MutAnyOrigin]],
    capacity: Int,
    required: Int,
    diagnostic: Optional[Pointer[UInt8, MutAnyOrigin]],
    diagnostic_capacity: Int,
) -> Int32:
    if count < 0 or capacity < 0 or diagnostic_capacity < 0:
        return _fail(
            Status.INVALID_ARGUMENT,
            "negative count or capacity",
            diagnostic,
            diagnostic_capacity,
        )
    if count > MAX_VALUES or capacity > MAX_VALUES:
        return _fail(
            Status.SIZE_OVERFLOW,
            "Float64 storage byte count overflows Int",
            diagnostic,
            diagnostic_capacity,
        )
    if diagnostic_capacity > 0 and not diagnostic:
        return Status.INVALID_ARGUMENT.code
    if capacity < required:
        return _fail(
            Status.INVALID_ARGUMENT,
            "insufficient output capacity",
            diagnostic,
            diagnostic_capacity,
        )
    if count > 0 and not src:
        return _fail(
            Status.INVALID_ARGUMENT,
            "null input pointer",
            diagnostic,
            diagnostic_capacity,
        )
    if required > 0 and not dst:
        return _fail(
            Status.INVALID_ARGUMENT,
            "null output pointer",
            diagnostic,
            diagnostic_capacity,
        )
    if count > 0:
        var address = UInt(src.value())
        if address % 8 != 0 or address > UInt.MAX - UInt(count) * 8:
            return _fail(
                Status.INVALID_ARGUMENT,
                "invalid Float64 input address range or alignment",
                diagnostic,
                diagnostic_capacity,
            )
    if required > 0:
        var address = UInt(dst.value())
        if address % 8 != 0 or address > UInt.MAX - UInt(required) * 8:
            return _fail(
                Status.INVALID_ARGUMENT,
                "invalid Float64 output address range or alignment",
                diagnostic,
                diagnostic_capacity,
            )
    return Status.OK.code


@export
def mojj_python_abi_version() abi("C") -> UInt32:
    return 4


@export
def mojj_python_square_scalar(
    value: Float64,
    dst: Optional[Pointer[Float64, MutAnyOrigin]],
    capacity: Int,
    diagnostic: Optional[Pointer[UInt8, MutAnyOrigin]],
    diagnostic_capacity: Int,
) abi("C") -> Int32:
    var status = _validate(
        Optional[Pointer[Float64, ImmutAnyOrigin]](),
        0,
        dst,
        capacity,
        1,
        diagnostic,
        diagnostic_capacity,
    )
    if status != Status.OK.code:
        return status
    try:
        var result = jj.Expr["*:"].apply(value)
        dst.value()[unsafe_offset=0] = result
        return Status.OK.code
    except error:
        return _fail(
            Status.NATIVE_ERROR, String(error), diagnostic, diagnostic_capacity
        )


@export
def mojj_python_mean_scalar(
    value: Float64,
    dst: Optional[Pointer[Float64, MutAnyOrigin]],
    capacity: Int,
    diagnostic: Optional[Pointer[UInt8, MutAnyOrigin]],
    diagnostic_capacity: Int,
) abi("C") -> Int32:
    var status = _validate(
        Optional[Pointer[Float64, ImmutAnyOrigin]](),
        0,
        dst,
        capacity,
        1,
        diagnostic,
        diagnostic_capacity,
    )
    if status != Status.OK.code:
        return status
    try:
        var result = jj.Expr["mean"].apply(value)
        dst.value()[unsafe_offset=0] = result
        return Status.OK.code
    except error:
        return _fail(
            Status.NATIVE_ERROR, String(error), diagnostic, diagnostic_capacity
        )


@export
def mojj_python_square_vector(
    src: Optional[Pointer[Float64, ImmutAnyOrigin]],
    count: Int,
    dst: Optional[Pointer[Float64, MutAnyOrigin]],
    capacity: Int,
    diagnostic: Optional[Pointer[UInt8, MutAnyOrigin]],
    diagnostic_capacity: Int,
) abi("C") -> Int32:
    var status = _validate(
        src, count, dst, capacity, count, diagnostic, diagnostic_capacity
    )
    if status != Status.OK.code:
        return status
    try:
        var values = List[Float64](capacity=count)
        for index in range(count):
            values.append(src.value()[unsafe_offset=index])
        var result = jj.Expr["*:"].map_owned(values^)
        for index in range(count):
            dst.value()[unsafe_offset=index] = result[index]
        return Status.OK.code
    except error:
        return _fail(
            Status.NATIVE_ERROR, String(error), diagnostic, diagnostic_capacity
        )


@export
def mojj_python_mean_vector(
    src: Optional[Pointer[Float64, ImmutAnyOrigin]],
    count: Int,
    dst: Optional[Pointer[Float64, MutAnyOrigin]],
    capacity: Int,
    diagnostic: Optional[Pointer[UInt8, MutAnyOrigin]],
    diagnostic_capacity: Int,
) abi("C") -> Int32:
    var status = _validate(
        src, count, dst, capacity, 1, diagnostic, diagnostic_capacity
    )
    if status != Status.OK.code:
        return status
    try:
        var values = List[Float64](capacity=count)
        for index in range(count):
            values.append(src.value()[unsafe_offset=index])
        var result = jj.Expr["mean"].reduce_owned(values^)
        dst.value()[unsafe_offset=0] = result
        return Status.OK.code
    except error:
        return _fail(
            Status.NATIVE_ERROR, String(error), diagnostic, diagnostic_capacity
        )


@export
def mojj_python_prepare(
    source: Optional[Pointer[UInt8, ImmutAnyOrigin]], length: Int,
    program: Optional[Pointer[UInt8, MutAnyOrigin]], capacity: Int,
    written: Optional[Pointer[Int, MutAnyOrigin]],
    diagnostic: Optional[Pointer[UInt8, MutAnyOrigin]], diagnostic_capacity: Int,
) abi("C") -> Int32:
    from phrase_runtime import prepare_phrase

    if diagnostic_capacity < 0 or (diagnostic_capacity > 0 and not diagnostic):
        return Status.INVALID_ARGUMENT.code
    if length < 0 or (length > 0 and not source) or not written or not program or capacity < 0:
        return _fail(Status.INVALID_ARGUMENT, "invalid preparation buffer", diagnostic, diagnostic_capacity)
    if length > 512:
        return _fail(Status.DOMAIN_ERROR, "Mojj syntax at byte 512: expression exceeds 512 ASCII bytes", diagnostic, diagnostic_capacity)
    var bytes = List[UInt8]()
    for i in range(length):
        var byte = source.value()[unsafe_offset=i]
        if byte > 127:
            return _fail(Status.DOMAIN_ERROR, "Mojj syntax at byte " + String(i) + ": expected ASCII", diagnostic, diagnostic_capacity)
        bytes.append(byte)
    try:
        var steps = prepare_phrase(String(from_utf8=bytes))
        if len(steps) > capacity:
            return _fail(Status.INVALID_ARGUMENT, "insufficient prepared program capacity", diagnostic, diagnostic_capacity)
        for i in range(len(steps)):
            program.value()[unsafe_offset=i] = steps[i]
        written.value()[] = len(steps)
        return Status.OK.code
    except error:
        return _fail(Status.DOMAIN_ERROR, String(error), diagnostic, diagnostic_capacity)


@export
def mojj_python_prepared_is_vector(
    program: Optional[Pointer[UInt8, ImmutAnyOrigin]], size: Int,
) abi("C") -> Int32:
    from phrase_runtime import Step
    return Int32(Bool(program) and size > 0 and Step(program.value()[]) == Step.VECTOR)


@export
def mojj_python_run_prepared(
    program: Optional[Pointer[UInt8, ImmutAnyOrigin]], size: Int,
    src: Optional[Pointer[Float64, ImmutAnyOrigin]], count: Int,
    dst: Optional[Pointer[Float64, MutAnyOrigin]], capacity: Int,
    diagnostic: Optional[Pointer[UInt8, MutAnyOrigin]], diagnostic_capacity: Int,
) abi("C") -> Int32:
    from phrase_runtime import MAX_PROGRAM, evaluate_buffer, evaluate_vector

    if not program or size <= 0 or size > MAX_PROGRAM:
        return _fail(Status.INVALID_ARGUMENT, "invalid prepared program size", diagnostic, diagnostic_capacity)
    var vector = mojj_python_prepared_is_vector(program, size) != 0
    var status = _validate(src, count, dst, capacity, count if vector else 1, diagnostic, diagnostic_capacity)
    if status != Status.OK.code:
        return status
    if vector and count:
        var input_start = UInt(src.value())
        var output_start = UInt(dst.value())
        var byte_count = UInt(count) * 8
        if input_start < output_start + byte_count and output_start < input_start + byte_count:
            return _fail(Status.INVALID_ARGUMENT, "overlapping prepared vector buffers", diagnostic, diagnostic_capacity)
    try:
        if vector:
            evaluate_vector(program.value().unsafe_offset(1), size - 1, src, count, dst)
            return Status.OK.code
        var result = evaluate_buffer(program.value(), size, src, count)
        dst.value()[] = result
        return Status.OK.code
    except error:
        return _fail(Status.DOMAIN_ERROR, String(error), diagnostic, diagnostic_capacity)


@export
def mojj_python_run_array(
    program: Optional[Pointer[UInt8, ImmutAnyOrigin]], size: Int,
    views: Optional[Pointer[ArrayView, ImmutAnyOrigin]], nviews: Int,
    output: Optional[Pointer[ArrayResult, MutAnyOrigin]],
    diagnostic: Optional[Pointer[UInt8, MutAnyOrigin]], diagnostic_capacity: Int,
) abi("C") -> Int32:
    from array_runtime import run_array

    if diagnostic_capacity < 0 or (diagnostic_capacity > 0 and not diagnostic):
        return Status.INVALID_ARGUMENT.code
    if not program or size <= 0 or size > 3 * 64 or not output or not views or nviews <= 0 or nviews > 64:
        return _fail(Status.INVALID_ARGUMENT, "invalid scientific program or inputs", diagnostic, diagnostic_capacity)
    if UInt(output.value()) % 8 != 0 or UInt(views.value()) % 8 != 0:
        return _fail(Status.INVALID_ARGUMENT, "unaligned scientific descriptor", diagnostic, diagnostic_capacity)
    try:
        var result = run_array(program.value(), size, views.value(), nviews)
        var dims = result.dims()
        # Keep the final noun alive until the binding finishes copying it.
        var allocation = alloc(Layout[Noun].single())
        var owner = allocation^.unsafe_leak()
        owner.unsafe_write(result^)
        output.value()[] = ArrayResult(
            UInt(owner),
            UInt(Pointer(to=owner[].float_value)) if owner[].is_scalar() else UInt(owner[].float_values.unsafe_ptr()),
            len(dims),
            dims[0] if len(dims) >= 1 else 0,
            dims[1] if len(dims) >= 2 else 0,
        )
        return Status.OK.code
    except error:
        return _fail(Status.DOMAIN_ERROR, String(error), diagnostic, diagnostic_capacity)


@export
def mojj_python_release_array(address: UInt) abi("C"):
    var owner = Pointer[Noun, MutUntrackedOrigin](unsafe_from_address=Int(address))
    owner.unsafe_deinit_pointee()
    dealloc(Allocation(unsafe_owned_ptr=owner, layout=Layout[Noun].single()))
