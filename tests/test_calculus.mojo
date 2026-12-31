"""Point-free transforms, local coordinates and integral families."""
from std.testing import assert_equal, assert_raises, assert_true
import mojj as jj


def test_composition() raises:
    # The same query can be inspected and evaluated at more than one point.
    var g = jj.calculus("times gradient of (right collect square)")
    assert_equal(g.describe(), "[(x * x), x]")
    assert_equal(g.at([3.]).as_floats(), [9., 3.])
    assert_equal(g.at([-2.]).as_floats(), [4., -2.])
    var d = jj.calculus("(times of (right collect square)) derivative")
    assert_equal(d.at([3.]).as_float(), 27.)
    var before = jj.calculus("square derivative of sin")
    var after = jj.calculus("(square of sin) derivative")
    assert_equal(before.describe(), "(sin(x) + sin(x))")
    assert_equal(after.describe(), "((cos(x) * sin(x)) + (sin(x) * cos(x)))")
    var u = jj.calculus("symbolic u 2\nu partial 0 partial 1", 2)
    assert_equal(u.describe(), "D1(D0(u))(x, y)")
    with assert_raises(contains="unresolved symbolic"):
        _ = u.at([1., 2.])


def test_shapes() raises:
    var rows = jj.calculus("(times gradient) collect (plus gradient)", 2)
    var jac = jj.calculus("(times collect plus) jacobian", 2)
    assert_equal(rows.describe(), jac.describe())
    var value = rows.at([2., 3.])
    assert_equal(value.dims(), [2, 2])
    assert_equal(value.as_floats(), [3., 2., 1., 1.])
    var chain = jj.calculus("(left collect right) collect (plus collect times)", 2)
    assert_equal(chain.at([2., 3.]).dims(), [4])
    assert_equal(chain.at([2., 3.]).as_floats(), [2., 3., 5., 6.])
    var named = jj.calculus("pair is left collect right\npair collect pair", 2)
    assert_equal(named.at([2., 3.]).dims(), [2, 2])
    assert_equal(named.describe(), "[[x, y], [x, y]]")
    var p = jj.calculus("(times collect plus) partial 1", 2)
    assert_equal(p.at([2., 3.]).as_floats(), [2., 1.])
    assert_equal(jj.calculus("square hessian").at([1.]).dims(), [1, 1])


def test_families() raises:
    var poly = "((square of left) times right)"
    var restored = jj.calculus(poly + " integral 0 partial 0", 2)
    assert_equal(restored.at([2., 3.]).as_float(), 12.)
    var other = jj.calculus("times integral 0 partial 1", 2)
    assert_equal(other.describe(), "(((x * x) / 2) + C'(y))")
    var coeff = jj.calculus("symbolic f\n(f of right) integral 0 partial 0", 2)
    assert_equal(coeff.describe(), "f(y)")
    var shared = jj.calculus("F is times integral 0\nF collect F", 2)
    var fresh = jj.calculus("times integral 0 collect times integral 0", 2)
    assert_true("C2(y)" not in shared.describe())
    assert_true("C2(y)" in fresh.describe())
    var twice = jj.calculus("square integral integral")
    assert_true("C * x" in twice.describe() and "C2" in twice.describe())
    var back = jj.calculus("square integral integral derivative derivative")
    assert_equal(back.at([3.]).as_float(), 9.)


def test_errors() raises:
    with assert_raises(contains="polynomial"):
        _ = jj.calculus("sin integral")
    with assert_raises(contains="equal component shapes"):
        _ = jj.calculus("right collect (square gradient)")
    with assert_raises(contains="expected a scalar"):
        _ = jj.calculus("(left collect right) gradient", 2)
    with assert_raises(contains="three coordinates"):
        _ = jj.calculus("(left collect right) curl", 2)
    with assert_raises(contains="specify a coordinate"):
        _ = jj.calculus("times integral", 2)
    with assert_raises(contains="outside input"):
        _ = jj.calculus("2 bind gather", 2)
    with assert_raises(contains="duplicate"):
        _ = jj.calculus("symbolic f\nf is square\nf")
    with assert_raises(contains="expects 2"):
        _ = jj.calculus("symbolic f 2\nf")
    with assert_raises(contains="wrong number of coordinates"):
        _ = jj.calculus("square").at([1., 2.])
    with assert_raises(contains="1 to 16"):
        _ = jj.calculus("right", 17)


def main() raises:
    test_composition()
    test_shapes()
    test_families()
    test_errors()
