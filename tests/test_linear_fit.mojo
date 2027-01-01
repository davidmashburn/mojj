from std.collections import List
from std.math import nan, inf
from std.testing import assert_equal, assert_raises, assert_true
import mojj as jj
from mojj.linear_fit import LinearFit


def matrix(values: List[Float64], terms: Int, observations: Int) raises -> jj.Noun:
    return jj.Noun(values).with_shape([terms, observations])


def close(actual: Float64, expected: Float64) raises:
    assert_true(abs(actual - expected) <= 1.0e-12 * max(1.0, abs(expected)))


def check_vector(actual: List[Float64], expected: List[Float64]) raises:
    assert_equal(len(actual), len(expected))
    for i in range(len(actual)):
        close(actual[i], expected[i])


def test_three_designs() raises:
    var y: List[Float64] = [0.6, 1.1, 1.6]
    var origin = LinearFit(matrix([1., 2., 3.], 1, 3), y, ["x"])
    assert_equal(origin.rank, 1)
    assert_equal(origin.residual_df, 2)
    close(origin.coefficient(0), 7.6 / 14.0)
    close(origin.predict([4.0]), 4.0 * 7.6 / 14.0)
    check_vector(origin.residuals(), [4.0 / 70.0, 1.0 / 70.0, -2.0 / 70.0])

    var design = matrix([1., 1., 1., 1., 2., 3.], 2, 3)
    var fit = LinearFit(design, y, ["constant", "x"])
    assert_equal(fit.rank, 2)
    assert_equal(fit.residual_df, 1)
    check_vector(fit.basic_coefficients(), [0.1, 0.5])
    check_vector(fit.fitted(), y)
    check_vector(fit.residuals(), [0., 0., 0.])
    close(fit.predict([1., 4.]), 2.1)

    var labels: List[String] = ["constant", "x", "twice_x"]
    var redundant = matrix([1., 1., 1., 1., 2., 3., 2., 4., 6.], 3, 3)
    var alias = LinearFit(redundant, y, labels)
    assert_equal(alias.rank, 2)
    assert_equal(alias.residual_df, 1)
    assert_equal(alias.pivots(), List[Int]([2, 0, 1]))
    check_vector(alias.basic_coefficients(), [0.1, 0.0, 0.25])
    close(alias.coefficient(0), 0.1)
    # Neither slope coefficient is individually determined, including the
    # one selected by pivoting. Only their weighted sum can be compared.
    for term in range(1, 3):
        with assert_raises(contains="not estimable"):
            _ = alias.coefficient(term)
    close(alias.predict([0., 1., 2.]), 0.5)
    close(alias.predict([1., 4., 8.]), 2.1)
    assert_true(not alias.is_estimable([1., 4., 7.]))
    with assert_raises(contains="not estimable"):
        _ = alias.predict([1., 4., 7.])
    check_vector(alias.fitted(), fit.fitted())
    check_vector(alias.residuals(), fit.residuals())
    # Changes to user storage after the fit must not change any result.
    redundant.float_values[0] = -1.
    y[0] = 45.
    labels[0] = "changed"
    assert_equal(alias.labels()[0], "constant")
    close(alias.design().float_values[0], 1.)
    close(alias.predict([1., 4., 8.]), 2.1)
    check_vector(alias.residuals(), [0., 0., 0.])


def test_interaction() raises:
    var design = matrix([
        1., 1., 1., 1., 1., 1.,
        1., 2., 3., 1., 2., 3.,
        0., 0., 0., 1., 1., 1.,
        0., 0., 0., 1., 2., 3.,
    ], 4, 6)
    var fit = LinearFit(
        design, [2., 5., 7., 2., 4., 9.],
        ["constant", "speed", "material", "speed * material"]
    )
    assert_equal(fit.rank, 4)
    assert_equal(fit.residual_df, 2)
    check_vector(fit.basic_coefficients(), [-1. / 3., 2.5, -5. / 3., 1.])
    check_vector(fit.residuals(), [-1. / 6., 1. / 3., -1. / 6., 0.5, -1., 0.5])
    close(fit.predict([1., 4., 0., 0.]), 29. / 3.)
    close(fit.predict([1., 4., 1., 4.]), 12.)


def test_rank() raises:
    var wide = LinearFit(
        matrix([1., 1., 1., 2., 2., 4., 3., 6.], 4, 2),
        [3., 5.], ["one", "x", "twice", "thrice"]
    )
    assert_equal(wide.rank, 2)
    assert_equal(wide.residual_df, 0)
    close(wide.predict([1., 4., 8., 12.]), 9.)
    assert_true(not wide.is_estimable([1., 4., 8., 11.]))
    assert_true(not wide.is_estimable([1., 4., 7., 12.]))
    var zero = LinearFit(matrix([0., 0.], 1, 2), [1., 2.], ["zero"])
    assert_equal(zero.rank, 0)
    assert_equal(zero.residual_df, 2)
    check_vector(zero.residuals(), [1., 2.])
    close(zero.predict([0.]), 0.)
    assert_true(not zero.is_estimable([1.]))
    var almost = matrix([1., 0., 0., 1.0e-9], 2, 2)
    var loose = LinearFit(almost, [1., 2.], ["a", "b"], tolerance=1.0e-8)
    var tight = LinearFit(almost, [1., 2.], ["a", "b"], tolerance=1.0e-10)
    assert_equal(loose.rank, 1)
    assert_equal(tight.rank, 2)
    close(tight.coefficient(1), 2.0e9)


def test_invalid() raises:
    var design = matrix([1., 1., 1., 2.], 2, 2)
    var y: List[Float64] = [1., 2.]
    var labels: List[String] = ["constant", "x"]
    with assert_raises(contains="nonempty"):
        _ = LinearFit(jj.Noun(y), y, labels)
    with assert_raises(contains="nonempty"):
        _ = LinearFit(matrix([], 2, 0), [], labels)
    with assert_raises(contains="Float64"):
        _ = LinearFit(jj.Noun(List[Int]([1, 2])).with_shape([1, 2]), y, ["x"])
    with assert_raises(contains="one label"):
        _ = LinearFit(design, y, ["x"])
    with assert_raises(contains="one response"):
        _ = LinearFit(design, [1.], labels)
    with assert_raises(contains="duplicate"):
        _ = LinearFit(design, y, ["x", "x"])
    with assert_raises(contains="nonempty"):
        _ = LinearFit(design, y, ["", "x"])
    with assert_raises(contains="tolerance"):
        _ = LinearFit(design, y, labels, tolerance=nan[DType.float64]())
    with assert_raises(contains="finite"):
        _ = LinearFit(design, [nan[DType.float64](), 1.], labels)
    var fit = LinearFit(design, y, labels)
    with assert_raises(contains="one entry"):
        _ = fit.predict([1.])
    with assert_raises(contains="finite"):
        _ = fit.predict([1., inf[DType.float64]()])
    with assert_raises(contains="index"):
        _ = fit.coefficient(2)
    design.float_values[0] = inf[DType.float64]()
    with assert_raises(contains="finite"):
        _ = LinearFit(design, y, labels)
    with assert_raises(contains="finite"):
        _ = LinearFit(matrix([1.7e308, 1.7e308], 1, 2), y, ["x"])


def main() raises:
    test_three_designs()
    test_interaction()
    test_rank()
    test_invalid()
    print("PASS linear fit, pivoted rank and estimability")
