# Checked deferred evaluation in Mojo

**Result.** The [proposed arithmetic](../../plans/symbolic-phrases.md) works
for the reference cases in pure Mojo 1.1.0. The native evaluator takes
ordinary integer coefficients, fully bound initial derivatives at zero
(newest first), and a rational point. It returns a reduced rational with a
positive denominator or raises an error at the first unrepresentable step.
No float conversion or Python runtime is used by the Mojo program.

## Replay

Use a Mojj checkout with its existing Pixi environment. Tested on macOS
arm64 with Mojj `a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e` and the
[reference experiment](../symbolic/families.py) from planning `cc06506`.
The trial imports only Mojo standard library testing helpers. The Python
driver runs Pixi with `--frozen --no-install` and reads native output in
memory. From the planning tree run

```sh
python3 -B research/native-families/compare.py "$MOJJ"
```

```text
Mojo 1.1.0 (8189361e)
Native edges passed. 9375 exact rows match ordinary integration and Horner.
2673 boundary rows match Fraction values or the expected error category.
```

[compare.py](compare.py) uses Python's arbitrary-precision fractions and
the sibling ordinary-power functions. It never calls the Python deferred
evaluator. Each row checks the four input coefficients, depth, point index
and both reduced output integers. The 625 vectors over −2 through 2 include
trailing zeros. The three successive constants are 3/2, −4 and 2/3, and
the five points are −2, −1/3, 0, 1/2 and 3. The 9,375 rows replay this
grid, without adding new polynomial cases to the earlier sweep.

The independent arithmetic grid covers 81 signed numerator/denominator
pairs and 1,296 ordered pairs each for addition and multiplication.
Numerators range over the two extreme values at each end of signed 64-bit
range and −2 through 2. Binary inputs use denominators 1, 2, MAX−1 and
MAX. Equivalent reduced fractions recur. Of 2,673 rows, 1,821 yield
values, 673 numerator overflow, 170 denominator overflow and 9 a zero
denominator. Check the numerator first if both reduced parts exceed range.

## Why the intermediate integers fit

[deferred.mojo](deferred.mojo) checks the host's `Int` range against
`Int64`. All internal calls construct fractions through `q` or
`_reduce`. Widen before taking magnitudes, including the most negative
integer. Divide out the common factor and normalize the sign before
narrowing. Multiplication cancels across the fractions. Addition divides
out the shared denominator factor before forming the sum. For normalized
inputs, each cross term has magnitude at most $2^{63}(2^{63}-1)$, so the
sum has magnitude strictly below $2^{127}$. A numerator product has
magnitude at most $2^{126}$. These bounds also keep the signed 128-bit
minimum away from the GCD's absolute value.

Evaluation visits at most 33 degrees with at most three successive
divisions per term. It checks depth 1 through 3 and total degree at most
32 before starting the loop. It uses the supplied vector length, so padded
zeros can consume the degree budget. The evaluator allocates no expanded
coefficient vector.

Native assertions also recover $C=2$ from velocity $2x$ and $p(3)=11$,
obtain $p(5)=27$, evaluate zero and a second integral of identity, integrate
$x^{21}$ at one and $x^{31}$ at four, and check invalid lengths, signs,
zero denominators, cancellation and both overflow categories. For
$m=2^{62}-1$, $p'=2mx-2m$ and $p(0)=-m$, Horner at 3 rejects $3m$
before reaching the representable final answer $2m$. The degree and depth
limits bound work. They cannot guarantee success.

## Remaining gates

This is arithmetic for a previously selected member. It has no parameter
allocation, sharing or context checks, partial bindings, differentiation,
general anchor solver, endpoint operation, phrase extraction, printing,
CLI or public API. The raw fieldwise constructor is internal by convention
and assumes valid inputs. A reusable implementation must enforce that
invariant and bound caller allocations. No production code, cross-platform
build, benchmark or full Mojj regression suite was exercised.
