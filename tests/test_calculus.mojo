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


def test_bounded() raises:
    assert_equal(jj.calculus("square integrate 0 1").describe(), "(1 / 3)")
    assert_equal(jj.calculus("square integrate 1 0").describe(), "(-1 / 3)")
    assert_equal(jj.calculus("square integral integrate 0 1").describe(), "(C + (1 / 12))")
    var inner = "times integrate axis 0 from 0 to 2"
    assert_equal(jj.calculus(inner + " derivative").describe(), "2")
    assert_equal(jj.calculus(inner + " integrate 0 3").describe(), "9")
    assert_equal(jj.calculus(inner + " of square").at([3.]).as_float(), 18.)
    var kept = jj.calculus("symbolic f\n(f of right) integrate axis 0 from 0 to 2")
    assert_equal(kept.describe(), "(f(x) * 2)")
    var remove_middle = jj.calculus(
        "((0 bind gather) times (2 bind gather)) integrate axis 1 from 1 to 4", 2
    )
    assert_equal(remove_middle.at([2., 5.]).as_float(), 30.)
    with assert_raises(contains="polynomial"):
        _ = jj.calculus("sin integrate 0 1")
    with assert_raises(contains="outside input"):
        _ = jj.calculus("times integrate axis 2 from 0 to 1")


def test_taylor() raises:
    assert_equal(jj.calculus("sin taylor 7 integrate 0 1").describe(), "(3707 / 8064)")
    assert_equal(jj.calculus("sin taylor 0").describe(), "0")
    var linear = jj.calculus("times taylor 1 around 1 2", 2)
    var quadratic = jj.calculus("times taylor 2 around 1 2", 2)
    assert_equal(linear.at([3., 5.]).as_float(), 9.)
    assert_equal(quadratic.at([3., 5.]).as_float(), 15.)
    assert_equal(jj.calculus("sin taylor 3 derivative derivative derivative").describe(), "-1")
    with assert_raises(contains="center"):
        _ = jj.calculus("times taylor 1 around 2", 2)
    with assert_raises(contains="degree"):
        _ = jj.calculus("sin taylor 13")


def test_discrete() raises:
    var prefix = jj.calculus("square summation")
    var train = jj.calculus("sum of square of iota")
    assert_equal(prefix.describe(), train.describe())
    assert_equal(prefix.describe(), jj.calculus("sum of (square of iota)").describe())
    var total = 0
    for n in range(21):
        assert_true(abs(prefix.at([Float64(n)]).as_float() - Float64(total)) < 1e-10)
        total += n * n
    assert_equal(jj.calculus("square summation _3 1").describe(), "14")
    assert_equal(jj.calculus("square antidifference difference").describe(), "(x * x)")
    assert_equal(jj.calculus("square summation difference").describe(), "(x * x)")
    var unknown = jj.calculus("symbolic f\n(f plus square) difference").describe()
    assert_true("f((x + 1))" in unknown and "f(x)" in unknown)
    with assert_raises(contains="ordered"):
        _ = jj.calculus("square summation 3 2")
    with assert_raises(contains="polynomial"):
        _ = jj.calculus("sin summation")


def test_limits() raises:
    var q = "q is (1: minus cos) divide square\nq limit 0"
    assert_equal(jj.calculus(q).describe(), "(1 / 2)")
    assert_equal(jj.calculus("(square divide right) limit 0").describe(), "0")
    assert_equal(jj.calculus("(1: divide square) limit 0").describe(), "+infinity")
    assert_equal(jj.calculus("(minus divide square) limit 0 fromLeft").describe(), "+infinity")
    assert_equal(jj.calculus("(1: divide 0:) limit 0").describe(), "undetermined")
    assert_equal(jj.calculus("reciprocal limit _2").describe(), "(-1 / 2)")
    assert_equal(jj.calculus("(sin divide right) limit 0 derivative").describe(), "0")
    var high = "(1: divide (square of square of square of square)) limit 0"
    assert_equal(jj.calculus(high).describe(), "undetermined")
    var cubic = "((sin minus right) divide (square times right)) limit 0"
    assert_equal(jj.calculus(cubic).describe(), "(-1 / 6)")
    assert_equal(jj.calculus("p is reciprocal limit 0\np").describe(), "does not exist")
    with assert_raises(contains="finite value"):
        _ = jj.calculus("reciprocal limit 0").at([0.])
    with assert_raises(contains="finite limits"):
        _ = jj.calculus("reciprocal limit 0 derivative")


def main() raises:
    test_composition()
    test_shapes()
    test_families()
    test_errors()
    test_bounded()
    test_taylor()
    test_discrete()
    test_limits()
