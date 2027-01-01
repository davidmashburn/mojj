# Bounds, local expansions and discrete calculus

Extend the [multivariate experiment](multivariate-calculus.md) in
`mojj math` and `jj.calculus`. Keep a derived expression usable as a verb.
Use existing numeric strands for pairs of bounds. Leave ordinary array
reduction, sampled integration and the session vocabulary alone.

## What to build and how to check it

1. **Checked coefficients.** Keep ratios of integers reduced with a positive
   denominator. Fail on overflow or zero denominator. Retain Float64 for
   point evaluation. Never infer exact cancellation from a tolerance.
2. **Definite integration.** For a polynomial in one slot, multiply each
   coefficient of degree j by (b^(j+1) − a^(j+1))/(j+1). The new C cancels
   because the same primitive is used twice. Existing free coefficients
   can survive. Verify zero width, reversed bounds and two integrations.
3. **Taylor polynomials.** Start with the finite sum of derivatives at a
   center divided by factorials, times powers of the displacement. Return
   a polynomial that can be differentiated or integrated. Keep derivatives
   of declared functions formal. Test the first omitted term separately
   from rounding error. For several coordinates use total degree, including
   mixed terms. A finite truncation makes no convergence claim.
4. **Discrete calculus.** Define the unit forward difference as f(x+1)−f(x).
   Solve for a polynomial antidifference by descending degree, since the
   difference of x^(k+1) starts with (k+1)x^k. On the integer lattice all
   solutions differ by C. Choose the zero-at-zero solution for prefix sums.
   Compare against direct enumeration and difference back to the summand.
5. **Local limits.** At a finite point, first handle continuous expressions.
   For a quotient of analytic expressions, find the first nonzero local
   coefficient of the denominator and compare orders. A pole's parity and
   sign determine its one-sided limits. Return undetermined when the
   available coefficients or assumptions cannot decide. A two-sided
   disagreement proves nonexistence. Never evaluate a hole as an ordinary
   point or infer a limit from a finite sample.

| Proposed query | Acceptance case |
| --- | --- |
| `square integrate 0 3` | 9 |
| `times integrate axis 0 from 0 to 2` | A unary verb 2x after renumbering the surviving slot |
| `sin taylor 5` | x − x³/6 + x⁵/120 |
| `square taylor 1 around 2` | 4 + 4(x − 2) |
| `sin taylor 7 integrate 0 1` | The rational integral of the truncated polynomial |
| `square difference` | 2x + 1 |
| `square antidifference difference` | x² without choosing C |
| `square summation 0 4` | 14, summing indices 0 through 3 |
| `square summation` | n(n−1)(2n−1)/6 at nonnegative integer n |
| `(sin divide right) limit 0` | 1 |
| `reciprocal limit 0 fromRight` | Positive infinity |
| `reciprocal limit 0` | Does not exist |
| `symbolic f` then `f limit 0` | Undetermined without continuity information |

The dimension describes the resulting verb. An explicit integration axis
adds one input slot to the operand and removes it again before composition.
A fully bounded scalar query can be used as a constant verb. Use half-open
integer sums to agree with `sum of square of iota` on nonnegative counts.
A polynomial prefix formula extends to real inputs algebraically. Only
nonnegative integer counts denote ordinary prefix sums.

## Further research

Keep infinite series distinct from Taylor polynomials. A formal series
needs a truncation protocol and operations on coefficients. Evaluating
its infinite sum also needs a convergence argument. Try the geometric
series inside, on and outside its unit circle before generalizing.
Investigate Newton series on falling factorials as the discrete analogue.
Delay improper integrals, unrestricted variable denominators, general
multivariate limits and symbolic assumptions until their domain rules
can distinguish undefined values, divergence and insufficient information.
