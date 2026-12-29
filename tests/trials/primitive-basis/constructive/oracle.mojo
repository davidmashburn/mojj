"""Emit source and native results as dtype, dimensions and unsigned atom bits."""

from std.collections import List
from std.memory import bitcast
from mojj import Noun, numpy_transpose, numpy_cumsum, numpy_sum, numpy_diff, numpy_any, numpy_all, numpy_count_nonzero, numpy_cumprod, numpy_prod
from mojj import numpy_isinf, numpy_isnan, numpy_signbit, numpy_isfinite, numpy_isposinf, numpy_isneginf, numpy_logical_not
from mojj import numpy_absolute, numpy_negative, numpy_sign, numpy_imag, numpy_nan_to_num
from mojj import numpy_argmin, numpy_argmax, numpy_fmod, binary_repr
from mojj import numpy_searchsorted, numpy_argsort, numpy_sort
from mojj import numpy_trunc, numpy_floor, numpy_ceil, numpy_rint
from mojj import numpy_minimum, numpy_maximum, numpy_copysign, numpy_heaviside, numpy_nextafter
from mojj.arrays import Copy, Curtail, Drop, Gather, Head, Iota, Tail, Take, Transpose
from mojj.arrays import Laminate, ReverseRotate, RavelAppend, ShapeReshape, Stitch
from mojj.numpy_take import numpy_take
from mojj.predicates import Equal, Greater, GreaterEqual, Less, LessEqual, Unequal
from mojj.verbs import Insert, Minus, Plus, Tally, Times
from mojj.nouns import shape_size
from mojj.real_verbs import FloorMin, CeilingMax


def emit(y: Noun) raises:
    var bits = List[UInt64]()
    for i in range(y.length()):
        var atom = y.at(i)
        if y.is_int():
            bits.append(bitcast[DType.uint64](Int64(atom.as_int())))
        elif y.is_float64():
            bits.append(bitcast[DType.uint64](atom.as_float()))
        else:
            bits.append(UInt64(Int(atom.as_bool())))
    print(y.dtype.describe(), y.dims(), bits, sep="|")


def check(y: Noun) raises:
    emit(y)
    emit(ShapeReshape.monad(y))
    emit(Tally.monad(y))
    emit(RavelAppend.monad(y))
    emit(numpy_transpose(y))
    emit(Laminate.monad(y))
    emit(Stitch.monad(y))
    emit(RavelAppend.monad(Laminate.monad(y)))
    emit(ReverseRotate.monad(y))
    emit(Head.monad(y))
    emit(Tail.monad(y))
    emit(Drop.monad(y))
    emit(Curtail.monad(y))


def fixtures(dims: List[Int]) raises:
    var ints = List[Int]()
    var floats = List[Float64]()
    var bools = List[Bool]()
    var raw: List[UInt64] = [
        0x8000000000000000, 0x7FF0000000000001, 0x7FF8000000000042,
        0xFFF8000000000042, 0xFFFFFFFFFFFFFFFF, 0x0000000000000001,
        0x7FEFFFFFFFFFFFFF, 0x0010000000000000, 0x0123456789ABCDEF,
        0xFEDCBA9876543210, 0x7FF0000000000000, 0xFFF0000000000000,
    ]
    for i in range(shape_size(dims)):
        var bits = raw[i % len(raw)]
        ints.append(Int(bitcast[DType.int64](bits)))
        floats.append(bitcast[DType.float64](bits))
        bools.append(i % 3 == 0)
    check(Noun(ints^).with_shape(dims))
    check(Noun(floats^).with_shape(dims))
    check(Noun(bools^).with_shape(dims))


def increment(y: Noun) raises:
    emit(y)
    try:
        emit(GreaterEqual.monad(y))
    except e:
        if "Int overflow in increment" not in String(e):
            raise Error(String(e))
        print("overflow")


def reshape(target: List[Int], y: Noun) raises:
    var x = Noun(target.copy())
    emit(x)
    emit(y)
    try:
        emit(ShapeReshape.dyad(x, y))
    except e:
        var message = String(e)
        if "cannot reshape empty data" not in message and "shape axes must be nonnegative" not in message:
            raise Error(message)
        print("domain")


def reshapes(y: Noun) raises:
    reshape(List[Int](), y)
    reshape([0], y)
    reshape([1], y)
    reshape([2], y)
    reshape([4], y)
    reshape([2, 2], y)
    reshape([2, 0, 3], y)
    reshape([0, 2], y)
    reshape([-1], y)
    reshape([0, -1], y)


def reshape_fixtures() raises:
    var ints = List[Int]([Int.MIN, -1, Int.MAX])
    var floats = List[Float64]([-0.0, bitcast[DType.float64](UInt64(0x7ff8000000000001)), bitcast[DType.float64](UInt64(0x7ff8000000000002))])
    var bools = List[Bool]([True, False, True])
    reshapes(Noun(ints^))
    reshapes(Noun(floats^))
    reshapes(Noun(bools^))
    reshapes(Noun(List[Int]()))
    reshapes(Noun(List[Float64]()))
    reshapes(Noun(List[Bool]()))
    # Preserve item axes, including zeros; empty shape removes only the item axis.
    reshape([2], Noun(List[Int]([0, 1, 2, 3, 4, 5])).with_shape([2, 3]))
    reshape(List[Int](), Noun(List[Int]([0, 1, 2, 3, 4, 5])).with_shape([2, 3]))
    reshape([4], Noun(List[Int]([0, 1, 2, 3, 4, 5])).with_shape([2, 3]))
    reshape([2], Noun(List[Int]()).with_shape([3, 0]))
    reshape(List[Int](), Noun(List[Int]()).with_shape([3, 0]))
    reshape([2, 0], Noun(7))
    reshape([4], Noun(7))
    reshape(List[Int](), Noun(7))
    reshape([Int.MIN], Noun(7))
    reshape([3], Noun(List[Int]()).with_shape([0, 2]))
    reshape([0], Noun(List[Int]()).with_shape([0, 2]))
    reshape([2], Noun(List[Float64]([-0.0, 1.0])).with_shape([1, 2]))
    reshape([1], Noun(List[Bool]([True, False])).with_shape([1, 2]))
    reshape([0], Noun(List[Bool]([True, False])).with_shape([1, 2]))
    reshape([1, 1, 1], Noun(7))


def addition(left: Int, right: Int) raises:
    var x = Noun(left)
    var y = Noun(right)
    emit(x)
    emit(y)
    try:
        emit(Plus.dyad(x, y))
    except e:
        if "Int overflow in addition" not in String(e):
            raise Error(String(e))
        print("overflow")


def multiplication(left: Int, right: Int) raises:
    var x = Noun(left)
    var y = Noun(right)
    emit(x)
    emit(y)
    try:
        emit(Times.dyad(x, y))
    except e:
        if "Int overflow in multiplication" not in String(e):
            raise Error(String(e))
        print("overflow")


def multiplication_fixtures() raises:
    print("multiply")
    var boundary = List[Int]([Int.MIN, Int.MIN + 1, -2, -1, 0, 1, 2, Int.MAX - 1, Int.MAX])
    for left in boundary:
        for right in boundary:
            multiplication(left, right)
    for n in List[Int]([3037000499, 3037000500]):
        multiplication(n, n)
        multiplication(-n, n)
    for n in List[Int]([1 << 31, -(1 << 31)]):
        multiplication(n, 1 << 32)
        multiplication(1 << 32, n)
    multiplication(1, 0x5555555555555555)
    multiplication(3, 0x5555555555555555)


def total(values: List[Int]) raises:
    var y = Noun(values.copy())
    emit(y)
    try:
        emit(Insert[Plus].monad(y))
    except e:
        if "Int overflow in addition" not in String(e):
            raise Error(String(e))
        print("overflow")


def arithmetic_fixtures() raises:
    var boundary = List[Int]([Int.MIN, Int.MIN + 1, -2, -1, 0, 1, 2, Int.MAX - 1, Int.MAX])
    print("add")
    for left in boundary:
        for right in boundary:
            addition(left, right)
    var power = 4
    for _ in range(2, 63):
        addition(power - 1, 1)
        addition(1, power - 1)
        addition(-power, -1)
        addition(-1, -power)
        if power < Int.MAX // 2:
            power *= 2
    print("sum")
    total(List[Int]())
    for left in boundary:
        total([left])
        for right in boundary:
            total([left, right])
    total([2, -3, 4, 1])
    total([5, -2, -3])
    total([0, 0, 0])
    # Each pair has the same in-range mathematical total, but only the
    # first ordering avoids overflow in a right-to-left intermediate sum.
    total([Int.MAX, 1, -1])
    total([-1, Int.MAX, 1])
    total([Int.MIN, -1, 1])
    total([1, Int.MIN, -1])
    total([Int.MAX, Int.MAX, -Int.MAX])
    total([-Int.MAX, Int.MAX, Int.MAX])
    total([1, -1, 1, 0, 2, -2, Int.MAX - 1, 0])
    total([1, -1, 1, 0, 2, -2, Int.MAX, 0])


def subtraction(left: Int, right: Int) raises:
    var x = Noun(left)
    var y = Noun(right)
    emit(x)
    emit(y)
    try:
        emit(Minus.dyad(x, y))
    except e:
        if "Int overflow in subtraction" not in String(e):
            raise Error(String(e))
        print("overflow")


def unary_minus[decrement: Bool](value: Int) raises:
    var y = Noun(value)
    emit(y)
    try:
        comptime if decrement:
            emit(LessEqual.monad(y))
        else:
            emit(Minus.monad(y))
    except e:
        comptime if decrement:
            if "Int overflow in decrement" not in String(e):
                raise Error(String(e))
        else:
            if "Int overflow in negation" not in String(e):
                raise Error(String(e))
        print("overflow")


def subtraction_case[ordering: Bool](left: Int, right: Int) raises:
    comptime if ordering:
        order(left, right)
    else:
        subtraction(left, right)


def subtraction_pairs[ordering: Bool]() raises:
    var boundary = List[Int]([Int.MIN, Int.MIN + 1, -2, -1, 0, 1, 2, Int.MAX - 1, Int.MAX])
    for left in boundary:
        for right in boundary:
            subtraction_case[ordering](left, right)
    var power = 4
    for _ in range(2, 63):
        subtraction_case[ordering](power, 1)
        subtraction_case[ordering](0, power)
        subtraction_case[ordering](-power, 1)
        subtraction_case[ordering](-1, power - 1)
        if power < Int.MAX // 2:
            power *= 2


def subtraction_fixtures() raises:
    print("subtract")
    subtraction_pairs[False]()
    var boundary = List[Int]([Int.MIN, Int.MIN + 1, -2, -1, 0, 1, 2, Int.MAX - 1, Int.MAX])
    print("negate")
    for value in boundary:
        unary_minus[False](value)
    var power = 4
    for _ in range(2, 63):
        unary_minus[False](power)
        unary_minus[False](-power)
        if power < Int.MAX // 2:
            power *= 2
    print("decrement")
    for value in boundary:
        unary_minus[True](value)
    power = 4
    for _ in range(2, 63):
        unary_minus[True](power)
        unary_minus[True](-power)
        if power < Int.MAX // 2:
            power *= 2


def order(left: Int, right: Int) raises:
    emit(Noun(left))
    emit(Noun(right))
    emit(Less.dyad(Noun(left), Noun(right)))
    emit(Greater.dyad(Noun(left), Noun(right)))
    emit(LessEqual.dyad(Noun(left), Noun(right)))
    emit(GreaterEqual.dyad(Noun(left), Noun(right)))
    emit(Unequal.dyad(Noun(left), Noun(right)))
    emit(Equal.dyad(Noun(left), Noun(right)))
    emit(FloorMin.dyad(Noun(left), Noun(right)))
    emit(CeilingMax.dyad(Noun(left), Noun(right)))


def order_fixtures() raises:
    print("order")
    subtraction_pairs[True]()


def numpy_int_case(values: List[Int]) raises:
    var y = Noun(values.copy())
    emit(y)
    emit(numpy_cumsum(y))
    emit(numpy_sum(y))
    emit(numpy_diff(y))


def numpy_bool_case(values: List[Bool]) raises:
    var y = Noun(values.copy())
    emit(y)
    emit(numpy_diff(y))
    emit(numpy_any(y))
    emit(numpy_all(y))
    emit(numpy_count_nonzero(y))


def numpy_product_case(values: List[Int]) raises:
    var y = Noun(values.copy())
    emit(y)
    emit(numpy_cumprod(y))
    emit(numpy_prod(y))


def numpy_vector_fixtures() raises:
    print("numpy-int")
    var boundary = List[Int]([Int.MIN, Int.MIN + 1, -2, -1, 0, 1, 2, Int.MAX - 1, Int.MAX])
    numpy_int_case(List[Int]())
    for left in boundary:
        numpy_int_case([left])
        for right in boundary:
            numpy_int_case([left, right])
    numpy_int_case([2, -3, 4, 1])
    numpy_int_case([5, -2, -3])
    numpy_int_case([0, 0, 0])
    numpy_int_case([Int.MAX, 1, -1])
    numpy_int_case([-1, Int.MAX, 1])
    numpy_int_case([Int.MIN, -1, 1])
    numpy_int_case([1, Int.MIN, -1])
    numpy_int_case([Int.MAX, Int.MAX, -Int.MAX])
    numpy_int_case([-Int.MAX, Int.MAX, Int.MAX])
    numpy_int_case([1, -1, 1, 0, 2, -2, Int.MAX - 1, 0])
    numpy_int_case([1, -1, 1, 0, 2, -2, Int.MAX, 0])
    numpy_int_case([1, 4, -2, 5])
    var power = 4
    for _ in range(2, 63):
        numpy_int_case([power - 1, 1, -power])
        numpy_int_case([-power, -1, power])
        if power < Int.MAX // 2:
            power *= 2

    print("numpy-bool")
    for count in range(6):
        for mask in range(1 << count):
            var values = List[Bool]()
            for bit in range(count):
                values.append(Bool((mask >> bit) & 1))
            numpy_bool_case(values)
    numpy_bool_case(List[Bool](length=16, fill=False))
    numpy_bool_case(List[Bool](length=15, fill=True))
    numpy_bool_case(List[Bool](length=16, fill=True))
    numpy_bool_case([True, False, True, False, True, False, True, False, True])


def numpy_product_fixtures() raises:
    print("numpy-product")
    numpy_product_case(List[Int]())
    numpy_product_case([0])
    numpy_product_case([1])
    numpy_product_case([-1])
    numpy_product_case([Int.MIN])
    numpy_product_case([Int.MAX])
    numpy_product_case([2, -3, 4, 1])
    numpy_product_case([-2, -3, -4])
    numpy_product_case([3, -5, 0, -7])
    numpy_product_case([0, Int.MIN, Int.MAX])
    numpy_product_case([-1, -1])
    numpy_product_case([-1, Int.MIN])
    numpy_product_case([Int.MIN, -1])
    numpy_product_case([Int.MIN, 2])
    numpy_product_case([2, Int.MAX])
    numpy_product_case([Int.MAX, 2])
    numpy_product_case([1 << 32, 1 << 32])
    numpy_product_case([(1 << 32) - 1, (1 << 32) + 1])
    numpy_product_case([3, 1 << 62])
    numpy_product_case([1 << 62, 3])
    numpy_product_case([Int.MIN, -1, -1])
    numpy_product_case([Int.MAX, Int.MAX])
    numpy_product_case([Int.MAX, Int.MAX, 2])


def float64_case(y: Noun) raises:
    emit(y)
    # Compare every public word directly, including dtype, shape and raw bits.
    emit(numpy_isinf(y))
    emit(numpy_isnan(y))
    emit(numpy_signbit(y))
    emit(numpy_isfinite(y))
    emit(numpy_isposinf(y))
    emit(numpy_isneginf(y))
    emit(numpy_logical_not(y))
    emit(numpy_absolute(y))
    emit(numpy_negative(y))
    emit(numpy_sign(y))
    emit(numpy_imag(y))
    emit(numpy_nan_to_num(y))


def float64_shaped_case(dims: List[Int], raw: List[UInt64]) raises:
    var values = List[Float64]()
    for i in range(shape_size(dims)):
        values.append(bitcast[DType.float64](raw[i]))
    float64_case(Noun(values^).with_shape(dims))


def float64_fixtures() raises:
    print("float64")
    # Unsigned raw binary64 patterns retain signed zeros and signed NaN payloads.
    # No numeric Float64 -> Int conversion or floating arithmetic is involved.
    var magnitudes: List[UInt64] = [
        0, 0x000fffffffffffff, 0x0010000000000001,
        0x3fefffffffffffff, 0x3ff8000000000000, 0x3ff0000000000001,
        0x7fefffffffffffff, 0x7ff0000000000000, 0x7ff8000000000001,
        0x7ff923456789abcd, 0x7ff123456789abcd, 0x7fffffffffffffff,
    ]
    # Every subnormal fraction bit; every exponent bit alone and omitted;
    # every NaN payload bit, including the quiet/signaling discriminator.
    for bit in range(52):
        magnitudes.append(UInt64(1) << UInt64(bit))
    for bit in range(11):
        magnitudes.append(UInt64(1) << UInt64(52 + bit))
    for bit in range(11):
        magnitudes.append(UInt64(0x7ff0000000000000) ^ (UInt64(1) << UInt64(52 + bit)))
    for bit in range(52):
        magnitudes.append(UInt64(0x7ff0000000000000) | (UInt64(1) << UInt64(bit)))
    for magnitude in magnitudes:
        for negative in range(2):
            var bits = magnitude | (UInt64(negative) << 63)
            float64_case(Noun(bitcast[DType.float64](bits)))

    var raw: List[UInt64] = [
        0, 0x8000000000000000, 1, 0x8000000000000001,
        0x000fffffffffffff, 0x8010000000000000,
        0x3ff0000000000000, 0xbff0000000000000,
        0x7fefffffffffffff, 0xffefffffffffffff,
        0x7ff0000000000000, 0xfff0000000000000,
        0x7ff0000000000001, 0xfff8000000000000,
        0x7ff8000000000001, 0xfff123456789abcd,
    ]
    float64_shaped_case([0], raw)
    float64_shaped_case([0, 2], raw)
    float64_shaped_case([2, 0, 3], raw)
    float64_shaped_case([2, 3, 0], raw)
    float64_shaped_case([1], raw)
    float64_shaped_case([1, 1], raw)
    float64_shaped_case([16], raw)
    float64_shaped_case([2, 3], raw)
    float64_shaped_case([2, 1, 3], raw)
    float64_shaped_case([2, 2, 2], raw)
    float64_shaped_case([2, 3, 2, 1], raw)
    float64_shaped_case([2, 2, 2, 2], raw)


def rounding_case(y: Noun) raises:
    emit(y)
    emit(numpy_trunc(y))
    emit(numpy_floor(y))
    emit(numpy_ceil(y))
    emit(numpy_rint(y))


def rounding_fixtures() raises:
    print("rounding")
    var magnitudes: List[UInt64] = [
        0, 1, 0x000fffffffffffff, 0x0010000000000000,
        0x3fdfffffffffffff, 0x3fe0000000000000, 0x3fe0000000000001,
        0x3fefffffffffffff, 0x3ff0000000000000, 0x3ff0000000000001,
        0x3ff7ffffffffffff, 0x3ff8000000000001, 0x3fffffffffffffff,
        0x400bffffffffffff, 0x400c000000000000, 0x432fffffffffffff,
        0x4330000000000000, 0x4330000000000001, 0x7fefffffffffffff,
    ]
    # Place the half-unit at every possible position in the fraction.
    for bit in range(52):
        var exponent = UInt64(1074 - bit) << 52
        magnitudes.append(exponent | (UInt64(1) << UInt64(bit)))
    for magnitude in magnitudes:
        for negative in range(2):
            var bits = magnitude | (UInt64(negative) << 63)
            rounding_case(Noun(bitcast[DType.float64](bits)))
    var mixed = List[Float64]([-0.5, 1.5, -2.5, 3.25, -3.75, 0.0])
    rounding_case(Noun(mixed.copy()))
    rounding_case(Noun(mixed^).with_shape([2, 1, 3]))
    rounding_case(Noun(List[Float64]()).with_shape([2, 0, 3]))


def float64_dyad_case(x: Noun, y: Noun) raises:
    emit(x)
    emit(y)
    emit(numpy_minimum(x, y))
    emit(numpy_maximum(x, y))
    emit(numpy_copysign(x, y))
    emit(numpy_heaviside(x, y))
    emit(numpy_nextafter(x, y))


def float64_scalar_dyad(left: UInt64, right: UInt64) raises:
    float64_dyad_case(Noun(bitcast[DType.float64](left)), Noun(bitcast[DType.float64](right)))


def float64_shaped_dyad(dims: List[Int], raw: List[UInt64]) raises:
    var left = List[Float64]()
    var right = List[Float64]()
    var size = shape_size(dims)
    for i in range(size):
        left.append(bitcast[DType.float64](raw[i]))
        right.append(bitcast[DType.float64](raw[len(raw) - 1 - i]))
    var x = Noun(left^).with_shape(dims)
    var y = Noun(right^).with_shape(dims)
    float64_dyad_case(x, y)
    if size:
        float64_dyad_case(y, x)


def float64_dyad_fixtures() raises:
    print("float64-dyad")
    var magnitudes: List[UInt64] = [
        0, 1, 0x000fffffffffffff, 0x0010000000000000,
        0x3ff0000000000000, 0x3ff0000000000001, 0x7fefffffffffffff,
        0x7ff0000000000000, 0x7ff8000000000001, 0x7ff923456789abcd,
        0x7ff123456789abcd,
    ]
    var boundary = List[UInt64]()
    for magnitude in magnitudes:
        boundary.append(magnitude)
        boundary.append(magnitude | (UInt64(1) << 63))
    for left in boundary:
        for right in boundary:
            float64_scalar_dyad(left, right)
    # Both directions and signs at every raw ordering bit. The bit-52
    # subnormal/normal boundary already occurs in the boundary cross product.
    for bit in range(1, 63):
        if bit == 52:
            continue
        for negative in range(2):
            var sign = UInt64(negative) << 63
            var right = (UInt64(1) << UInt64(bit)) | sign
            var left = ((UInt64(1) << UInt64(bit)) - 1) | sign
            float64_scalar_dyad(left, right)
            float64_scalar_dyad(right, left)
    var raw: List[UInt64] = [
        0, 0x8000000000000000, 1, 0x8000000000000001,
        0x000fffffffffffff, 0x8010000000000000,
        0x3ff0000000000000, 0xbff0000000000000,
        0x7fefffffffffffff, 0xffefffffffffffff,
        0x7ff0000000000000, 0xfff0000000000000,
        0x7ff0000000000001, 0xfff8000000000000,
        0x7ff8000000000001, 0xfff123456789abcd,
    ]
    float64_shaped_dyad([0], raw)
    float64_shaped_dyad([0, 2], raw)
    float64_shaped_dyad([2, 0, 3], raw)
    float64_shaped_dyad([2, 3, 0], raw)
    float64_shaped_dyad([1], raw)
    float64_shaped_dyad([1, 1], raw)
    float64_shaped_dyad([16], raw)
    float64_shaped_dyad([2, 3], raw)
    float64_shaped_dyad([2, 1, 3], raw)
    float64_shaped_dyad([2, 2, 2], raw)
    float64_shaped_dyad([2, 3, 2, 1], raw)
    float64_shaped_dyad([2, 2, 2, 2], raw)

    print("broadcast")
    var shapes = List[List[Int]]([
        List[Int](), [0], [1], [2], [3], [0, 1], [1, 3], [2, 1],
        [2, 3], [2, 0, 3], [2, 1, 3], [1, 2, 1],
    ])
    var left_cases: List[Int] = [0, 7, 12, 1, 6, 14]
    var right_cases: List[Int] = [1, 6, 13, 0, 7, 15]
    for xd in shapes:
        var left = List[Float64]()
        for i in range(shape_size(xd)):
            left.append(bitcast[DType.float64](raw[left_cases[i]]))
        var x = Noun(left^).with_shape(xd)
        for yd in shapes:
            var right = List[Float64]()
            for i in range(shape_size(yd)):
                right.append(bitcast[DType.float64](raw[right_cases[i]]))
            var y = Noun(right^).with_shape(yd)
            emit(x)
            emit(y)
            try:
                emit(numpy_minimum(x, y))
            except error:
                if String(error) != "numpy broadcast shape mismatch":
                    raise error
                print("incompatible")
                continue
            emit(numpy_maximum(x, y))
            emit(numpy_copysign(x, y))
            emit(numpy_heaviside(x, y))
            emit(numpy_nextafter(x, y))


def search_case(rows: Noun, keys: Noun) raises:
    emit(rows)
    emit(keys)
    emit(numpy_searchsorted(rows, keys))


def search_fixtures() raises:
    print("search")
    var rows = Noun(List[Int]([Int.MIN, -1, -1, 0, 2**53, 2**53 + 1, Int.MAX]))
    var keys = Noun(List[Int]([Int.MIN, -1, 1, 2**53 + 1, Int.MAX, Int.MAX - 1]))
    search_case(rows, keys.copy().with_shape([2, 1, 3]))
    search_case(rows, Noun(-1))
    search_case(rows, Noun(List[Int]()).with_shape([2, 0]))
    search_case(Noun(List[Int]()), keys)
    search_case(Noun(List[Int]([-1])), keys)
    search_case(Noun(List[Int]([2**53 + 1, Int.MAX])), keys)

    var inf = bitcast[DType.float64](UInt64(0x7ff0000000000000))
    var tiny = bitcast[DType.float64](UInt64(1))
    var quiet = bitcast[DType.float64](UInt64(0x7ff8000000000001))
    var signaling = bitcast[DType.float64](UInt64(0xfff0000000000001))
    var floats = Noun(List[Float64]([-inf, 0.0, -0.0, tiny, inf, quiet, signaling]))
    var probes = Noun(List[Float64]([-tiny, -0.0, 0.0, tiny, inf, -quiet]))
    search_case(floats, probes.copy().with_shape([2, 1, 3]))
    search_case(floats, Noun(-0.0))
    search_case(floats, Noun(List[Float64]()).with_shape([2, 0]))
    search_case(Noun(List[Float64]()), probes)
    search_case(Noun(List[Float64]([0.0])), probes)
    search_case(Noun(List[Float64]([quiet, signaling])), probes)


def sort_case(y: Noun) raises:
    emit(y)
    emit(numpy_sort(y))
    emit(numpy_argsort(y))


def sort_fixtures() raises:
    print("sort")
    sort_case(Noun(List[Int]()))
    sort_case(Noun(List[Int]([Int.MIN])))
    sort_case(Noun(List[Int]([Int.MAX, 0, Int.MIN, 0, Int.MAX, -1])))
    sort_case(Noun(List[Int]([2**53 + 1, 2**53, 2**53 + 1])))
    sort_case(Noun(List[Int]([-1, 0, 1])))
    sort_case(Noun(List[Int]([2, 1, 0, -1])))
    print("end sort")

    var inf = bitcast[DType.float64](UInt64(0x7ff0000000000000))
    var tiny = bitcast[DType.float64](UInt64(1))
    var quiet = bitcast[DType.float64](UInt64(0x7ff8000000000001))
    var signaling = bitcast[DType.float64](UInt64(0xfff0000000000001))
    sort_case(Noun(List[Float64]()))
    sort_case(Noun(List[Float64]([signaling])))
    sort_case(Noun(List[Float64]([quiet, -0.0, tiny, signaling, 0.0, -tiny, inf, -inf])))
    sort_case(Noun(List[Float64]([0.0, -0.0, 0.0, -0.0])))
    sort_case(Noun(List[Float64]([signaling, quiet, signaling])))
    sort_case(Noun(List[Float64]([-tiny, 0.0, tiny])))
    print("end sort")

    sort_case(Noun(List[Bool]()))
    sort_case(Noun(List[Bool]([True])))
    sort_case(Noun(List[Bool]([False, True, False, True, False])))
    sort_case(Noun(List[Bool]([True, True, False, False])))
    print("end sort")


def arg_case(y: Noun) raises:
    emit(y)
    emit(numpy_argmin(y))
    emit(numpy_argmax(y))


def arg_fixtures() raises:
    print("extrema")
    arg_case(Noun(Int.MIN))
    arg_case(Noun(List[Int]([0, Int.MAX, Int.MIN, 1, Int.MIN, Int.MAX])).with_shape([2, 3]))
    arg_case(Noun(List[Int]([2**53 + 1, 2**53, 2**53 + 1])))
    var inf = bitcast[DType.float64](UInt64(0x7ff0000000000000))
    var tiny = bitcast[DType.float64](UInt64(1))
    var quiet = bitcast[DType.float64](UInt64(0x7ff8000000000001))
    var signaling = bitcast[DType.float64](UInt64(0xfff0000000000001))
    arg_case(Noun(signaling))
    arg_case(Noun(List[Float64]([-0.0, 0.0])))
    arg_case(Noun(List[Float64]([0.0, -0.0])))
    arg_case(Noun(List[Float64]([-0.0, tiny, -tiny, 0.0])).with_shape([2, 2]))
    arg_case(Noun(List[Float64]([0.0, inf, -inf, inf])))
    arg_case(Noun(List[Float64]([inf, -inf, signaling, tiny, quiet, 0.0])).with_shape([2, 1, 3]))
    arg_case(Noun(List[Float64]([quiet, signaling, tiny])))
    arg_case(Noun(List[Float64]([tiny, 0.0, quiet])))
    arg_case(Noun(False))
    arg_case(Noun(List[Bool]([True, True, False, False])).with_shape([2, 2]))
    arg_case(Noun(List[Bool]([False, True, False, True])))


def remainder_case(left: UInt64, right: UInt64) raises:
    var x = Noun(bitcast[DType.float64](left))
    var y = Noun(bitcast[DType.float64](right))
    emit(x)
    emit(y)
    emit(numpy_fmod(x, y))


def remainder_fixtures() raises:
    print("remainders")
    remainder_case(0, 0x4000000000000000)
    remainder_case(0x8000000000000000, 0x4000000000000000)
    remainder_case(0xBFF0000000000000, 0x4000000000000000)
    remainder_case(0xC000000000000000, 0x4000000000000000)
    remainder_case(0x4014000000000000, 0xC000000000000000)
    remainder_case(0xC014000000000000, 0x4000000000000000)
    remainder_case(0x4015333333333333, 0x4000000000000000)
    remainder_case(0x4070000000000000, 0x3FF8000000000000)
    remainder_case(0x47F0000000000000, 0x3FF8000000000000)
    remainder_case(0x3FF0000000000001, 0x3FF0000000000000)
    remainder_case(0x000FFFFFFFFFFFFE, 3)
    remainder_case(0x7FEFFFFFFFFFFFFF, 3)


def binary_fixtures():
    print("binary text")
    for value in List[Int]([Int.MIN, Int.MIN + 1, -2, -1, 0, 1, 2, Int.MAX - 1, Int.MAX]):
        print(value, binary_repr(value))
    for bit in range(2, 63):
        var power = 1 << bit
        print(power, binary_repr(power))
        print(-power, binary_repr(-power))


def slices(y: Noun) raises:
    var controls: List[Noun] = [
        Noun(0), Noun(-1), Noun(4), Noun(-4), Noun(Int.MIN),
        Noun(List[Int]()),
        Noun(List[Int]([-2, 3])), Noun(List[Int]([3, -2])),
        Noun(List[Int]([0, -1])), Noun(List[Int]([2, -3, 2])),
        Noun(List[Int]([Int.MIN, 1])),
    ]
    for i in range(len(controls)):
        ref x = controls[i]
        emit(y)
        emit(x)
        try:
            emit(Take.dyad(x, y))
        except:
            print("invalid")
        try:
            emit(Drop.dyad(x, y))
        except:
            print("invalid")


def selections(y: Noun) raises:
    var controls: List[Noun] = [
        Noun(0), Noun(-1), Noun(Int.MIN), Noun(Int.MAX),
        Noun(List[Int]([-2, 0, -1, 1])).with_shape([2, 2]),
        Noun(List[Int]([0, -1, 2])),
        Noun(List[Int]([0, -3, 1])),
        Noun(List[Int]()).with_shape([2, 0]),
        Noun(List[Bool]([True, False])),
        Noun(List[Float64]()),
    ]
    for i in range(len(controls)):
        ref x = controls[i]
        emit(y)
        emit(x)
        try:
            emit(Gather.dyad(x, y))
        except:
            print("invalid")
        try:
            emit(numpy_take(y, x))
        except:
            print("invalid")


def reorder(y: Noun) raises:
    var controls: List[Noun] = [
        Noun(0), Noun(1), Noun(-1), Noun(2), Noun(-2), Noun(Int.MIN),
        Noun(False), Noun(True), Noun(List[Int]()), Noun(List[Int]([1])),
        Noun(List[Int]([0, 1])), Noun(List[Int]([1, 0])),
        Noun(List[Int]([1, 1])), Noun(List[Int]([0, -1])),
        Noun(List[Int]([1, -1])), Noun(List[Int]([-1, -2])),
        Noun(List[Int]([1, 0, 2])), Noun(List[Int]([2, 0, 1])),
        Noun(List[Int]([0, 1, 0])), Noun(List[Bool]([True, False])),
    ]
    for i in range(len(controls)):
        ref x = controls[i]
        emit(y)
        emit(x)
        try:
            emit(Copy.dyad(x, y))
        except:
            print("invalid")
        try:
            emit(Transpose.dyad(x, y))
        except:
            print("invalid")


def rotations(y: Noun) raises:
    var controls: List[Noun] = [
        Noun(0), Noun(-1), Noun(1), Noun(Int.MIN), Noun(Int.MAX),
        Noun(True), Noun(List[Int]()), Noun(List[Int]([-2])),
        Noun(List[Int]([1, -1])), Noun(List[Int]([Int.MIN, Int.MAX])),
        Noun(List[Bool]([True, False])), Noun(List[Int]([-1, 0, 1])),
        Noun(List[Int]([0, Int.MAX, Int.MIN, 1])),
    ]
    for i in range(len(controls)):
        ref x = controls[i]
        emit(y)
        emit(x)
        try:
            emit(ReverseRotate.dyad(x, y))
        except e:
            if "rotate count has too many axes" not in String(e):
                raise Error(String(e))
            print("invalid")


def grid(y: Noun) raises:
    emit(y)
    try:
        emit(Iota.monad(y))
    except e:
        if "array extent exceeds Int64 range" not in String(e):
            raise Error(String(e))
        print("invalid")


def signed_grids() raises:
    grid(Noun(List[Int]()))
    grid(Noun(True))
    grid(Noun(False))
    grid(Noun(List[Bool]([True, False])))
    for a in range(-2, 3):
        grid(Noun(a))
        grid(Noun(List[Int]([a])))
        for b in range(-2, 3):
            grid(Noun(List[Int]([a, b])))
    grid(Noun(List[Int]([2, -3])))
    grid(Noun(List[Int]([-2, 1, -3])))
    grid(Noun(List[Int]([2, 0, -3])))
    grid(Noun(List[Int]([1, -2, -1, 2])))
    grid(Noun(Int.MIN))
    grid(Noun(List[Int]([0, Int.MIN])))


def joins(mut sources: List[Noun]) raises:
    sources.append(Noun(True))
    sources.append(Noun(List[Bool]([False, True])))
    sources.append(Noun(-0.0))
    sources.append(Noun(List[Float64]()))
    sources.append(Noun(List[Float64]([1.0, -2.0])).with_shape([1, 2, 1]))
    for i in range(len(sources)):
        ref y = sources[i]
        for j in range(len(sources)):
            ref x = sources[j]
            if x.dtype != y.dtype:
                continue
            emit(y)
            emit(x)
            emit(RavelAppend.dyad(x, y))
            emit(Laminate.dyad(x, y))
            try:
                emit(Stitch.dyad(x, y))
            except e:
                if "stitch requires agreeing leading item counts" not in String(e):
                    raise Error(String(e))
                print("invalid")


def selection_fixtures() raises:
    var sources = List[Noun]()
    var shapes = List[List[Int]]([
        List[Int](), [0], [2], [0, 3], [2, 0], [2, 3], [1, 2, 2], [3, 1, 0],
    ])
    for dims in shapes:
        var data = List[Int]()
        for i in range(shape_size(dims)):
            data.append(9 - i)
        sources.append(Noun(data^).with_shape(dims))
    sources.append(Noun(List[Bool]([True, False, False, True])).with_shape([2, 2]))
    var payload = bitcast[DType.float64](UInt64(0xfff8000000000001))
    sources.append(Noun(List[Float64]([-0.0, payload, 1.0, -1.0])).with_shape([2, 2]))
    print("selection")
    for i in range(len(sources)):
        selections(sources[i])
    print("slice")
    for i in range(len(sources)):
        slices(sources[i])
    print("reorder")
    for i in range(len(sources)):
        reorder(sources[i])
    print("rotate")
    for i in range(len(sources)):
        rotations(sources[i])
    print("grids")
    signed_grids()
    print("joins")
    joins(sources)


def main() raises:
    fixtures(List[Int]())
    for a in range(3):
        fixtures([a])
        for b in range(3):
            fixtures([a, b])
            for c in range(3):
                fixtures([a, b, c])
    fixtures([2, 3])
    fixtures([2, 1, 3, 2])
    fixtures([1, 2, 0, 3, 1])
    selection_fixtures()
    print("increment")
    var value = 0
    for i in range(64):
        increment(Noun(value))
        if i < 63:
            value = 2 * value + 1
    var signed = List[Int]([Int.MIN, -2, -1, 0, 1, Int.MAX - 1])
    increment(Noun(signed^).with_shape([2, 3]))
    increment(Noun(List[Int]([0, Int.MAX, -1])))
    increment(Noun(List[Int]()).with_shape([2, 0]))

    print("reshape")
    reshape_fixtures()
    arithmetic_fixtures()
    subtraction_fixtures()
    order_fixtures()
    multiplication_fixtures()
    numpy_vector_fixtures()
    numpy_product_fixtures()
    float64_fixtures()
    rounding_fixtures()
    float64_dyad_fixtures()
    search_fixtures()
    sort_fixtures()
    arg_fixtures()
    remainder_fixtures()
    binary_fixtures()
