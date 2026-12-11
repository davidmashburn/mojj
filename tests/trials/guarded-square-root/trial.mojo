"""A bounded correctness experiment, not an optimizer or a benchmark."""

import mojj as jj
from mojj.nouns import NounDType
from array_runtime import ArrayStep, ArrayView, run_array
from phrase_runtime import prepare_phrase
from std.collections import List
from std.math import isnan, sqrt
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

comptime SOURCE = "sqrt of square"
comptime SCIENTIFIC = "numpy.sqrt of numpy.square"
comptime SENTENCE = "numpy.sqrt numpy.square x"
comptime MIN_POWER = -511
comptime MAX_POWER = 511
comptime EXPONENT_BIAS = 1023
comptime FRACTION_BITS = 52
comptime SIGN: UInt64 = 0x8000000000000000
comptime FRACTION: UInt64 = 0x000fffffffffffff


def bits(x: Float64) -> UInt64:
    return bitcast[DType.uint64](x)


def real(raw: UInt64) -> Float64:
    return bitcast[DType.float64](raw)


def power(k: Int) -> Float64:
    return real(UInt64(k + EXPONENT_BIAS) << FRACTION_BITS)


def exact_atom(x: Float64) -> Bool:
    """+0, or a positive power of two whose square is normal and finite."""
    var raw = bits(x)
    if raw == 0:
        return True
    var exponent = Int(raw >> FRACTION_BITS)
    return (
        raw & (SIGN | FRACTION) == 0
        and MIN_POWER + EXPONENT_BIAS <= exponent <= MAX_POWER + EXPONENT_BIAS
    )


def exact_noun(y: jj.Noun) raises -> Bool:
    if y.dtype != NounDType.FLOAT64:
        return False
    for i in range(y.length()):
        if not exact_atom(y.at(i).as_float()):
            return False
    return True


struct PreparedPowers:
    """Caller selects identity at preparation; each new binding is checked."""

    def __init__(out self):
        pass

    def monad(self, y: jj.Noun) raises -> jj.Noun:
        if not exact_noun(y):
            raise Error("checked identity requires the exact Float64 power domain")
        return jj.Expr["identity"].monad(y)


def runtime_choice(y: jj.Noun) raises -> jj.Noun:
    """Select using current values, preserving the original fallback contract."""
    if exact_noun(y):
        return jj.Expr["identity"].monad(y)
    return jj.Expr[SOURCE].monad(y)


def same_float(actual: Float64, expected: Float64) raises:
    if isnan(expected):
        assert_true(isnan(actual))  # No cross-kernel NaN payload promise.
    else:
        assert_equal(bits(actual), bits(expected))


def same(actual: jj.Noun, expected: jj.Noun) raises:
    assert_equal(actual.dims(), expected.dims())
    assert_true(actual.dtype == expected.dtype)
    for i in range(actual.length()):
        same_float(actual.at(i).as_float(), expected.at(i).as_float())


def prepare_sentence() raises -> List[UInt8]:
    """Bind only this fixture's single x, as Python _arrays.bind does.

    Keep the actual native parser/emitter's unary opcodes. Assert its entire
    layout before replacing the two-byte source position by input-table index 0.
    This is not a general binder and does not exercise Python's wrapper/ABI.
    """
    var source = String(SENTENCE)
    var parsed = prepare_phrase(source)
    assert_equal(len(parsed), 8)
    assert_true(ArrayStep(parsed[0]) == ArrayStep.PROGRAM)
    assert_true(ArrayStep(parsed[1]) == ArrayStep.NAME)
    assert_equal(Int(parsed[2]) + 256 * Int(parsed[3]), source.find("x"))
    assert_true(ArrayStep(parsed[4]) == ArrayStep.SCIENTIFIC_UNARY)
    assert_true(ArrayStep(parsed[6]) == ArrayStep.SCIENTIFIC_UNARY)
    return [parsed[1], 0, parsed[4], parsed[5], parsed[6], parsed[7]]


def runtime_sentence(program: List[UInt8], y: jj.Noun) raises -> jj.Noun:
    assert_true(y.dtype == NounDType.FLOAT64)
    assert_true(y.rank <= 2)
    var values = List[Float64](capacity=y.length())
    for i in range(y.length()):
        values.append(y.at(i).as_float())
    var dims = y.dims()
    var first = dims[0] if y.rank >= 1 else 0
    var second = dims[1] if y.rank == 2 else 0
    # ArrayView is an FFI descriptor; values stays alive throughout run_array.
    var data = Pointer[Float64, MutUntrackedOrigin](
        unsafe_from_address=Int(UInt(values.unsafe_ptr()))
    )
    var view = ArrayView(data, len(values), y.rank, first, second)
    var code = Pointer[UInt8, ImmutAnyOrigin](
        unsafe_from_address=Int(UInt(program.unsafe_ptr()))
    )
    var views = Pointer[ArrayView, ImmutAnyOrigin](
        unsafe_from_address=Int(UInt(Pointer(to=view)))
    )
    return run_array(code, len(program), views, 1)


@fieldwise_init
struct Case(Copyable, Movable):
    var name: String
    var x: Float64


def cases() -> List[Case]:
    return [
        Case("negative", -2.0),
        Case("negative-fraction", -0.1),
        Case("positive-zero", real(0)),
        Case("negative-zero", real(SIGN)),
        Case("minimum-subnormal", real(1)),
        Case("negative-subnormal", real(SIGN | 1)),
        Case("minimum-normal", real(0x0010000000000000)),
        Case("square-underflows-to-zero", power(-538)),
        Case("square-minimum-subnormal-exact", power(-537)),
        Case("square-subnormal-rounded", 1.5 * power(-537)),
        Case("below-domain-exact", power(MIN_POWER - 1)),
        Case("domain-low", power(MIN_POWER)),
        Case("ordinary-decimal", 0.1),
        Case("ordinary-fraction", 1.5),
        Case("ordinary-power", 2.0),
        Case("ordinary-integer", 3.0),
        Case("domain-high", power(MAX_POWER)),
        Case("square-overflows", power(MAX_POWER + 1)),
        Case("maximum-finite", real(0x7fefffffffffffff)),
        Case("positive-infinity", real(0x7ff0000000000000)),
        Case("negative-infinity", real(0xfff0000000000000)),
        Case("positive-quiet-nan", real(0x7ff8000000000042)),
        Case("negative-quiet-nan", real(0xfff8000000000042)),
        Case("signaling-nan", real(0x7ff0000000000042)),
    ]


def test_cases(program: List[UInt8]) raises:
    var prepared = PreparedPowers()
    var values = List[Float64]()
    print("case | input bits (UInt64 decimal) | source bits | identity bits | guarded")
    for c in cases():
        var x = c.x
        var y = jj.Noun(x)
        var source = jj.Expr[SOURCE].monad(y)
        var identity = jj.Expr["identity"].monad(y)
        same_float(jj.Expr[SOURCE].apply(x), source.as_float())
        same(jj.Expr[SCIENTIFIC].monad(y), source)
        same(runtime_sentence(program, y), source)
        same(runtime_choice(y), source)
        # A separate-operations reference, not the rewritten expression.
        var squared = x * x
        same_float(source.as_float(), sqrt(squared))
        if exact_atom(x):
            same(prepared.monad(y), source)
        else:
            with assert_raises(contains="exact Float64 power domain"):
                _ = prepared.monad(y)
        print(c.name, "|", bits(x), "|", bits(source.as_float()), "|",
              bits(identity.as_float()), "|", exact_atom(x))
        values.append(x)
    # Also compare array kernels, shape/dtype and fallback with the scalar path.
    for dims in [List[Int]([24]), List[Int]([4, 6])]:
        var y = jj.Noun(values).with_shape(dims)
        var source = jj.Expr[SOURCE].monad(y)
        same(jj.Expr[SCIENTIFIC].monad(y), source)
        same(runtime_sentence(program, y), source)
        same(runtime_choice(y), source)
        for i in range(len(values)):
            same_float(source.at(i).as_float(), jj.Expr[SOURCE].apply(values[i]))
    print("PASS 24 edge/ordinary scalars; mixed shapes [24] and [4,6]")


def test_domain(program: List[UInt8]) raises:
    var values: List[Float64] = [0.0]
    for k in range(MIN_POWER, MAX_POWER + 1):
        var x = power(k)
        assert_true(exact_atom(x))
        assert_equal(bits(jj.Expr[SOURCE].apply(x)), bits(x))
        values.append(x)
    assert_equal(len(values), 1024)
    var prepared = PreparedPowers()
    for dims in [List[Int]([1024]), List[Int]([32, 32])]:
        var y = jj.Noun(values).with_shape(dims)
        same(jj.Expr[SOURCE].monad(y), y)
        same(jj.Expr[SCIENTIFIC].monad(y), y)
        same(runtime_sentence(program, y), y)
        same(prepared.monad(y), y)
        same(runtime_choice(y), y)
    var empty = jj.Noun(List[Float64]()).with_shape([0, 2])
    same(jj.Expr[SOURCE].monad(empty), empty)
    same(runtime_sentence(program, empty), empty)
    same(prepared.monad(empty), empty)
    assert_true(not exact_atom(power(MIN_POWER - 1)))
    assert_true(not exact_atom(power(MAX_POWER + 1)))
    assert_true(not exact_atom(real(bits(1.0) - 1)))
    assert_true(not exact_atom(real(bits(1.0) + 1)))
    print("PASS all 1024 domain atoms; shapes [1024], [32,32], empty [0,2]")


def test_invalid_rewrites() raises:
    # Nonnegative, finite and even strictly positive are insufficient in Float64.
    for x in [real(SIGN), real(1), power(-538), 1.5 * power(-537), power(512)]:
        assert_true(x >= 0.0)
        assert_true(bits(jj.Expr[SOURCE].apply(x)) != bits(x))
        # Replacing by abs(x) fixes sign alone, but not under/overflow/rounding.
        if bits(x) != SIGN:
            assert_true(bits(jj.Expr[SOURCE].apply(x)) != bits(abs(x)))
    assert_equal(jj.Expr[SOURCE].apply(-2.0), 2.0)
    assert_true(jj.Expr[SOURCE].apply(-2.0) != -2.0)
    # Outside the sufficient domain need not mean unequal.
    for x in [1.5, 3.0, power(-537), power(-512)]:
        assert_true(not exact_atom(x))
        assert_equal(bits(jj.Expr[SOURCE].apply(x)), bits(x))
    var prepared = PreparedPowers()
    for y in [jj.Noun(3), jj.Noun(True)]:
        var source = jj.Expr[SOURCE].monad(y)
        var identity = jj.Expr["identity"].monad(y)
        assert_true(source.dtype == NounDType.FLOAT64)
        assert_true(source.dtype != identity.dtype)
        assert_true(not exact_noun(y))
        same(runtime_choice(y), source)
        with assert_raises(contains="exact Float64 power domain"):
            _ = prepared.monad(y)
    var large_integer = jj.Noun(3037000500)
    assert_equal(jj.Expr["identity"].monad(large_integer).as_int(), 3037000500)
    with assert_raises(contains="overflow"):
        _ = jj.Expr[SOURCE].monad(large_integer)
    with assert_raises(contains="overflow"):
        _ = runtime_choice(large_integer)
    print("PASS invalid sign/nonnegative/finite/abs/dtype/overflow rewrites")


def main() raises:
    print("authored compiled phrase:", jj.Expr[SOURCE].describe())
    print("compiled scientific phrase:", jj.Expr[SCIENTIFIC].describe())
    # The runtime parser accepts the syntax; its verb emitter lacks Root.
    try:
        _ = prepare_phrase(String(SOURCE))
        raise Error("expected unsupported runtime verb")
    except error:
        assert_true(String(error).find("'sqrt' is unsupported as a monad") >= 0)
        print("runtime verb diagnostic:", error)
    var program = prepare_sentence()
    test_cases(program)
    test_domain(program)
    test_invalid_rewrites()
    print("PASS guarded-square-root")
