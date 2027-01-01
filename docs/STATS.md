# Paired statistics

Run `bin/mojj run examples/stats/fit.mojj` from the repository root.
The script imports [stats.mojj](../examples/stats/stats.mojj) from its own
directory. Put each variable in a row and each observation in a column.

<pre data-mojj="mojj"><code><em>import</em> <em>stats</em>
<em>samples</em> <em>is</em> <em>1.0</em> <em>2.0</em> <em>3.0</em> <strong>laminate</strong> <em>3.0</em> <em>5.0</em> <em>7.0</em>
<em>stats.slope</em> <em>samples</em>
<em>stats.intercept</em> <em>samples</em>
<em>stats.fitted</em> <em>samples</em>
<em>stats.residuals</em> <em>samples</em></code></pre>

This fits y = 2x + 1, predicts (3, 5, 7) and leaves three zero residuals.
Population covariance divides the centered cross product by n and gives
4/3. Sample covariance divides by n − 1 and gives 2. The Pearson
correlation is 1 to floating-point precision.

## Read the fit

The [module](../examples/stats/stats.mojj) publishes each defining phrase.
Its two slopes differ in one step.

<pre data-mojj="mojj"><code><em>center</em> <em>is</em> <strong>identity</strong> <strong>minus</strong> <strong>mean</strong>
<em>centerRows</em> <em>is</em> <em>center</em> <ins>rank</ins> <em>1</em>
<em>cross</em> <em>is</em> <strong>head</strong> <strong>dot</strong> <strong>tail</strong>
<em>energy</em> <em>is</em> <strong>head</strong> <strong>dot</strong> <strong>head</strong>
<em>throughOrigin</em> <em>is</em> <em>cross</em> <strong>divide</strong> <em>energy</em>
<em>slope</em> <em>is</em> <em>throughOrigin</em> <ins>of</ins> <em>centerRows</em></code></pre>

Center each row once in the expression, then fit through the origin.
Writing the centered dot products separately as
`(dx dot dy) divide (dx dot dx)`, with `dx` and `dy` centering the head and
tail, gives the right slope. Substituting that definition into
`(mean of tail) minus (slope times (mean of head))` exceeds the 64-node
expression limit. Factoring out the row operation lets the imported
`intercept`, `fitted` and `residuals` verbs fit within the limit.
Each call computes its own answer. Predictions use the y mean plus
the slope times centered x. Apply `stats.slope rank 2` to a batch with
shape (batch, 2, observations).

For impact calibration use `stats.throughOrigin` on independent measured
closing and rebound speeds. Adding 0.1 to (0.5, 1.0, 1.5) changes the
through-origin slope for x = (1, 2, 3) to 7.6/14. With a free intercept
the slope stays 0.5 and the intercept becomes 0.1. See the
[impact demo](../examples/impacts.mojo) for the physical inputs.

For several predictors or an explicit intercept row, use a
[labeled linear fit](LINEAR_FIT.md). It reports rank and checks which
coefficients and predictions the observations actually determine.

## Checked inputs and streaming

The Poem module assumes validated finite Float64 data. Poem division
can return NaN or infinity, and head and tail alone cannot enforce a
two-row shape. Validate incoming samples in Mojo before using the raw
phrases. Use the checked operations directly when a failure must raise
an error.

```mojo
from mojj.stats import paired_moments, quantile, through_origin

var x: List[Float64] = [1.0, 2.0, 3.0]
var y: List[Float64] = [3.0, 6.0, 7.0]
var summary = paired_moments(x, y)
var fit = summary.fit()
print(fit.slope, fit.intercept)
print(fit.predict(2.0), fit.residual(2.0, 6.0))
print(summary.population_covariance(), summary.sample_covariance())
print(summary.correlation(), through_origin(x, y), quantile(y, 0.5))
```

`paired_moments` also accepts one Float64 noun of shape (2, n).
`paired_batch` accepts (batch, 2, n) and returns a summary per matrix.
The checked through-origin fit retains rounding remainders when adding
the cross products. With x = (1, 1, 1) and y = (2⁵⁴, 1, −2⁵⁴), it returns
1/3 even when the two large products cancel after adding the small one.
The raw Poem dot product can lose that observation.

All inputs must be nonempty with equal paired row lengths. Nonfinite
inputs, nonfinite arithmetic results and count overflow raise errors.

| Operation | Additional conditions |
| --- | --- |
| Population covariance | A singleton gives zero. |
| Sample covariance | At least two observations. |
| Free-intercept fit | At least two observations and positive centered x energy. Constant y gives slope zero. |
| Pearson correlation | Both rows must vary. |
| Through-origin fit | At least two observations and positive uncentered x energy. |
| Exact quantile | A finite probability in [0, 1]. Sort a copy and interpolate at zero-based (n − 1)p, also known as type 7. |

For streaming, start with `PairedMoments()`, call `add(x, y)` per
observation, and `merge(other)` only for disjoint sets. The empty state
is the merge identity. Each merge combines both centered sums of squares
and the centered cross product, including the difference between chunk
means weighted by n₁n₂/(n₁+n₂). Both means retain rounding remainders.
A failed update leaves the receiver unchanged. Fix the merge tree when
reproducibility matters. Float64 rounding can still depend on chunk order.

## Fixed draws

Pass a scalar Mojo function of two Float64 lists as a compile-time
parameter. The [native tests](../tests/test_stats.mojo) show a compiled
Poem verb as the statistic. For example, this evaluates four draws of size two.

```mojo
from mojj.stats import resample_paired

var estimates = resample_paired[through_origin](x, y, [[0, 0], [0, 1], [1, 0], [1, 1]])
```

Each row of an index matrix is one draw with replacement. Indices start at
zero and must be in range. Matrices must be rectangular and nonempty.

* `resample_paired` uses the same indices for both rows.
* `resample_independent` accepts separate matrices with the same number
  of draws. Group sizes and draw widths may differ.
* `resample_clusters` takes offsets and a matrix of cluster IDs.
  Offsets such as [0, 1, 3] partition three paired events into two
  contiguous runs. Selecting run 1 twice gives events (1, 2, 1, 2).
  The statistic sees each event, so longer runs contribute more events.

The mapper holds one gathered replicate at a time and returns one scalar
per draw. It stops at the first invalid index, degenerate fit or nonfinite
statistic and reports the zero-based replicate. No draws are silently
discarded. These APIs do not generate randomness or confidence intervals.

## Verification

Run `pixi run test-stats` and `pixi run test-linear-fit` for the native tests.
The slower `pixi run test-stats-poem` runs one CLI session,
rebinds the sample A/B/A and checks predictions and residuals against
exact rational arithmetic. With NumPy available it also checks
`numpy.cov` with explicit `ddof=0` and `ddof=1`.
