"""Exercise a candidate Poem conjunction against ordinary forks."""
from std.testing import assert_equal, assert_raises, assert_true
import mojj as jj
from mojj._syntax import parse
from mojj._session import Session, evaluate, display

comptime three = "right collect square collect increment"
comptime train = "(right laminate square) append increment"


def check[opt: Bool]() raises:
    var v = jj.jj([2, 3, 4])
    var m = jj.jj([1, 2, 3, 4, 5, 6]).with_shape([2, 3])
    var e = jj.Noun(List[Int]())
    var a = e.with_shape([2, 0])
    var b = e.with_shape([0, 3])
    var inputs: List[jj.Noun] = [jj.Noun(3), v.copy(), m.copy(), e.copy(), a.copy(), b.copy()]
    for index in range(len(inputs)):
        ref x = inputs[index]
        var r = jj.Expr[three, opt].monad(x)
        var baseline = jj.Expr[train, opt].monad(x)
        var dims: List[Int] = [3]
        dims.extend(x.dims())
        assert_equal(r.dims(), dims)
        assert_true(r.same_shape(baseline) and r.dtype == baseline.dtype)
        assert_equal(r.as_ints(), baseline.as_ints())

    var env = Session()
    var rows = evaluate["(" + three + ") 2 3 4", opt](env)
    assert_equal(rows.as_ints(), List[Int]([2, 3, 4, 4, 9, 16, 3, 4, 5]))
    comptime report = "(minimum insert) collect sum collect (maximum insert) collect (sum of square)"
    var stats = jj.Expr[report, opt].monad(m)
    assert_equal(stats.dims(), List[Int]([4, 3]))
    assert_equal(stats.as_ints(), List[Int]([1, 2, 3, 5, 7, 9, 4, 5, 6, 17, 29, 45]))
    var dyad = jj.Expr["plus collect minus", opt].dyad(v, jj.Noun(1))
    assert_equal(dyad.as_ints(), List[Int]([3, 4, 5, 1, 2, 3]))
    var cells = jj.Expr["(right collect square) rank 0", opt].monad(v)
    assert_equal(cells.dims(), List[Int]([3, 2]))
    assert_equal(cells.as_ints(), List[Int]([2, 4, 3, 9, 4, 16]))

    var flat = jj.Expr[three + " collect double", opt].monad(v)
    var nested = jj.Expr["(right collect square) collect (increment collect double)", opt].monad(v)
    assert_equal(flat.dims(), List[Int]([4, 3]))
    assert_equal(nested.dims(), flat.dims())
    assert_equal(flat.as_ints(), nested.as_ints())
    var lhs = jj.Expr["(right collect square) collect increment", opt].monad(v)
    var rhs = jj.Expr["right collect (square collect increment)", opt].monad(v)
    assert_equal(lhs.describe(), rows.describe())
    assert_equal(rhs.describe(), rows.describe())
    comptime custom = "modifier report f is right collect f\n(square collect increment) report"
    assert_equal(jj.Expr[custom, opt].monad(v).describe(), rows.describe())
    with assert_raises(contains="collect arm 2: expected rank 2, got 1"):
        _ = jj.Expr["((right collect square) rank 0) collect increment", opt].monad(v)
    with assert_raises(contains="collect arm 3: axis 0 expected 3, got 2"):
        _ = jj.Expr["right collect (square collect behead)", opt].monad(v)
    with assert_raises(contains="collect arm 2: axis 0 expected 3, got 2"):
        _ = jj.Expr["right collect behead", opt].monad(v)
    with assert_raises(contains="collect arm 3: axis 0 expected 3, got 2"):
        _ = jj.Expr["right collect square collect behead", opt].monad(v)
    with assert_raises(contains="collect arm 2: expected rank 0, got 1"):
        _ = jj.Expr["head collect right", opt].monad(v)
    with assert_raises(contains="collect arm 2: axis 0 expected 2, got 0"):
        _ = jj.Expr["left collect right", opt].dyad(a, e.with_shape([0, 2]))
    with assert_raises(contains="collect arm 3: expected Int, got Float64"):
        _ = jj.Expr["right collect square collect (plus bind 0.5)", opt].monad(v)
    with assert_raises(contains="collect arm 2: expected Int, got Float64"):
        _ = jj.Expr["left collect right", opt].dyad(jj.Noun(9007199254740993), jj.Noun(0.5))
    with assert_raises(contains="collect arm 2: axis 1 expected 3, got 2"):
        _ = jj.Expr["left collect right", opt].dyad(b, e.with_shape([0, 2]))
    var bools = jj.Expr["left collect right", opt].dyad(jj.Noun(True), jj.Noun(False))
    assert_true(bools.is_bool())
    assert_equal(bools.as_bools(), List[Bool]([True, False]))
    var floats = jj.Expr[three, opt].monad(jj.Noun(0.5))
    assert_equal(floats.as_floats(), List[Float64]([0.5, 0.25, 1.5]))
    display(rows)
    display(stats)
    print("PASS optimize =", opt)


def capacity() raises:
    # Record the cost of rebuilding the right subtree in this prototype.
    var flat: String = "right"
    var grouped: String = "right"
    for count in range(2, 18):
        flat += " collect right"
        grouped = "right collect (" + grouped + ")"
        var a = parse("(" + flat + ") 3", True)
        var b = parse("(" + grouped + ") 3", True)
        assert_equal(a.error == "", count <= 16)
        assert_equal(b.error == "", count <= 7)
        if count == 8:
            assert_true("exceeds 64 AST nodes" in b.error)
        if count == 17:
            assert_true("exceeds 16 levels" in a.error)
    print("PASS parse limits for repeated right (16 flat, 7 right-nested)")


def main() raises:
    capacity()
    assert_true("collect requires two verbs" in parse("3 collect square", True).error)
    assert_true("collect requires two verbs" in parse("right collect 1", True).error)
    check[False]()
    check[True]()
