# S1 trial: an irregular power recording

[signal.mojo](signal.mojo) integrates a synthetic power-meter recording from
watts and seconds to joules. It transfers two `List[Float64]` buffers into
ordinary `mojj.Noun` vectors, borrows them for repeated calls, and returns a
Float64 scalar noun. The local `nonuniform_simpson` function adds the missing
nonuniform rule for this caller. It is not exported by Mojj and has no phrase,
Python binding, axis argument or public API change.

The seven timestamps are `0, 0.125, 0.5, 1.25, 2, 2.25, 3`; their powers are
`3, 4, 6, 5, 4, 8, 9`. Integrating the three quadratic panels gives
`85/36 + 15/2 + 161/18 = 677/36 J`, approximately `18.80555555555556 J`.
The first six readings instead give `3259/288 J`, approximately
`11.31597222222222 J`, using the final-interval correction.

## Coverage inspected first

The `S1` row of `origin/project-planning:plans/work-packages.md` explicitly
keeps nonuniform Simpson separate from the verified coordinate trapezoids.
The inspected planning revision is recorded in [result.json](result.json).

- [Uniform Simpson](../../../src/mojj/scipy_simpson.mojo) accepts `dx` and a
  signed axis, but no coordinate noun. Its [replay](../../scipy/simpson/replay.mojo)
  and [holdout](../../scipy/simpson/holdout.py) already test parity, shapes,
  exceptional values, and recovery for extreme uniform spacing.
- [Scientific sampled integration](../../../src/mojj/scientific.mojo),
  [noun trapezoids](../../../src/mojj/numpy_trapezoid.mojo) and
  [cumulative trapezoids](../../../src/mojj/scipy_cumulative_trapezoid.mojo)
  already support supplied coordinate order. Trapezoids accept repeated
  coordinates; that policy is not automatically suitable for quadratic panels.
  The [coordinate fixtures](../../numpy/trapezoid/coordinate_fixtures.mojo)
  already cover decreasing/repeated coordinates, small inputs and shapes.
- The installed pinned SciPy `integrate/_quadrature.py` was inspected for
  `_basic_simpson` and `simpson`. Its source digest is retained with the run.

The new coverage is a **1D uneven-coordinate quadratic rule and its caller**,
including the even-count tail, exact witnesses and an explicit rejection
contract. The implementation reuses existing noun validation and the uniform
kernel's compensated accumulator. It does not reuse the uniform integration
kernel or materialize coordinate differences/panels as new array storage.
The caller's ownership checks intentionally copy snapshots for testing.

## Local contract

| Input or condition | Trial behavior |
| --- | --- |
| Storage | Two well-formed, owned, rank-1 Float64 nouns of equal length; operands are borrowed and preserved. Result is an independent scalar Float64 noun with no vector buffer. |
| Empty | Reject, including two empty vectors. Check length mismatch before empty input. |
| One sample | Return positive zero, after validating both finite values. |
| Two samples | Trapezoid using the actual signed coordinate interval. |
| Odd count, at least three | Integrate each successive three-point interpolant across its two intervals. |
| Even count, at least four | Do the preceding full panels, then integrate the last three nodes' interpolant over just the last interval (SciPy's Cartwright correction). |
| Orientation | Accept strictly increasing or strictly decreasing coordinates in supplied order; never sort. |
| Repeated or nonmonotone coordinates | Reject anywhere, including the tail, equal signed zeros and coordinates collapsed by rounding a large offset. |
| Nonfinite values | Reject NaN and either infinity in either operand, even for a single sample. |
| Shape, dtype or storage mismatch | Reject scalars, higher rank, Int/Bool nouns, malformed storage/metadata, and missing/extra coordinates. |
| Numerical guards | Reject nonfinite spacings, ratios, weights, weighted terms or accumulated results; reject lost spacing ratios and a quadrature scale that rounds to zero. Other finite arithmetic, including underflow, rounds in Float64. |

These choices intentionally narrow SciPy's contract. In particular, SciPy can
return a value for repeated/nonmonotone coordinates or return zero for a lone
nonfinite sample. Its general shapes, dtype promotion and exceptional-value
propagation are not implemented here. Shared rejection cases such as length
mismatch are checked too; a rejected fixture is not necessarily a divergence.

For odd counts, reversing both vectors reverses the integral's sign, within
rounding. For even counts, reversal also changes the location of the corrected
interval and the panel grouping. The six-reading fixture reverses to
`-6059/576 J`, **not** `-3259/288 J`; both agree with SciPy. Quadratic signals
remain exact in rational arithmetic in either orientation. Uneven Simpson
does not generally integrate cubics exactly: the nodes `0, 1, 3` with samples
`x³` give `45/2`, whereas the analytic integral is `81/4`.

Dimensionless spacing ratios avoid SciPy's products and powers of tiny/huge
intervals. The numerical-limit fixtures are judged against exact quadrature
separately from SciPy parity. They include finite answers where SciPy 1.18.0
returns infinity or NaN.
This is bounded evidence, not a general numerical robustness claim. A finite
answer can still be rejected when an intermediate overflows: the samples
`[MAX, MAX/2, -MAX]` at `[0, 1, 3]` have exact answer `3*MAX/8`, but one weighted
term overflows. No scaling/recovery fallback is implemented. Underflow can
discard terms. A direct native probe with contraction disabled integrated a
constant `1e308` on `[0, 3*t, 9*t]`, where `t = 2^-1074`. It returned
`5.928787750094959e-15`. The exact integral rounds to
`4.446590812571219e-15`, so the accepted answer is one third too large.
The panel's scale rounds from `1.5*t` to `2*t` before multiplication.

## Reproduce

From the repository root, using Mojo 1.1.0 pinned in `pixi.toml`:

```sh
pixi run --frozen mojo run --fp-mode contract=off -I src \
  tests/trials/nonuniform-simpson/signal.mojo

uv run --offline --no-project --python 3.13 \
  --with numpy==2.5.5 --with scipy==1.18.0 \
  python tests/trials/nonuniform-simpson/check.py
```

The second command requires the already cached oracle environment; it makes no
dependency-file changes. [check.py](check.py) asserts both oracle versions,
builds temporary native runners in default mode and with
`--fp-mode contract=off`, runs the demo and native controls, and checks every
fixture. A subprocess or assertion failure fails the command. JSON stdout
contains counts, source digests, numerical comparisons and rejection results.
Each build/run has a 180-second timeout. Temporary runners are removed on exit.

The exact quadrature oracle expands generic Lagrange basis polynomials using
`fractions.Fraction` and integrates their coefficients. It shares the rule's
panel partition but not its spacing-weight formulas. Independently integrated
constant/linear/quadratic polynomials, a uniform odd cubic, and the hand panel
totals check that oracle's interpretation. Fractions represent the actual
binary64 inputs, including the scaled numerical cases.

For accepted fixtures, the absolute error budget is 32 binary64 spacings at
the exact sum of absolute weighted terms. The oracle computes the exponent in
rational arithmetic, even when cancellation puts the final answer in range
while that sum exceeds the largest finite Float64. The spacing has a floor
of one smallest subnormal. The 122 parity fixtures also compare against SciPy.
The constant-subnormal ordinate fixtures additionally require exact equality:
one returns three smallest subnormals, and the wide-grid case amplifies them
to `0x1.8p-53`. The numerical-limit fixtures report SciPy separately. The scale accounts for cancellation; it is a sampled
validation gate rather than an accuracy theorem over all accepted inputs.

See [verification.md](verification.md) for the captured results and skipped
checks. Confidence is high for the recorded fixtures and moderate that this
local borrowing convention suffices for another caller. A caller needing
repeated/nonmonotone coordinates, a different even-count rule, shaped lanes,
or recovery outside these numerical bounds would change that conclusion.
No performance, optimization, allocation-cost or broader SciPy compatibility
claim is made.
