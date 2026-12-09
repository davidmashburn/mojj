"""SPUC ravel invariant: shape-preserving unary compositions cannot see rank."""
from std.collections import List
from std.testing import assert_equal, assert_true

from mojj import Noun, numpy_exp, numpy_logical_not, numpy_sin
from mojj.arrays import Copy, RavelAppend
from mojj.verbs import Minus, Squared, Tally, Times


def int_ravel(source: Noun) raises -> List[Int]:
    var flat = RavelAppend.monad(source)
    var words = List[Int]()
    for i in range(flat.length()):
        words.append(flat.at(i).as_int())
    return words^


def float_ravel(source: Noun) raises -> List[Float64]:
    var flat = RavelAppend.monad(source)
    var words = List[Float64]()
    for i in range(flat.length()):
        words.append(flat.at(i).as_float())
    return words^


def int_spuc_chain(y: Noun) raises -> Noun:
    """A fixed composition of seed SPUC monads on integers."""
    return Squared.monad(Times.monad(Minus.monad(y)))


def float_spuc_chain(y: Noun) raises -> Noun:
    return numpy_logical_not(numpy_sin(numpy_exp(y)))


def shaped_ints(values: List[Int], dims: List[Int]) raises -> Noun:
    return Noun(values.copy()).with_shape(dims.copy())


def check_int_layout(values: List[Int], dims: List[Int], baseline_ravel: List[Int], baseline_values: List[Int]) raises:
    var source = shaped_ints(values, dims)
    assert_equal(int_ravel(source), baseline_ravel)
    var mapped = int_spuc_chain(source)
    assert_equal(mapped.int_values, baseline_values)
    assert_true(source.same_shape(mapped))


def check_float_layout(
    values: List[Float64], dims: List[Int], baseline_ravel: List[Float64], baseline_values: List[Float64]
) raises:
    var source = Noun(values.copy()).with_shape(dims.copy())
    assert_equal(float_ravel(source), baseline_ravel)
    var mapped = float_spuc_chain(source)
    assert_equal(mapped.float_values, baseline_values)
    assert_true(source.same_shape(mapped))


def main() raises:
    var ints = List[Int]()
    for value in range(1, 7):
        ints.append(value)

    var dims_vec6 = List[Int]()
    dims_vec6.append(6)
    var baseline_int = shaped_ints(ints.copy(), dims_vec6.copy())
    var baseline_int_ravel = int_ravel(baseline_int.copy())
    var baseline_int_mapped = int_spuc_chain(baseline_int.copy()).int_values.copy()
    var dims_2x3 = List[Int]()
    dims_2x3.append(2)
    dims_2x3.append(3)
    check_int_layout(ints.copy(), dims_vec6.copy(), baseline_int_ravel.copy(), baseline_int_mapped.copy())
    check_int_layout(ints.copy(), dims_2x3.copy(), baseline_int_ravel.copy(), baseline_int_mapped.copy())
    var dims_3x2 = List[Int]()
    dims_3x2.append(3)
    dims_3x2.append(2)
    check_int_layout(ints.copy(), dims_3x2.copy(), baseline_int_ravel.copy(), baseline_int_mapped.copy())
    var dims_1x1x6 = List[Int]()
    dims_1x1x6.append(1)
    dims_1x1x6.append(1)
    dims_1x1x6.append(6)
    check_int_layout(ints.copy(), dims_1x1x6.copy(), baseline_int_ravel.copy(), baseline_int_mapped.copy())

    var floats = List[Float64]()
    floats.append(0.5)
    floats.append(-1.0)
    floats.append(2.0)
    floats.append(0.0)

    var dims_vec4 = List[Int]()
    dims_vec4.append(4)
    var baseline_float = Noun(floats.copy()).with_shape(dims_vec4.copy())
    var baseline_float_ravel = float_ravel(baseline_float.copy())
    var baseline_float_mapped = float_spuc_chain(baseline_float.copy()).float_values.copy()

    check_float_layout(floats.copy(), dims_vec4.copy(), baseline_float_ravel.copy(), baseline_float_mapped.copy())
    var dims_2x2 = List[Int]()
    dims_2x2.append(2)
    dims_2x2.append(2)
    check_float_layout(floats.copy(), dims_2x2.copy(), baseline_float_ravel.copy(), baseline_float_mapped.copy())
    var dims_1x2x2 = List[Int]()
    dims_1x2x2.append(1)
    dims_1x2x2.append(2)
    dims_1x2x2.append(2)
    check_float_layout(floats.copy(), dims_1x2x2.copy(), baseline_float_ravel.copy(), baseline_float_mapped.copy())

    var long_vec = shaped_ints(ints.copy(), dims_vec6.copy())
    var matrix_2x3 = shaped_ints(ints.copy(), dims_2x3.copy())
    assert_equal(int_ravel(long_vec), int_ravel(matrix_2x3))
    assert_equal(Tally.monad(long_vec.copy()).as_int(), 6)
    assert_equal(Tally.monad(matrix_2x3.copy()).as_int(), 2)
    assert_equal(Copy.monad(long_vec.copy()).as_int(), 6)
    assert_equal(Copy.monad(matrix_2x3.copy()).as_int(), 2)

    print("Verified SPUC ravel blindness on seven shaped layouts; tally distinguishes ravel-equivalent witnesses.")