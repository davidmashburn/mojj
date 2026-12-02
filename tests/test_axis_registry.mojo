"""Registered reductions in ordinary phrases use the standalone typed kernels."""
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from mojj import Expr, Noun
from mojj._syntax import Kind, parse
from mojj.numpy_argextrema import numpy_argmax, numpy_argmin


def test_axis_registry() raises:
    var input = Noun(List[Int]([4, 1, 2, 4, 3, 2])).with_shape([2, 3])
    assert_equal(numpy_argmin(input, -1).int_values, [1, 2])
    assert_equal(numpy_argmax(input, 0).int_values, [0, 1, 0])
    var row_min = Expr["numpy_argmin axis _1"].monad(input)
    var col_max = Expr["numpy_argmax axis 0"].monad(input)
    assert_true(row_min.is_int() and col_max.is_int())
    assert_equal(row_min.dims(), [2])
    assert_equal(col_max.dims(), [3])
    assert_equal(row_min.int_values, [1, 2])
    assert_equal(col_max.int_values, [0, 1, 0])
    assert_equal(Expr["numpy_argmin"].monad(input).int_value, 1)
    assert_equal(Expr["numpy_argmax"].monad(input).int_value, 0)
    assert_equal(Expr["numpy_argmin axis _1"].describe(), "numpy_argmin axis _1")
    assert_equal(Expr["numpy_argmax axis 0"].describe(), "numpy_argmax axis 0")
    assert_equal(Expr["numpy_argmin"].describe(), "numpy_argmin")
    assert_equal(Expr["numpy_argmax of numpy_argmin axis _1"].monad(input).int_value, 1)
    assert_equal(Expr["numpy_argmin axis 0"].monad(Noun(17.)).int_value, 0)
    assert_equal(Expr["numpy_argmax axis _1"].monad(Noun(-11)).int_value, 0)
    var nan = bitcast[DType.float64](UInt64(0x7ff0000000000065))
    var nans = Noun(List[Float64]([4., nan, 1., nan]))
    assert_equal(Expr["numpy_argmin"].monad(nans).int_value, 1)
    assert_equal(Expr["numpy_argmax"].monad(nans).int_value, 1)
    with assert_raises(contains="one argument"):
        _ = Expr["numpy_argmax axis 0"].dyad(input, input)
    with assert_raises(contains="axis out of range"):
        _ = Expr["numpy_argmin axis 2"].monad(input)
    with assert_raises(contains="empty"):
        _ = Expr["numpy_argmin"].monad(Noun(List[Int]()))
    with assert_raises(contains="require a Float64 or Int64"):
        _ = Expr["numpy_argmax"].monad(Noun(True))
    assert_true(parse("numpy_argmin axis 1.5").error != "")
    assert_true(parse("numpy_argmax axis nope").error != "")
    comptime assert Kind.SCIENTIFIC_UNARY.code == 70 and Kind.NUMPY_MAX.code == 76
    var truth = Noun(List[Int]([0, 2, 0, 4, 0, 2])).with_shape([2, 3])
    var any_cols = Expr["numpy_any axis 0"].monad(truth)
    var all_rows = Expr["numpy_all axis _1"].monad(truth)
    var count_cols = Expr["numpy_count_nonzero axis 0"].monad(truth)
    assert_true(any_cols.is_bool() and all_rows.is_bool() and count_cols.is_int())
    assert_equal(any_cols.bool_values, [True, True, True])
    assert_equal(all_rows.bool_values, [False, False])
    assert_equal(count_cols.int_values, [1, 1, 1])
    assert_equal(Expr["numpy_count_nonzero"].monad(truth).int_value, 3)
    assert_true(Expr["numpy_all axis 0"].monad(Noun(True)).bool_value)
    assert_true(not Expr["numpy_any axis _1"].monad(Noun(False)).bool_value)
    assert_equal(Expr["numpy_argmax of numpy_count_nonzero axis 1"].monad(truth).int_value, 1)
    assert_equal(Expr["numpy_any axis _1"].describe(), "numpy_any axis _1")
    assert_equal(Expr["numpy_all"].describe(), "numpy_all")
    assert_equal(Expr["numpy_count_nonzero axis 0"].describe(), "numpy_count_nonzero axis 0")


def main() raises:
    test_axis_registry()
    print("registered reductions passed")
