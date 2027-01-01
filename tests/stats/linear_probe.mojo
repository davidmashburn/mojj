"""Check one generated linear fit against independent reference results."""

from std.collections import List
from std.testing import assert_equal, assert_true
from mojj import Noun
from mojj.linear_fit import LinearFit


def check(
    case_id: Int, observations: Int, terms: Int, design: List[Float64],
    response: List[Float64], rank: Int, expected: List[Float64],
    row: List[Float64], predicted: Float64, forbidden: List[Float64],
    tolerance: Float64,
) raises:
    var context = "linear fit case " + String(case_id)
    var labels = List[String]()
    for i in range(terms):
        labels.append(String(i))
    var fit = LinearFit(
        Noun(design).with_shape([terms, observations]), response, labels, tolerance=tolerance
    )
    assert_equal(fit.rank, rank, context)
    assert_equal(fit.residual_df, observations - rank, context)
    var fitted = fit.fitted()
    assert_equal(len(fitted), observations, context)
    for i in range(observations):
        assert_true(abs(fitted[i] - expected[i]) <= 1.0e-9, context)
    assert_true(fit.is_estimable(row), context)
    assert_true(abs(fit.predict(row) - predicted) <= 1.0e-9, context)
    if len(forbidden):
        assert_true(not fit.is_estimable(forbidden), context)
