# Let a point-free phrase show its mathematics

**Proposed December 30, 2026.** Start with a read-only math view and a
separate exact polynomial trial. Together they should let a reader inspect
velocity, see every possible position and choose one by specifying a point.
Keep the grammar unchanged until that workflow works on the existing parser.

The [design note](../ideas/symbolic-phrases.md) motivates the work.
[Experiments and reproduction](../research/symbolic/README.md) cover the
actual Mojj and Moxi parsers, array operations and three coefficient models.
The implementation baseline is [feat/constructive-primitive-basis at
48e4c5b](https://github.com/davidmashburn/mojj/tree/48e4c5bee74653c93ee7fb8b40507f317782d127),
with no uncommitted dependencies. The trials ran outside that tree. Start
implementation on a development branch containing that work. Keep this
planning history separate.

## The acceptance example

A reader defines `velocity is double`. The following is a proposed
inspection transcript. These commands do not exist yet.

```text
:explain --math velocity
v(t) = 2*t

:explain --integral velocity
p(t) = t^2 + C
```

Use the saved verb name and a default variable such as `x` in the first
implementation. The labels above illustrate the physical reading. The
printer must never introduce a session binding. An exact API should then
let the caller specify $p(3)=11$, recover $C=2$ and evaluate $p(5)=27$.
The displacement from 3 to 5 is 16 for every choice of C.

The first trial can use `identity plus identity` if the extractor cannot
read `double`. Require parity for both spellings before exposing this
example. Keep numerical quadrature, array gradients, normal Float64
evaluation and the current scalar derivative unchanged.

## 1. Inspect the authored phrase

**Deliverable:** a native `explain --math` experiment in the CLI, then
support the same flag in the prompt. Start at
[bin/explain.mojo](https://github.com/davidmashburn/mojj/blob/48e4c5bee74653c93ee7fb8b40507f317782d127/bin/explain.mojo)
and the parser's trace. Reuse the prompt's existing definition expansion.
Use a small typed display tree with explicit grouping, function calls,
powers, arithmetic and derivative application. Render ASCII first.
Derive precedence from the tree. Never parse the output of `describe()`.

* Bind one implicit argument at the root of a monadic scalar verb.
  In a fork, pass that same argument to both branches. In a composition,
  pass the inner result to the outer verb. Begin with identity, literal
  bonds, square, double, addition, subtraction, multiplication and sine.
* Preserve the original operand and source span of each derivative in
  trace data before expansion. If a saved definition has already expanded,
  label the view accordingly. Never reconstruct the user's spelling by
  guessing from the generated tree.
* Keep unsupported verbs visible as calls where the valence is known.
  Give a source-located diagnostic for an ambiguous use. Bound display
  expansion independently of parser node count because shared subtrees can
  be printed repeatedly.

**Gate.** Add golden cases for the two native probe phrases and all three
[derivative groupings](../ideas/symbolic-phrases.md#mathematical-output-is-useful-even-without-simplification).
Check subtraction order, both noun bonds, unknown names, repeated shared
subtrees at the limit, and inspecting a saved verb after rebinding its
dependencies. Existing explain JSON, session state and evaluation must
stay identical. Keep the unsimplified difference of squares visible even
at inputs where algebraic simplification changes Float64 results.

## 2. Represent a family without a general symbolic noun

This slice can proceed independently of step 1. Extend the
[checked polynomial trial](../plans/polynomial-phrases.md) in a native
test module first. Use one real variable on the whole real line.
Keep the original Int64 polynomial and a newest-first list of parameter
identities. The list length is the integration depth. Spell constants
`C` or `C1`, `C2` at display time. Allocate a fresh identity for each
integration in a construction context. Copying a family preserves its
identities. Reject mismatched contexts until an explicit import rule exists.

| Operation | Contract |
| --- | --- |
| Integrate | Prepend one free parameter, retaining every prior parameter. |
| Differentiate | Remove the newest integration layer. At depth zero use checked polynomial differentiation. |
| Bind | Supply an exact rational for one parameter and preserve remaining slots. |
| Anchor | With one remaining unknown and a nonzero multiplier, solve for it from a point. Diagnose inconsistent and underdetermined constraints separately. |
| Evaluate | Require all parameters bound. Produce a checked rational or an explicit error. |

Use the [deferred coefficient formula](../research/symbolic/README.md#three-ways-to-represent-the-same-family).
Check total degree, number of parameters and work before allocating.
Start with maximum total degree 32 and depth 3 for the trial. Reduce
fractions with a positive denominator, cancel factors before checked
multiplication and detect overflow including the minimum signed integer.
Never fall back to floats. Retain canonical zero separately from free
parameters. A zero input still integrates to C.

**Gate.** Replay the 9,375 reference cases in Mojo against exact expected
fractions generated by the Python oracle. Check the velocity example,
$x^{21}$, repeated integration of identity, differentiation in both
orders, two independent constructions, an aliased family, zero and
constant inputs, excessive depth and degree, denominator zero, and
overflow at the boundary. The Python sweep establishes the mathematics
only. Native errors and resource limits need dedicated tests.

## 3. Join inspection and integration

Expose `--integral` only after both gates pass. Render a family through
the same display tree. Preserve the original phrase alongside the result
and label the exact polynomial domain. For two integrations of identity
show `x^3/6 + C1*x + C2`. A numeric call with unbound parameters must
explain how to bind or anchor them. An unsupported integrand such as
`sin` should report the polynomial restriction even if the math printer
can display it.

For definite integration apply the same antiderivative at both endpoints.
Cancel only its newly introduced constant. Check equal and reversed
bounds and a second integral where the earlier constant still matters.
Keep arbitrary products of families, arbitrary equation solving,
multivariable integration and disconnected domains out of this slice.

**Decision.** Ask readers to predict which calls return numbers, which
require an initial condition and whether two uses share C. If this needs
implicit defaults, retain an explicit family API. Consider a public
modifier only after readers can distinguish a family from a callable verb.

## 4. Test two independent extensions

* **Typeset output depends on step 1.** Build an optional adapter outside
  the core library using the [Moxi probe](../research/symbolic/display.mojo).
  Round-trip the supported notation and inspect actual layouts for grouped
  powers, fractions, subscripts and both kinds of integral. Check missing
  limits and narrow widths in the running viewer. Until then, show the
  family on its own. Preserve an ASCII path without Moxi.
* **Array analysis depends on step 1's display contract.** Interpret shape,
  iota, ravel, gather and integer arithmetic over symbolic dimensions.
  Derive reverse, diagonal and transpose from their bodies, then hold out
  a composed reversal and transpose. Compare every predicted source index
  against labeled matrices for both dimensions 0 through 6. Require the
  original empty-shape behavior at `[0, Int.MAX]` without forming the
  overflowing stride. Try neighboring differences separately with endpoint
  rules. Report unknown for data-dependent gathers. If each derived verb
  requires a dedicated rule, keep the experiment out of the primitive basis.

## Verification and stopping point

Commit each passing slice independently. Record fixtures, failures and
source revisions alongside its trials. Run focused parser, prompt and
polynomial tests, then `pixi run test`, `pixi run demo` and
`pixi run package-smoke` for core changes. For array work also run
`pixi run test-primitive-basis-indexing` and
`DERIVED_CHECK=1 pixi run test-primitive-basis-mojj`.
No optimizer rewrite follows from these experiments. A replacement needs
its own evidence for rank, dtype, rounding, overflow and diagnostics.
