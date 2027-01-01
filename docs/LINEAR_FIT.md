# Fit a labeled design once

Use `mojj.linear_fit.LinearFit` for a small, dense least-squares problem.
Each row in the design is a term and each column is one observation.
List the labels and new predictor values in the original term order.
A row of ones requests an intercept. Labels alone never add terms.

```mojo
from std.collections import List
import mojj as jj
from mojj.linear_fit import LinearFit

def main() raises:
    var values: List[Float64] = [
        1., 1., 1.,
        1., 2., 3.,
        2., 4., 6.,
    ]
    var design = jj.Noun(values).with_shape([3, 3])
    var fit = LinearFit(design, [0.6, 1.1, 1.6], ["constant", "x", "twice_x"])
    print(fit.labels(), fit.rank, fit.residual_df)
    print(fit.fitted(), fit.residuals())
    print(fit.predict([1., 4., 8.]))
    print(fit.is_estimable([1., 4., 7.]))
```

The last term is twice x. The observations determine the intercept and
the combined slope b₁ + 2b₂. They cannot tell how to split that slope
between the two variable terms. For this sample, the designs give the
following results.

| Term rows | Rank | Residual degrees of freedom | Identified estimates |
| --- | --- | --- | --- |
| x | 1 | 2 | Through-origin slope 7.6/14 |
| 1, x | 2 | 1 | Intercept 0.1 and slope 0.5 |
| 1, x, 2x | 2 | 1 | Intercept 0.1 and combined slope 0.5 |

The third design supports a prediction of 2.1 at (1, 4, 8).
At (1, 4, 7), different splits of the same slope give different answers.
`is_estimable` returns false there and `predict` raises an error.
Use `predict([0., 1., 2.])` to evaluate the combined slope directly.

## Coefficients and aliases

`coefficient(i)` checks whether term i has a unique coefficient.
For the third design it returns 0.1 at index 0 and raises at indices 1
and 2, even though the pivoted solve uses term 2. In these examples term
indices start at zero.

`pivots()` returns the permutation of the term indices. The first
`rank` entries select an independent basis. The remaining entries name
the omitted terms. `basic_coefficients()` returns one solution in the
original order with omitted terms set to zero. Here the pivot order is
(2, 0, 1), giving (0.1, 0, 0.25). A minimum-norm solve gives
(0.1, 0.1, 0.2). Both predict the same training responses.

When comparing other software, transpose the design once to obtain an
observations-by-terms matrix. Compare rank, fitted values, residuals and
estimable contrasts. A particular coefficient vector depends on the
solver when the terms are linearly dependent.

## Numerical contract

The constructor copies the design, labels and response in the given
order. `design()` and `labels()` return copies. No observations are
dropped. The input must be a nonempty Float64 matrix, with one distinct
nonempty label per term and one finite Float64 response per observation.
Missing or nonfinite values, nonfinite intermediates and incompatible
dimensions raise errors.

The solver applies column-pivoted QR to the transposed design. It
recomputes trailing column norms at each step and rotates the response
alongside each pivot using the same Givens rotations as the constraint
solver. The fit retains the triangular factor, transformed response,
permutation and rank. The rank cutoff is `tolerance` times the largest
initial column norm. The default relative tolerance is 1e−12 and must
lie strictly between zero and one. Changing units or tolerance can
change the numerical rank. Residual degrees of freedom are the
observation count minus rank.

For a proposed row in pivot order (a, b), solve R₁₁ᵀu = a using the
independent block. Each omitted component bⱼ must agree with u dotted
with its column of R₁₂ within the relative tolerance scaled by the
larger of |bⱼ| and ‖u‖₂ ‖R₁₂[:,j]‖₂. This is a numerical row-space check.
It does not enforce a formula, indicator coding or physical bounds.
The caller supplies all interaction terms in each new row.

`fitted()` returns training predictions and `residuals()` returns
observed minus fitted values. Neither refactors the design. For
centered single-predictor fits and streaming data, see
[paired statistics](STATS.md).

Run `pixi run mojo run --fp-mode contract=off -I src tests/test_linear_fit.mojo`
to check all three designs, a material interaction, several dependencies
in a wide design, zero rank, tolerance changes and invalid inputs.

An optional [differential test](../tests/stats/compare_linear_fit.py)
checks 66 seeded designs against NumPy and SciPy. It compares rank,
training predictions and supported contrasts, then tests a direction
outside the fitted row space whenever one exists.

```sh
uv run --no-project --with numpy --with scipy python tests/stats/compare_linear_fit.py
```
