"""Dyadic reflection, with separate checks for the public verb boundary."""

from std.collections import List
from std.memory import Pointer, bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import ArrayGrad, Bindings, Expr, Noun
from mojj._atomic import AtomicKernel
from mojj._syntax import Kind, parse
from mojj._optimizer import _lower
from mojj.nouns import NounDType
from mojj.predicates import Greater, GreaterEqual, Less, LessEqual
from mojj.verbs import Insert
from phrase_runtime import evaluate_buffer, prepare_phrase, Step


# Model a named arm change at the atom boundary. The original type supplies
# only the public shell. No call reaches its original dyadic implementation.
struct ReflectedArm[Public: AtomicKernel, Retained: AtomicKernel](AtomicKernel):
    @staticmethod
    def describe() -> String:
        return Self.Public.describe()

    @staticmethod
    def monad_dtype(dtype: NounDType) raises -> NounDType:
        return Self.Public.monad_dtype(dtype)

    @staticmethod
    def scalar_monad(y: Noun) raises -> Noun:
        return Self.Public.scalar_monad(y)

    @staticmethod
    def dyad_dtype(x: NounDType, y: NounDType) raises -> NounDType:
        return NounDType.BOOL

    @staticmethod
    def scalar_dyad(x: Noun, y: Noun) raises -> Noun:
        return Self.Retained.scalar_dyad(y, x)

    @staticmethod
    def insert_identity(dtype: NounDType) raises -> Noun:
        return Self.Public.insert_identity(dtype)


comptime GT = ReflectedArm[Greater, Less]
comptime GE = ReflectedArm[GreaterEqual, LessEqual]


def same(a: Noun, b: Noun) raises:
    assert_equal(a.dtype.describe(), b.dtype.describe())
    assert_equal(a.rank, b.rank)
    assert_equal(a.dims(), b.dims())
    assert_equal(a.length(), b.length())
    for i in range(a.length()):
        if a.is_bool():
            assert_equal(a.at(i).as_bool(), b.at(i).as_bool())
        elif a.is_float64():
            assert_equal(bitcast[DType.uint64](a.at(i).as_float()),
                         bitcast[DType.uint64](b.at(i).as_float()))
        else:
            assert_equal(a.at(i).as_int(), b.at(i).as_int())


def shape_error[Op: AtomicKernel](x: Noun, y: Noun) -> String:
    try:
        _ = Op.dyad(x, y)
    except e:
        return String(e)
    return ""


def fixtures() raises -> List[Noun]:
    var nouns: List[Noun] = [
        Noun(False), Noun(True), Noun(Int.MIN), Noun(Int.MAX),
        Noun(-1), Noun(0), Noun(1), Noun(2),
        Noun(9007199254740991), Noun(9007199254740992), Noun(9007199254740993),
        Noun(List[Bool]([True, False])), Noun(List[Int]([0, 2])),
        Noun(List[Int]([1, 2, 3])), Noun(List[Float64]([0.0, 2.0])),
        Noun(List[Int]([1, 2, 3, 4, 5, 6])).with_shape([2, 3]),
        Noun(List[Float64]([-0.0, 1.0, 2.0, 3.0])).with_shape([2, 2, 1]),
    ]
    var float_bits: List[UInt64] = [
        0x0000000000000000, 0x8000000000000000,  # signed zeros
        0x0000000000000001, 0x8000000000000001,  # signed minimum subnormals
        0x000fffffffffffff, 0x0010000000000000,
        0x3feffffffffffdff, 0x3feffffffffffe00, 0x3feffffffffffe01,
        0x3ff0000000000000,
        0x3ff00000000000ff, 0x3ff0000000000100, 0x3ff0000000000101,
        0x4340000000000000, 0x43e0000000000000, 0xc3e0000000000000,
        0x7fefffffffffffff, 0xffefffffffffffff,
        0x7ff0000000000000, 0xfff0000000000000,
        0x7ff8000000000001, 0xfff8000000005678,  # quiet NaNs
        0x7ff0000000001234, 0xfff0000000009abc,  # signaling NaNs
    ]
    for raw in float_bits:
        nouns.append(Noun(bitcast[DType.float64](raw)))
    for dims in [List[Int]([0]), List[Int]([0, 3]), List[Int]([2, 0]),
                 List[Int]([2, 0, 3]), List[Int]([Int.MAX, Int.MAX, 0])]:
        nouns.append(Noun(List[Bool]()).with_shape(dims))
        nouns.append(Noun(List[Int]()).with_shape(dims))
        nouns.append(Noun(List[Float64]()).with_shape(dims))
    return nouns^


def check_pair[Target: AtomicKernel, Named: AtomicKernel, phrase: StringLiteral](
    x: Noun, y: Noun,
) raises -> Bool:
    var error = shape_error[Target](x, y)
    if error:
        assert_true("shape agreement failed" in error)
        assert_equal(shape_error[Named](x, y), error)
        try:
            _ = Expr[phrase].dyad(x, y)
        except e:
            assert_true("shape agreement failed" in String(e))
            return False
        raise Error("reflected phrase accepted incompatible shapes")

    var expected = Target.dyad(x, y)
    assert_true(expected.is_bool())
    same(Expr[phrase].dyad(x, y), expected)
    same(Named.dyad(x, y), expected)
    return True


def numeric_controls() raises:
    var one = Noun(1.0)
    var inside = Noun(bitcast[DType.float64](UInt64(0x3feffffffffffe01)))
    var boundary = Noun(bitcast[DType.float64](UInt64(0x3feffffffffffe00)))
    var nan = Noun(bitcast[DType.float64](UInt64(0x7ff8000000000001)))

    same(Greater.dyad(one, inside), Noun(False))
    same(Greater.dyad(one, boundary), Noun(True))
    same(GreaterEqual.dyad(inside, one), Noun(True))
    same(GreaterEqual.dyad(boundary, one), Noun(False))
    same(GreaterEqual.dyad(one, nan), Noun(False))
    same(Expr["less_equal reflex"].dyad(one, nan), Noun(False))
    same(Greater.dyad(nan, one), Noun(False))
    same(Expr["less reflex"].dyad(nan, one), Noun(False))
    same(Greater.dyad(Noun(Int.MAX), Noun(Int.MAX - 1)), Noun(True))
    var rounded = Noun(Float64(Int.MAX))
    same(Greater.dyad(Noun(Int.MAX), rounded), Noun(False))
    same(GreaterEqual.dyad(Noun(Int.MAX), rounded), Noun(True))


def typed_access_controls[Target: AtomicKernel]() raises:
    var ints = Noun(List[Int]([1]))
    var bools = Noun(List[Bool]([True]))
    with assert_raises(contains="as_int requires a scalar noun"):
        _ = Target.scalar_dyad(ints, bools)
    with assert_raises(contains="as_bool requires a scalar noun"):
        _ = Target.scalar_dyad(bools, ints)

    # Float comparison reads the Bool fallback for a raw, unknown dtype.
    var unknown = Noun(True)
    unknown.dtype = NounDType(-1)
    same(Target.dyad(unknown, Noun(0.0)), Noun(True))
    same(Target.dyad(Noun(0.0), unknown), Noun(False))
    with assert_raises(contains="exact integer access requires an Int or Bool noun"):
        _ = Target.dyad(unknown, Noun(0))
    with assert_raises(contains="exact integer access requires an Int or Bool noun"):
        _ = Target.dyad(Noun(0), unknown)


def boundary_controls() raises:
    var x = Noun(List[Int]([1, 2]))
    var y = Noun(List[Int]([1, 2, 3]))
    with assert_raises(contains="vector lengths 2 and 3 differ"):
        _ = Expr["greater"].dyad(x, y)
    with assert_raises(contains="vector lengths 3 and 2 differ"):
        _ = Expr["less reflex"].dyad(x, y)
    with assert_raises(contains="vector lengths 2 and 3 differ"):
        _ = Expr["greater_equal"].dyad(x, y)
    with assert_raises(contains="vector lengths 3 and 2 differ"):
        _ = Expr["less_equal reflex"].dyad(x, y)

    var empty = Noun(List[Int]())
    var empty_rows = empty.with_shape([0, 3])
    same(Expr["greater insert"].monad(empty), Noun(False))
    same(Expr["greater_equal insert"].monad(empty), Noun(True))
    same(Insert[GT].monad(empty_rows), Noun(List[Bool]([False, False, False])))
    same(Insert[GE].monad(empty_rows), Noun(List[Bool]([True, True, True])))
    with assert_raises(contains="Insert identity is unsupported for this verb"):
        _ = Expr["(less reflex) insert"].monad(empty)
    with assert_raises(contains="Insert identity is unsupported for this verb"):
        _ = Expr["(less_equal reflex) insert"].monad(empty_rows)
    same(Expr["greater insert"].monad(y), Expr["(less reflex) insert"].monad(y))
    same(Expr["greater_equal insert"].monad(y),
         Expr["(less_equal reflex) insert"].monad(y))

    var rank_inputs = [x.copy(), empty_rows.copy(), empty.with_shape([2, 0, 3])]
    for i in range(len(rank_inputs)):
        ref a = rank_inputs[i]
        same(Expr["greater rank 1"].dyad(a, a),
             Expr["(less reflex) rank 1"].dyad(a, a))
        same(Expr["greater_equal rank 1"].dyad(a, a),
             Expr["(less_equal reflex) rank 1"].dyad(a, a))
    same(GE.monad(y), Noun(List[Int]([2, 3, 4])))
    same(Expr["decrement"].monad(Noun(True)), Noun(0))
    same(Expr["increment"].monad(Noun(True)), Noun(2))
    same(Expr["less_equal reflex"].monad(Noun(4)), Noun(True))
    same(Expr["less reflex"].monad(Noun(4)), Noun(False))
    with assert_raises(contains="greater monad is unsupported"):
        _ = GT.monad(Noun(4))
    with assert_raises(contains="Int overflow in increment"):
        _ = GE.monad(Noun(Int.MAX))
    with assert_raises(contains="Int overflow in decrement"):
        _ = Expr["decrement"].monad(Noun(Int.MIN))


def run_prepared_scalar(program: List[UInt8], input: Float64) raises -> Float64:
    # The prepared API accepts C-ABI pointers. Both borrows live through the call.
    var code = Pointer[UInt8, ImmutAnyOrigin](
        unsafe_from_address=Int(UInt(program.unsafe_ptr()))
    )
    var data = Pointer[Float64, ImmutAnyOrigin](
        unsafe_from_address=Int(UInt(Pointer(to=input)))
    )
    return evaluate_buffer(code, len(program), data, 1)


def structure_and_ad() raises:
    assert_equal(Expr["gt"].describe(), "greater")
    assert_equal(Expr[">"].describe(), GT.describe())
    assert_equal(Expr[">:"].describe(), GE.describe())
    assert_equal(Expr["increment"].describe(), "increment")
    assert_equal(Expr["less reflex"].describe(), "reflex(less)")
    assert_equal(Expr["less_equal reflex"].describe(), "reflex(less_equal)")
    assert_equal(GT.left_rank(), Greater.left_rank())
    assert_equal(GE.right_rank(), GreaterEqual.right_rank())
    for phrase in ["x > y", "x gt y", "x greater y"]:
        var tree = parse(phrase, session=True)
        assert_equal(tree.error, "")
        var lowered = _lower(tree^)
        assert_true(lowered.nodes[lowered.nodes[lowered.root].a].kind == Kind.GREATER)
    for phrase in ["x >: y", "x ge y", "x greater_equal y"]:
        var tree = parse(phrase, session=True)
        assert_equal(tree.error, "")
        var lowered = _lower(tree^)
        assert_true(lowered.nodes[lowered.nodes[lowered.root].a].kind == Kind.GREATER_EQUAL)
    for phrase in ["x (less reflex) y", "x (less_equal reflex) y"]:
        var tree = parse(phrase, session=True)
        assert_equal(tree.error, "")
        var lowered = _lower(tree^)
        assert_true(lowered.nodes[lowered.nodes[lowered.root].a].kind == Kind.REFLEX)
    for pair in [("greater", "less reflex"), ("greater_equal", "less_equal reflex")]:
        var named = String(pair[0])
        var reflected = String(pair[1])
        var found_gap = False
        for _ in range(16):
            named = "identity of (" + named + ")"
            reflected = "identity of (" + reflected + ")"
            var error = parse(reflected.copy()).error
            if parse(named.copy()).error == "" and "expression nesting exceeds" in error:
                found_gap = True
                break
        assert_true(found_gap)

    same(Expr["increment derivative"].monad(Noun(4.0)), Noun(1.0))
    same(Expr["decrement derivative"].monad(Noun(4.0)), Noun(1.0))
    for phrase in ["greater derivative", "(less reflex) derivative",
                   "(less_equal reflex) derivative", "(2 bind greater_equal) derivative"]:
        assert_true("derivative does not support" in parse(phrase).error)
    var env = Bindings()
    env.assign("x", Noun(1.0))
    env.assign("y", Noun(0.0))
    same(ArrayGrad["x greater y"].value(env),
         ArrayGrad["x (less reflex) y"].value(env))
    same(ArrayGrad["x greater_equal y"].value(env),
         ArrayGrad["x (less_equal reflex) y"].value(env))

    # Named dyadic sentences are outside the prepared bytecode registry.
    for phrase in ["x greater y", "x greater_equal y",
                   "x (less reflex) y", "x (less_equal reflex) y"]:
        with assert_raises(contains="unsupported scientific operation"):
            _ = prepare_phrase(phrase)
    var increase = prepare_phrase("(square of increment) derivative")
    var decrease = prepare_phrase("(square of decrement) derivative")
    assert_equal(increase[0], Step.SCALAR.code)
    assert_equal(decrease[0], Step.SCALAR.code)
    assert_equal(run_prepared_scalar(increase, 4.0), 10.0)
    assert_equal(run_prepared_scalar(decrease, 4.0), 6.0)


def main() raises:
    var inputs = fixtures()
    var successes = 0
    for i in range(len(inputs)):
        for j in range(len(inputs)):
            var gt = check_pair[Greater, GT, "less reflex"](inputs[i], inputs[j])
            var ge = check_pair[GreaterEqual, GE, "less_equal reflex"](inputs[i], inputs[j])
            assert_equal(gt, ge)
            successes += Int(gt)
    numeric_controls()
    typed_access_controls[Greater]()
    typed_access_controls[GreaterEqual]()
    boundary_controls()
    structure_and_ad()
    print("Each pair:", successes, "exact successes and",
          len(inputs) * len(inputs) - successes, "matching error domains")
    print("PASS numeric, typed access, modifier, optimizer, AD and prepared admission controls")
