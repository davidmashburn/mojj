# Multivariate calculus without naming the arguments

**Decision for the experiment, December 31, 2026.** Keep coordinates
positional in Poem. Give them familiar names when printing a formula.
Make the mathematical interpretation explicit through `mojj math` or
`jj.calculus`. This leaves a session free to use words such as `gradient`
as names and keeps sampled gradients and array autodiff separate.

The [implementation and usage guide](https://github.com/davidmashburn/mojj/blob/8117a8505cd8845b8f7447646e2720123acf79ea/docs/CALCULUS.md)
at `8117a85` on `feat/symbolic-calculus` build on the constructive primitive
basis at `3da25b3`. This remains a development branch experiment.
The [earlier plan](symbolic-phrases.md) still covers broad inspection,
exact polynomial families and Moxi output. Those have separate success
criteria.

## Three questions that should be easy to answer

**Which argument changes?** For `energy is (square of left) times right`,
the formula is x²y. At (2, 3), varying argument 0 gives 12 and varying
argument 1 gives 4. Both results fit in the gradient. Each gradient entry
has a gradient of its own.

```text
energy partial 0       12
energy gradient        [12, 4]
energy hessian         [[6, 4], [4, 0]]
energy gradient jacobian
                       [[6, 4], [4, 0]]
```

Use zero-based slots consistently. In three or more dimensions a name
such as `z is 2 bind gather` selects an input. Keep dimension explicit,
even when some coordinates do not occur in the formula. Inferring it from
the largest gather would lose zero derivatives and free arguments of C.

**Which outputs belong together?** Preserve the [checked collect
trial](../research/collect/README.md) for a chain of verbs. No list of
verbs, padding or implicit scalar extension is required. Adjacent
collections share their leading axis, regardless of parentheses. A
named vector or a computed gradient is one completed row. Check that
`(times collect plus) jacobian` and `times gradient collect plus gradient`
give the same rows. At (2, 3) those rows are [3, 2] and [1, 1].
A symmetric Hessian alone would hide a transposition bug.

Derive the divergence as the diagonal sum and the three-dimensional curl
as differences of cross partials. Check the vector field (xy, yz, zx)
at (2, 3, 5). The divergence is 10 and the curl is [−3, −5, −2].
Keep these as named operations over partials. They require no new
primitive numeric kernels.

**What remains unknown?** A misspelling must fail. An explicit declaration
supplies a name and arity. For the following query the chain rule gives
`f'(g(x)) * g'(x)`.

```text
symbolic f
symbolic g
(f of g) derivative
```

Use `symbolic u 2` for an unknown scalar function of two arguments.
`u partial 0 partial 1` prints `D1(D0(u))(x, y)`. Keep the order until a
smoothness assumption justifies identifying mixed partials. Substituting
(y, x) reverses which derivative belongs to each input slot.

## Why a partial integral needs a function

Integrate xy along x. A family of answers is x²y/2 + C(y). The derivative
along x recovers xy. The derivative along y gives x²/2 + C′(y). A numeric
constant would silently lose the second term. The same issue arises when
the integrand ignores y completely.

| Query | Required property |
| --- | --- |
| `times integral 0` | Keep C(y) and decline numeric evaluation. |
| `times integral 0 partial 0` | Evaluate to 6 at (2, 3) without assigning C. |
| `times integral 0 partial 1` | Show C′(y) and decline numeric evaluation. |
| `F is times integral 0` then `F collect F` | Both uses refer to one choice. |
| `times integral 0 collect times integral 0` | Two sites introduce independent choices. |
| `square integral integral` | Keep the linear term from the first C and add a new C. |

Model C as a formal call on all remaining slots in their original order.
Give each integral occurrence a stable identity within its definition and
arity. A single-coordinate integral leaves a call with no arguments.
Restrict integration to polynomials in the selected slot, allowing
coefficients independent of it. This admits x² sin(y) along x. Decline
the same expression along y. Keep Float64 evaluation separate from
claims of exact rational arithmetic.

## Implementation and review order

1. **Parse in an explicit mode.** Reuse the lexer and train reductions.
   Resolve local definitions before evaluation. Require one final verb,
   disallow accidental unknowns and reject invalid arities and axes.
2. **Transform in local coordinates.** Build a bounded scalar expression
   graph with shaped outputs. Differentiate the operand before substituting
   actual arguments. At x = 3, `times gradient of (right collect square)`
   gives [9, 3]. Differentiating the whole composition gives 27. Reserve
   local slots independently of the outer input count.
3. **Use the same graph twice.** Print ASCII or evaluate reachable terms
   at a point. An unresolved call only blocks a number when it contributes
   to the result. Guard shape, degree, graph size, depth and printed size.
4. **Check both entry points.** Run `pixi run test-calculus` in the
   development checkout. Compare derivatives against closed forms over
   negative, zero and fractional coordinates. Replay the commands in
   `docs/CALCULUS.md` and run the existing syntax, demo and package checks.
   Track the status of the larger repository suite separately.

The native checks and all 28 CLI cases passed at this revision, including
the named-vector boundary. The ten command transcripts matched. A separate
grid check covered the gradient and Hessian of sin(xy), both integral
round trips for (x + y)² − xy, a coefficient sin(y), Jacobian orientation,
a Jacobian partial and a change in arity. It used x in {−2, 0, ¼, 3}
and y in {−3, 0, ⅛, 2} with absolute and relative tolerance 10⁻¹².
These comparisons check selected examples. They do not establish a
general simplification or integration algorithm.

See the [next experiment](calculus-transforms.md) for bounded integrals,
Taylor polynomials, discrete calculus and one-sided limits.

## Before widening the language

* Give readers the two composition examples and the two collection
  groupings before showing results. Ask for shapes, values and which
  inputs are held fixed. If local coordinates or row boundaries surprise
  them, improve the display and retest before adding session syntax.
* Try a boundary **function** next. Given F(0, y) = sin(y), integrating
  xy along x selects x²y/2 + sin(y). A single point F(0, 2) cannot select
  C elsewhere. Check the boundary and differentiate back independently.
* Keep the [captured derivative experiment](../research/fundamental/README.md)
  separate from polynomial extraction. A wider rule needs the original
  operand and an explicit domain argument. Likewise, binding an unknown
  function needs a checked arity and definitions for its derivatives.
* Consider sharing more with the ordinary derivative evaluator only after
  comparing valence, error behavior and arithmetic order on their common
  subset. Leave general simplification, equation solving, exact coefficient
  arithmetic and rendering in Moxi outside this implementation.
