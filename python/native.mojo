"""Private C ABI, version 2. Never lets a Mojo error cross the C boundary."""
import mojj as jj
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
    return 2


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
    from phrase_runtime import prepare_reduction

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
        var steps = prepare_reduction(String(from_utf8=bytes))
        if len(steps) > capacity:
            return _fail(Status.INVALID_ARGUMENT, "insufficient prepared program capacity", diagnostic, diagnostic_capacity)
        for i in range(len(steps)):
            program.value()[unsafe_offset=i] = steps[i]
        written.value()[] = len(steps)
        return Status.OK.code
    except error:
        return _fail(Status.DOMAIN_ERROR, String(error), diagnostic, diagnostic_capacity)


@export
def mojj_python_run_prepared(
    program: Optional[Pointer[UInt8, ImmutAnyOrigin]], size: Int,
    src: Optional[Pointer[Float64, ImmutAnyOrigin]], count: Int,
    dst: Optional[Pointer[Float64, MutAnyOrigin]], capacity: Int,
    diagnostic: Optional[Pointer[UInt8, MutAnyOrigin]], diagnostic_capacity: Int,
) abi("C") -> Int32:
    from phrase_runtime import MAX_PROGRAM, evaluate_program

    var status = _validate(src, count, dst, capacity, 1, diagnostic, diagnostic_capacity)
    if status != Status.OK.code:
        return status
    if not program or size <= 0 or size > MAX_PROGRAM:
        return _fail(Status.INVALID_ARGUMENT, "invalid prepared program size", diagnostic, diagnostic_capacity)
    try:
        var values = List[Float64](capacity=count)
        for i in range(count):
            values.append(src.value()[unsafe_offset=i])
        var result = evaluate_program(program.value(), size, jj.Noun.from_owned_float64(values^))
        dst.value()[] = result
        return Status.OK.code
    except error:
        return _fail(Status.DOMAIN_ERROR, String(error), diagnostic, diagnostic_capacity)
