from std.collections import List
from std.math import inf, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from test_reference_expr import same

from mojj.nouns import (
    Noun,
    NounDType,
    NounProvider,
    SCALAR_RANK,
    VECTOR_RANK,
    Float64NounProvider,
)
from mojj.verbs import (
    WHOLE_NOUN_RANK,
    Plus,
    Minus,
    Times,
    Divide,
    Squared,
    Doubled,
    Root,
    Left,
    Right,
    Tally,
    Insert,
    Hook,
    Fork,
    ComposeAll,
    Atop,
    BindLeft,
    BindRight,
    BindLeftNoun,
    BindRightNoun,
    Constant,
    ConstantNoun,
)


struct FloatVectorProvider(NounProvider):
    @staticmethod
    def value() raises -> Noun:
        var values: List[Float64] = [1.5, 2.5]
        return Noun(values)

    @staticmethod
    def describe() -> String:
        return "1.5 2.5"


def assert_int_scalar(value: Noun, expected: Int) raises:
    assert_equal(value.rank, SCALAR_RANK)
    assert_true(value.dtype == NounDType.INT)
    assert_equal(value.length(), 1)
    assert_equal(value.as_int(), expected)


def assert_float_scalar(value: Noun, expected: Float64) raises:
    assert_equal(value.rank, SCALAR_RANK)
    assert_true(value.dtype == NounDType.FLOAT64)
    assert_equal(value.length(), 1)
    var difference = abs(value.as_float() - expected)
    assert_true(difference <= 1.0e-12, "Float64 scalar differs")


def assert_int_vector(value: Noun, expected: List[Int]) raises:
    assert_equal(value.rank, VECTOR_RANK)
    assert_true(value.dtype == NounDType.INT)
    assert_equal(value.length(), len(expected))
    for index in range(len(expected)):
        assert_equal(value.at(index).as_int(), expected[index])


def assert_float_vector(value: Noun, expected: List[Float64]) raises:
    assert_equal(value.rank, VECTOR_RANK)
    assert_true(value.dtype == NounDType.FLOAT64)
    assert_equal(value.length(), len(expected))
    for index in range(len(expected)):
        var difference = abs(value.at(index).as_float() - expected[index])
        assert_true(difference <= 1.0e-12, "Float64 cell differs")


def test_noun_storage_rank_shape_and_reuse() raises:
    var scalar = Noun(7)
    assert_equal(scalar.rank, SCALAR_RANK)
    assert_true(scalar.dtype == NounDType.INT)
    assert_equal(scalar.length(), 1)
    assert_equal(scalar.at(0).as_int(), 7)

    var source_values: List[Int] = [2, 4, 6]
    var vector = Noun(source_values)
    source_values[0] = 99
    assert_int_vector(vector, List[Int]([2, 4, 6]))
    assert_equal(vector.at(1).rank, SCALAR_RANK)
    assert_equal(vector.at(1).as_int(), 4)

    var empty_int = Noun(List[Int]())
    var singleton_float = Noun(List[Float64]([3.5]))
    assert_equal(empty_int.rank, VECTOR_RANK)
    assert_equal(empty_int.length(), 0)
    assert_equal(singleton_float.rank, VECTOR_RANK)
    assert_equal(singleton_float.length(), 1)
    assert_true(singleton_float.at(0).dtype == NounDType.FLOAT64)

    with assert_raises(contains="noun index out of range"):
        _ = vector.at(3)
    with assert_raises(contains="as_float requires a scalar"):
        _ = vector.as_float()
    with assert_raises(contains="as_floats requires a vector"):
        _ = scalar.as_floats()

    var output = Minus.monad(vector)
    output.int_values[0] = 100
    assert_equal(vector.at(0).as_int(), 2)


def test_numeric_bool_promotion_and_agreement() raises:
    assert_int_scalar(Plus.dyad(Noun(True), Noun(True)), 2)
    assert_int_scalar(Minus.dyad(Noun(False), Noun(True)), -1)
    assert_int_scalar(Times.dyad(Noun(True), Noun(True)), 1)
    assert_true(isnan(Divide.dyad(Noun(False), Noun(False)).as_float()))
    for zero in List[Float64]([0.0, -0.0]):
        for other in List[Float64]([0.0, -0.0]):
            assert_true(isnan(Divide.dyad(Noun(zero), Noun(other)).as_float()))
    var infinity = inf[DType.float64]()
    assert_equal(Divide.dyad(Noun(1.0), Noun(-0.0)).as_float(), -infinity)
    assert_equal(Divide.dyad(Noun(-1.0), Noun(-0.0)).as_float(), infinity)

    var booleans: List[Bool] = [True, False, True]
    assert_int_vector(
        Plus.dyad(Noun(booleans), Noun(2)),
        List[Int]([3, 2, 3]),
    )
    assert_int_scalar(Insert[Plus].monad(Noun(booleans)), 2)
    assert_int_scalar(Insert[Plus].monad(Noun(List[Bool]())), 0)

    var ints: List[Int] = [1, 2, 3]
    assert_int_vector(
        Plus.dyad(Noun(1), Noun(ints)),
        List[Int]([2, 3, 4]),
    )
    with assert_raises(contains="shape agreement failed"):
        _ = Plus.dyad(Noun(List[Int]([1, 2])), Noun(List[Int]([3])))

    with assert_raises(contains="Int overflow"):
        _ = Plus.dyad(Noun(Int.MAX), Noun(True))


def test_hooks_forks_composition_and_reductions() raises:
    assert_int_scalar(Hook[Minus, Squared].monad(Noun(3)), -6)
    assert_int_scalar(ComposeAll[Minus, Squared].monad(Noun(3)), -9)
    assert_int_scalar(Fork[Squared, Plus, Doubled].monad(Noun(3)), 15)

    var values: List[Int] = [1, 2, 3]
    assert_int_scalar(Insert[Minus].monad(Noun(values)), 2)

    var mean_values: List[Int] = [1, 2, 3, 4]
    comptime Mean = Fork[Insert[Plus], Divide, Tally]
    assert_float_scalar(Mean.monad(Noun(mean_values)), 2.5)
    assert_true(isnan(Mean.monad(Noun(List[Int]())).as_float()))

    with assert_raises(contains="negative real"):
        _ = Root.monad(Noun(-1))
    assert_equal(Squared.dyad(Noun(1), Noun(1)).as_bool(), False)
    assert_equal(Root.dyad(Noun(2), Noun(4)).as_float(), 2.0)
    assert_int_vector(Tally.dyad(Noun(2), Noun(3)), List[Int]([3, 3]))


def test_float64_kernel_fast_paths() raises:
    """The unboxed Float64 kernels must match the generic path exactly."""
    var values: List[Float64] = [1.0, -2.0, 0.0, 4.0]
    assert_float_vector(
        Doubled.monad(Noun(values)), List[Float64]([2.0, -4.0, 0.0, 8.0])
    )
    assert_float_vector(
        Squared.monad(Noun(values)), List[Float64]([1.0, 4.0, 0.0, 16.0])
    )
    assert_float_vector(
        Minus.monad(Noun(values)), List[Float64]([-1.0, 2.0, 0.0, -4.0])
    )
    assert_float_vector(
        Times.monad(Noun(values)), List[Float64]([1.0, -1.0, 0.0, 1.0])
    )

    var quotients: List[Float64] = [2.0, -4.0, 0.5]
    assert_float_vector(
        Divide.monad(Noun(quotients)), List[Float64]([0.5, -0.25, 2.0])
    )
    var squares: List[Float64] = [1.0, 4.0, 0.0]
    assert_float_vector(Root.monad(Noun(squares)), List[Float64]([1.0, 2.0, 0.0]))
    with assert_raises(contains="negative real"):
        _ = Root.monad(Noun(values))

    # Reduction keeps the documented right fold and the exact Float64 order.
    var three: List[Float64] = [1.0, 2.0, 3.0]
    assert_float_scalar(Insert[Minus].monad(Noun(three)), 2.0)
    var halving: List[Float64] = [1.0, 2.0, 4.0]
    assert_float_scalar(Insert[Divide].monad(Noun(halving)), 2.0)
    var cancel: List[Float64] = [1.0, 1e16, -1e16, 1.0]
    assert_float_scalar(Insert[Plus].monad(Noun(cancel)), 1.0)
    var singleton: List[Float64] = [3.5]
    assert_float_scalar(Insert[Plus].monad(Noun(singleton)), 3.5)
    assert_float_scalar(Insert[Plus].monad(Noun(List[Float64]())), 0.0)

    var row = Noun(List[Float64]([3.5])).with_shape([1, 1])
    var extracted = Insert[Plus].monad(row)
    assert_float_vector(extracted, List[Float64]([3.5]))
    extracted.float_values[0] = 9.0
    assert_equal(row.float_values[0], 3.5)
    var no_columns = Noun(List[Float64]()).with_shape([2, 0])
    assert_float_vector(Insert[Plus].monad(no_columns), List[Float64]())
    var matrix = Noun(List[Float64]([9., 1., 4., 7., 2., 3.])).with_shape([3, 2])
    assert_float_vector(Insert[Minus].monad(matrix), List[Float64]([7., -3.]))

    _ = matrix.float_values.pop()
    with assert_raises(contains="noun index out of range"):
        _ = Insert[Plus].monad(matrix)

    # Atop maps the per-cell kernel over a Float64 result vector.
    assert_float_vector(
        Atop[Squared, Doubled].monad(Noun(three)),
        List[Float64]([4.0, 16.0, 36.0]),
    )
    var empty_atop = Atop[Squared, Doubled].monad(Noun(List[Float64]()))
    assert_equal(empty_atop.rank, VECTOR_RANK)
    assert_true(empty_atop.dtype == NounDType.FLOAT64)
    assert_equal(empty_atop.length(), 0)


def test_atop_vs_compose_and_bound_ranks() raises:
    var x: List[Int] = [1, 2, 3, 4]
    var y: List[Int] = [7, 5, 3, 2]
    var per_cell = Atop[Insert[Times], Plus].dyad(Noun(x), Noun(y))
    var whole = ComposeAll[Insert[Times], Plus].dyad(Noun(x), Noun(y))
    assert_int_vector(per_cell, List[Int]([8, 7, 6, 6]))
    assert_int_scalar(whole, 2016)

    comptime AddTen = BindLeft[10, Plus]
    comptime SubtractTen = BindRight[Minus, 10]
    assert_equal(AddTen.monad_rank(), WHOLE_NOUN_RANK)
    assert_equal(SubtractTen.monad_rank(), WHOLE_NOUN_RANK)
    assert_int_vector(
        AddTen.monad(Noun(List[Int]([1, 2]))),
        List[Int]([11, 12]),
    )
    assert_int_scalar(SubtractTen.monad(Noun(3)), -7)

    var bound_product = Atop[Insert[Times], AddTen].monad(
        Noun(List[Int]([1, 2, 3]))
    )
    assert_int_scalar(bound_product, 1716)
    assert_int_vector(
        Atop[Insert[Times], Plus].monad(Noun(List[Int]([1, 2, 3]))),
        List[Int]([1, 2, 3]),
    )


def test_provider_bindings_and_constants() raises:
    comptime FloatPlus = BindLeftNoun[Float64NounProvider[2.5], Plus]
    comptime FloatMinus = BindRightNoun[Minus, Float64NounProvider[2.5]]
    assert_float_scalar(FloatPlus.monad(Noun(1)), 3.5)
    assert_float_scalar(FloatMinus.monad(Noun(1)), -1.5)

    comptime FloatVectorConstant = ConstantNoun[FloatVectorProvider]
    var first = FloatVectorConstant.monad(Noun(0))
    first.float_values[0] = 99.0
    var second = FloatVectorConstant.monad(Noun(0))
    assert_float_vector(second, List[Float64]([1.5, 2.5]))
    assert_equal(FloatVectorConstant.monad_rank(), WHOLE_NOUN_RANK)
    assert_equal(Constant[7].monad(Noun(0)).as_int(), 7)


def test_numeric_reflex_definitions() raises:
    # Two full SIMD groups, then a scalar tail. Include both kinds of NaN.
    var values = List[Float64]([
        -0.0, 0.0, -2.5, bitcast[DType.float64](UInt64(0x7ff8000000001234)),
        inf[DType.float64](), -1.5, 1.0e-200, 1.0e200,
        bitcast[DType.float64](UInt64(0xfff0000000005678)),
    ])
    for y in [
        Noun(True), Noun(-3), Noun(-0.0),
        Noun(List[Bool]([True, False, True])),
        Noun(List[Int]([3, -4, 0, 2])).with_shape(List[Int]([2, 2])),
        Noun(List[Float64]()).with_shape(List[Int]([0, 2])),
        Noun(values).with_shape(List[Int]([3, 3])),
    ]:
        same(Squared.monad(y), Times.dyad(y, y))
        same(Doubled.monad(y), Plus.dyad(y, y))


def test_exact_overflow_and_unsupported_valences() raises:
    with assert_raises(contains="Int overflow in square"):
        _ = Squared.monad(Noun(Int.MAX))
    with assert_raises(contains="Int overflow in double"):
        _ = Doubled.monad(Noun(Int.MAX))
    assert_int_scalar(Insert[Plus].dyad(Noun(1), Noun(2)), 3)
    with assert_raises(contains="BindLeft dyad is unsupported"):
        _ = BindLeft[10, Plus].dyad(Noun(1), Noun(2))
    with assert_raises(contains="BindRightNoun dyad is unsupported"):
        _ = BindRightNoun[Plus, Float64NounProvider[2.5]].dyad(
            Noun(1), Noun(2)
        )


def main() raises:
    var groups: Int = 0
    test_noun_storage_rank_shape_and_reuse()
    groups += 1
    test_numeric_bool_promotion_and_agreement()
    groups += 1
    test_hooks_forks_composition_and_reductions()
    groups += 1
    test_float64_kernel_fast_paths()
    groups += 1
    test_atop_vs_compose_and_bound_ranks()
    groups += 1
    test_provider_bindings_and_constants()
    groups += 1
    test_numeric_reflex_definitions()
    groups += 1
    test_exact_overflow_and_unsupported_valences()
    groups += 1
    print("PASS test_verbs: ", groups, " test groups")
