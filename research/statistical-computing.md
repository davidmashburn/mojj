# A statistics package built around verbs

Research snapshot, 1 January 2027 · [Proposed experiments](../plans/dynamics-and-statistics.md)

The most useful first abstraction is a statistic that can be applied to
a sample, a batch of samples or resampled observations. The user can read
the estimator and change it without rewriting the sampling procedure.
A second, independent capability is combining summaries when the original
observations are too large to keep.

## What to take from current practice

| Reference | Design consequence for Mojj |
| --- | --- |
| [Julia StatsBase](https://juliastats.org/StatsBase.jl/stable/) and [NumPy covariance](https://numpy.org/doc/stable/reference/generated/numpy.cov.html) | Start with ordinary arrays. State which axis holds observations and whether normalization is by n or n − 1. Frequency counts and analytic weights need different semantics. Defer weights until their meanings are explicit. |
| [SciPy 1.18](https://docs.scipy.org/doc/scipy/release/1.18.0-notes.html) extends lazy array and JIT support in statistics. | Preserve a statistic as an inspectable phrase. Test one sample and a batch against the same definition. Verify any compiled implementation against that definition before measuring speed. |
| [Apache Commons Statistics variance](https://commons.apache.org/proper/commons-statistics/commons-statistics-docs/apidocs/org/apache/commons/statistics/descriptive/Variance.html) uses different algorithms for online and batch data. [Pébay](https://www.sandia.gov/research/publications/details/formulas-for-robust-one-pass-parallel-computation-of-covariances-and-arbitr-2008-09-01/) derives pairwise moment updates. | Give the same quantity a batch reference and an independently tested streaming state. Never average partition variances to obtain a pooled variance. |
| [SciPy bootstrap](https://docs.scipy.org/doc/scipy/reference/generated/scipy.stats.bootstrap.html) and [permutation tests](https://docs.scipy.org/doc/scipy/reference/generated/scipy.stats.permutation_test.html) take a statistic and specify a resampling design. | Make the unit of resampling visible. A paired draw, a shuffle of pairings and a swap of labels answer different questions. Prototype with explicit index matrices before introducing randomness. |
| [R quantiles](https://stat.ethz.ch/R-manual/R-devel/library/stats/html/quantile.html) provides nine conventions. [Apache DataSketches KLL](https://datasketches.apache.org/docs/KLL/KLLSketch.html) trades memory for rank accuracy. | Name the interpolation rule for exact sample quantiles. Start with type 7, linear interpolation at zero-based index (n − 1)p. Make approximate streaming quantiles a separate operation with a rank-error contract. A small rank error can mean a large latency error in the tail. |
| [statsmodels OLS](https://www.statsmodels.org/stable/generated/statsmodels.regression.linear_model.OLS.fit.html) offers QR and pseudoinverse fits. | Start with one predictor. For multiple predictors use a rank-aware factorization and report deficient designs. This is the natural place to share dense linear algebra with the [geometric solver](constraint-solvers.md). |

## Which statistic measures bounce?

For an isolated normal impact let x be the positive closing speed just
before the solve and y the separating speed just after. Measure both at
the contact point including angular velocity. Exclude penetration bias,
resting contacts below the restitution cutoff and coupled impacts from
this calibration. Report excluded counts and reasons. Record material
pairs and analyze them separately.

**Event contract.** Key each impact by run, tick, substep, ordered pair
with generations, and contact feature. Include material IDs, surface
normal and anchors, velocities projected onto that normal before warm
starting and after the final physical impulse pass at the same geometry,
and the applicable bounce cutoff. Mark new impacts, enabled friction,
bias contamination and coupling in the solver while row membership is
known. Reject the whole run on log overflow. Retain rejection counts.

For this first calibration require a new frictionless single-point hit
above cutoff and no other active constraint on either movable participant
during the solve. A joint counts. An identically zero-bound tangent row
does not. Disjoint impacts in one tick or two disks hitting the same fixed
plane independently can qualify. Two points supporting one moving box do
not. Keep coupled events for gameplay and solver diagnostics.

The model y = e x fixes the intercept at zero. Here is a complete Poem
example run on [5b55227](https://github.com/davidmashburn/mojj/commit/5b55227).

```mojj
bounce is (head dot tail) divide (head dot head)
impacts is 1.0 2.0 3.0 laminate 0.5 1.0 1.5
bounce impacts
```

It returned `0.5`. Require a nonzero denominator. The
[centered slope](../plans/dynamics-and-statistics.md) fits a free intercept
instead. Add 0.1 to each rebound speed and the centered slope stays 0.5,
while the through-origin estimate becomes 7.6/14 ≈ 0.543. Report the fitted
intercept and residuals by speed to reveal a systematic offset. Fitting
synthetic data checks the arithmetic. For engine validation use independent
analytic cases and measured velocities, never the configured impulse target
as the observed rebound.

For a controlled sweep, show error by input speed. Repeating the same
deterministic scene does not provide independent physical observations.
For variation across independently sampled scenes, draw **whole runs**
with replacement and keep all paired events from each selected run.
Specify whether long runs get more weight through their event counts.
Compare two solvers on matched scenes by resampling paired run differences.
Keep fixed draws as test fixtures. Report degenerate samples explicitly
before attempting confidence intervals.

## R and statsmodels — what a fit must remember

[R model formulas](https://stat.ethz.ch/R-manual/R-devel/library/stats/html/formula.html)
describe terms. [model.matrix](https://stat.ethz.ch/R-manual/R-devel/library/stats/html/model.matrix.html)
expands them into numeric columns, keeping a map back to each term, including
factor contrasts and interactions. [lm](https://stat.ethz.ch/R-manual/R-devel/library/stats/html/lm.html)
fits an intercept by default. The [statsmodels formula interface](https://www.statsmodels.org/stable/examples/notebooks/generated/formulas.html)
also builds design matrices. Its [array OLS interface](https://www.statsmodels.org/stable/generated/statsmodels.regression.linear_model.OLS.html)
uses the supplied columns as given. A constant must be supplied explicitly.

### One sample, three designs

I ran R 4.6.0 via WebR 0.6.1 and statsmodels 0.15.0 with x = (1, 2, 3) and
y = (0.6, 1.1, 1.6). Both formula interfaces used the same three formulas.
I also checked the first two with statsmodels array OLS, first passing x
alone and then adding a constant. Results below are rounded.

| Formula | R coefficients in design order | statsmodels coefficients | Rank / columns |
| --- | --- | --- | --- |
| `y ~ 0 + x` | 0.542857 | 0.542857 | 1 / 1 |
| `y ~ x` | 0.1, 0.5 | 0.1, 0.5 | 2 / 2 |
| `y ~ x + I(2*x)` | 0.1, 0.5, NA | 0.1, 0.1, 0.2 with a singular-matrix warning | 2 / 3 |

The last two designs produce the same fitted observations. In the last
one the data determine only the combined slope b₁ + 2b₂ = 0.5. Infinite
pairs give the same answer. R marks a redundant coefficient and statsmodels
returns a minimum-norm solution in this run. Compare fitted values, rank,
residual degrees of freedom and estimable combinations across systems.
Requiring identical coefficient vectors would reject a valid solution.
See [R alias](https://stat.ethz.ch/R-manual/R-devel/library/stats/html/alias.html),
[predict.lm](https://stat.ethz.ch/R-manual/R-devel/library/stats/html/predict.lm.html)
and [statsmodels rank guidance](https://www.statsmodels.org/stable/pitfalls.html).

### The same two full-rank fits in Poem

I ran the following in `bin/mojj run -` at 5b55227. It returned 0.5428571428571429,
0.5 and 0.10000000000000009. The intercept calculation reuses the fitted slope.

```mojj
center is identity minus mean
dx is center of head
dy is center of tail
slope is (dx dot dy) divide (dx dot dx)
bounce is (head dot tail) divide (head dot head)
impacts is 1.0 2.0 3.0 laminate 0.6 1.1 1.6
estimate is slope impacts
xbar is mean head impacts
ybar is mean tail impacts
offset is ybar minus estimate times xbar
bounce impacts
estimate
offset
```

The single derived verb `offset is (mean of tail) minus (slope times (mean of head))`
exceeded the 64-node expression limit after expansion. Substituting the
saved noun `estimate` for `slope` in that verb also failed because the
operand must be literal there. The noun calculation above works and keeps
the estimated slope available for inspection. This is a concrete reason
to try a fit that can be queried several ways before expanding the
expression limit or introducing formula syntax.

### Implications for point-free Poem

* **Make the design inspectable.** Keep one predictor per row and one
  observation per column for Poem. Transpose once when comparing with
  the observations-by-terms matrices in R and statsmodels. A constant
  row requests an intercept. Show the resulting design and its labels.
  For a second material coded by indicator m, compare the rows (1, x, m,
  x·m), where the last row is elementwise multiplication. The interaction
  lets the rebound slope change by material. I verified that R's
  `model.matrix(~ x * m)` produced those columns for numeric x = (1, 2, 1, 2)
  and m = (0, 0, 1, 1). The interaction column was (0, 0, 1, 2).
* **Fit once, inspect many ways.** Retain the design description, term
  order, selected observations, rank, tolerance, residual degrees of
  freedom and factorization alongside estimates. Expose fitted values,
  residuals and predictions as separate operations. Flag non-unique
  coefficients explicitly. In the redundant example, a new predictor
  row (1, 4, 8) supports prediction, while (1, 4, 7) violates the training
  relation. I verified that R returned 2.1 and NA respectively with
  `rankdeficient="NA"` and a separate column z = 2x during training.
  Reject missing data initially. If
  omission is added, apply one common mask and preserve original row IDs.
* **Keep uncertainty separate.** [statsmodels robust covariance](https://www.statsmodels.org/stable/generated/statsmodels.regression.linear_model.RegressionResults.get_robustcov_results.html)
  and [cluster covariance](https://www.statsmodels.org/stable/generated/statsmodels.stats.sandwich_covariance.cov_cluster.html)
  let the same regression support different error assumptions. For repeated
  impacts within runs, compare run-clustered standard errors with a whole-run
  bootstrap once there are enough independent runs. The three-point example
  demonstrates model structure only.
* **A later extension.** [R glm](https://stat.ethz.ch/R-manual/R-devel/library/stats/html/glm.html)
  separates the response distribution and link from predictor terms.
  [statsmodels GLM](https://www.statsmodels.org/stable/generated/statsmodels.genmod.generalized_linear_model.GLM.html)
  separately exposes frequency weights, variance weights, offsets and
  exposure. A useful trial is a Poisson model of impact counts with log
  observation duration as an offset. Check it against both systems and
  check for overdispersion before relying on its uncertainty estimates.

## Implementation boundaries

1. **Batch.** Ship the [paired statistics example](../plans/dynamics-and-statistics.md)
   and exact quantiles. Use a variables-by-observations matrix, built with
   `laminate`. A batch adds a leading axis. Reject nonfinite or incompatible
   input in this first version. Verify endpoints, tied values and singleton
   quantiles, and compare covariance with explicit NumPy `ddof=0` and `ddof=1`.
2. **Online.** Extend the ideas in [Mojj's compensated population moments](https://github.com/davidmashburn/mojj/blob/5b55227/README.md#L251-L265)
   with a paired state (n, meanX, meanY, M2X, M2Y, Cxy). Cxy is the sum of
   centered cross products. For disjoint nonempty chunks A and B, let Δx
   and Δy be differences of their means, B minus A. Combine with
   `Cxy = CxyA + CxyB + Δx Δy nA nB / (nA + nB)`. Update each M2 similarly
   with the corresponding squared difference. Use an empty chunk as the
   merge identity. Check counts and finite intermediates before finalizing.
   Split unevenly, reverse chunks, add a large common offset and compare
   with a high-precision reference. Floating-point merge order matters.
   Use a fixed tree for reproducible runs and tolerances for other orders.
3. **Inference.** Apply a verb to gathered replicates in bounded batches.
   Verify paired, independent and clustered sampling on small enumerable
   cases. Add seeded draws only after the index semantics agree. Later
   consider robust fitting, distributions with stable tail probabilities
   and a tested interval method. Each needs its own accuracy checks.

There is no need for a new list syntax or an opaque statistics object for
the batch examples. A numerical accumulator earns a native implementation
through stability, checked errors and bounded memory.
