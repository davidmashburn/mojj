"""Registered reductions in ordinary phrases use the standalone typed kernels."""
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from mojj import Expr, Noun
from mojj._mapped_numpy_truth import _composed_truth_kind
from mojj._syntax import Kind, parse
from mojj.numpy_argextrema import numpy_argmax, numpy_argmin
from mojj.numpy_truth import _Truth


def truth_kind[source: StringLiteral, kind: Int]():
    comptime ast = Expr[source].ast
    comptime assert _composed_truth_kind(ast, ast.root).value() == kind


def no_truth_fusion[source: StringLiteral]():
    comptime ast = Expr[source].ast
    comptime assert ast.error == "", ast.error
    comptime assert not _composed_truth_kind(ast, ast.root)


def test_axis_registry() raises:
    var input = Noun(List[Int]([4, 1, 2, 4, 3, 2])).with_shape([2, 3])
    assert_equal(numpy_argmin(input, -1).int_values, [1, 2])
    assert_equal(numpy_argmax(input, 0).int_values, [0, 1, 0])
    var row_min = Expr["numpy.argmin axis _1"].monad(input)
    var col_max = Expr["numpy.argmax axis 0"].monad(input)
    assert_true(row_min.is_int() and col_max.is_int())
    assert_equal(row_min.dims(), [2])
    assert_equal(col_max.dims(), [3])
    assert_equal(row_min.int_values, [1, 2])
    assert_equal(col_max.int_values, [0, 1, 0])
    assert_equal(Expr["numpy.argmin"].monad(input).int_value, 1)
    assert_equal(Expr["numpy.argmax"].monad(input).int_value, 0)
    assert_equal(Expr["numpy.argmin axis _1"].describe(), "numpy.argmin axis _1")
    assert_equal(Expr["numpy.argmax axis 0"].describe(), "numpy.argmax axis 0")
    assert_equal(Expr["numpy.argmin"].describe(), "numpy.argmin")
    assert_equal(Expr["numpy.argmax of numpy.argmin axis _1"].monad(input).int_value, 1)
    assert_equal(Expr["numpy.argmin axis 0"].monad(Noun(17.)).int_value, 0)
    assert_equal(Expr["numpy.argmax axis _1"].monad(Noun(-11)).int_value, 0)
    var nan = bitcast[DType.float64](UInt64(0x7ff0000000000065))
    var nans = Noun(List[Float64]([4., nan, 1., nan]))
    assert_equal(Expr["numpy.argmin"].monad(nans).int_value, 1)
    assert_equal(Expr["numpy.argmax"].monad(nans).int_value, 1)
    with assert_raises(contains="one argument"):
        _ = Expr["numpy.argmax axis 0"].dyad(input, input)
    with assert_raises(contains="axis out of range"):
        _ = Expr["numpy.argmin axis 2"].monad(input)
    with assert_raises(contains="empty"):
        _ = Expr["numpy.argmin"].monad(Noun(List[Int]()))
    with assert_raises(contains="require a Float64 or Int64"):
        _ = Expr["numpy.argmax"].monad(Noun(True))
    assert_true(parse("numpy.argmin axis 1.5").error != "")
    assert_true(parse("numpy.argmax axis nope").error != "")
    comptime assert Kind.SCIENTIFIC_UNARY.code == 70 and Kind.NUMPY_MAX.code == 76
    var truth = Noun(List[Int]([0, 2, 0, 4, 0, 2])).with_shape([2, 3])
    var any_cols = Expr["numpy.any axis 0"].monad(truth)
    var all_rows = Expr["numpy.all axis _1"].monad(truth)
    var count_cols = Expr["numpy.count_nonzero axis 0"].monad(truth)
    assert_true(any_cols.is_bool() and all_rows.is_bool() and count_cols.is_int())
    assert_equal(any_cols.bool_values, [True, True, True])
    assert_equal(all_rows.bool_values, [False, False])
    assert_equal(count_cols.int_values, [1, 1, 1])
    assert_equal(Expr["numpy.count_nonzero"].monad(truth).int_value, 3)
    assert_true(Expr["numpy.all axis 0"].monad(Noun(True)).bool_value)
    assert_true(not Expr["numpy.any axis _1"].monad(Noun(False)).bool_value)
    assert_equal(Expr["numpy.argmax of numpy.count_nonzero axis 1"].monad(truth).int_value, 1)
    assert_equal(Expr["numpy.any axis _1"].describe(), "numpy.any axis _1")
    assert_equal(Expr["numpy.all"].describe(), "numpy.all")
    assert_equal(Expr["numpy.count_nonzero axis 0"].describe(), "numpy.count_nonzero axis 0")
    truth_kind["numpy.any axis 0 of numpy.isfinite", _Truth.ANY]()
    truth_kind["numpy.all axis 1 of numpy.isfinite", _Truth.ALL]()
    truth_kind["numpy.count_nonzero of numpy.isfinite", _Truth.COUNT]()
    no_truth_fusion["numpy.argmax of numpy.isfinite"]()
    no_truth_fusion["numpy.any atop numpy.isfinite"]()
    no_truth_fusion["numpy.any of square"]()
    no_truth_fusion["numpy.any"]()
    var classified = nans.with_shape([2, 2])
    assert_equal(Expr["numpy.any axis 0 of numpy.isfinite"].monad(classified).bool_values, [True, False])
    assert_equal(Expr["numpy.all axis 1 of numpy.isfinite"].monad(classified).bool_values, [False, False])
    assert_equal(Expr["numpy.count_nonzero of numpy.isfinite"].monad(classified).as_int(), 2)


def main() raises:
    test_axis_registry()
    print("registered reductions passed")
