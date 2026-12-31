# Let a point-free phrase show its mathematics

Proposed December 30, updated December 31, 2026.

**Keep the source point-free. Give the argument a name in the output.**
Someone checking a subtraction, composition or gather can then see exactly
where the input goes. Build this as a read-only inspector. Keep execution
independent of how a result is printed.

| Decision | First step | What would justify more? |
| --- | --- | --- |
| Symbolic computing | [Explain a phrase](#1-inspect-the-authored-phrase) alongside the source. | Readers predict unfamiliar phrases more accurately. |
| Indefinite integration | [Show all the constants](#2-show-or-select-one-polynomial) or select a curve from initial data. | Two calculations need to [share a choice](#3-decide-whether-to-keep-open-families-across-statements) before its value is known. |
| Array syntax | Keep numeric strands and name the operation that joins results. | [Checked matrix rows](../research/poem-assembly.md#the-best-case-for-brackets) prevent enough entry errors to justify a new spelling. |

The [Moxi prototype](../research/math-layout/bridge/README.md) starts with
`3 plus square`. After three integrations, the value, slope and second
derivative at one point select one curve from the family.

![Moxi shows the three free constants, then the polynomial selected by the initial data.](../research/math-layout/bridge/example.png)

The [design note](../ideas/symbolic-phrases.md) sets out the original
questions. The scripts below run in this planning worktree. The pinned
Mojj CLI has no math view or integration commands.

The [multivariate calculus experiment](multivariate-calculus.md) has its
own development branch. It uses the same point-free source idea for
formal functions, derivatives and partial integrals in an opt-in command.

## What the trials changed

**Start by showing the calls.** In the [primitive-basis census](../research/coverage/README.md)
a printer for familiar scalar algebra covered just 4 of 439 distinct
expanded verb bodies that accept one argument syntactically. Keeping
operation names, literals and one-word reductions revealed argument
structure in 315. A [rank-aware trial](../research/coverage/rank/README.md)
exposed multiple calls in another 38, bringing the count to 353.
For example, `(0 bind gather) of (1 bind take)`
can read as `gather(0, take(1, X))`. Here X can be a whole array.
This measures how many structures we could print in a fixed test corpus.
It leaves open whether readers can better predict what the phrase does.

[Try a call diagram](../research/coverage/SHOW.md) on the Adam example.

```sh
python3 -B research/coverage/show.py ../mojj --example adam corrected
```

```text
corrected is moments divide (complement of powers)
  nested «divide»(«gather»({3 4}, X), «complement»(«gather»({1 2}, X)))
```

The diagram shows which indices supply each argument. Only the definition tells
us what they mean. Show both and let the reader expand names selectively.

A deeper inspection can say which atom a phrase reads. In the
[diagonal trial](../research/index-maps/README.md), the model reads the existing body and derives
this description without recognizing the algorithm.

```text
input       R rows of C atoms, flattened as A
output      min(R,C) atoms
atom k      A[k + k*C]       0 <= k < min(R,C)
```

There is no k for an empty result. Factoring the address as `k*(1+C)`
can make a program fail on a zero-row input by overflowing the scalar
addition. Keep the operation order in the default view. A separate exact
interpretation needs its own domain and label.

| Reader's question | Recommendation | Evidence and limit |
| --- | --- | --- |
| Where does differentiation apply? | Offer the operation as written and the generated calculation as separate views. | [Parser experiment](../research/notation/README.md). Derivatives of increment and decrement have identical reachable records. A wrapper-to-operand edge distinguishes them. |
| How do I select a member? | After $r$ integrations, accept one point and the value and derivatives through order $r-1$. | [Anchoring experiment](../research/anchoring/README.md). Two exact methods agreed on 2,250 problems. Each can overflow where the other succeeds. |
| What does putting verbs side by side buy me? | Use a fork with an explicit join when the desired shape is known. | [Assembly experiments](../research/poem-assembly.md). Equality of shapes and dtypes needs a separate check. |

Confidence is high for the observed parser behavior and numerical
counterexamples. The recommendation about what readers will find clear
is provisional. The [six-question pilot](../research/reader/README.md)
compares the same phrases with and without the extra view. Score the
results before picking a default. Run the [separate entry and assembly
tasks](../research/poem-assembly.md#a-reader-test-that-could-change-the-decision)
before choosing syntax.

**[Try the velocity example](../research/try-math/README.md)** from this
planning worktree with Mojj’s existing Pixi environment. The flag applies
the proposed monadic rule to an archived copy for one run.

```sh
python3 -B research/try-math/run.py ../mojj --ascii-only --trial-double \
  double --integrate 1 --through '3 11' --at 5
```

```text
family      x^2 + C
member      x^2 + 2
p(5) = 27
```

Omit `--through` and `--at` to see the whole family. For two integrations
try `identity --integrate 2 --through '6 42 19' --at 3`. That example
works without the patch.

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

The [native demo](../research/family-demo/README.md) runs this example
from polynomial extraction through printing and evaluation with
`identity plus identity`. The pinned extractor rejects `double` at byte 0.
The existing `plus reflex` also works in the extractor. A [seven-line
trial patch](../research/double/README.md) makes the original example work
in a temporary archive. Require the monadic rule, the negative tests for
dyadic NOR, and the coefficient budget checks before publishing it.
Never silently substitute another phrase after a failure.
Keep numerical quadrature, array gradients, normal Float64
evaluation and the current scalar derivative unchanged.

### How far can ordinary Poem go?

If the author already knows the antiderivative, give it an extra argument.
These lines from the [ordinary verb trial](../research/explicit-constants/README.md)
run today.

```mojj
position is plus square
offset is minus square
c is 11 offset 3
c position 5
```

Read the last line as “add c to the square of 5”. An ordinary dyad
allows numerical sampling. In a batch of curves a repeated gather index
can even supply the same slope to two curves. Those are good reasons to
keep numeric arguments for a sweep.

Even the integration can be written with existing verbs. In the
[derivative-array poem](../research/jet-words/README.md), store a
polynomial as its value, slope, second derivative and so on at zero.
An integration prepends a number. A differentiation drops one.

```mojj
velocity is jets 0 2
position is 3 11 through velocity
position at 3 5
```

Here `jets`, `through` and `at` are user definitions. Starting with
velocity coefficients, this gives 11 and 27 without entering an
antiderivative. It needs coefficient data in advance, samples in Float64
and runs into factorial overflow at 21!. It also needs a choice at every
step. That makes it a useful baseline for an anchored calculation.

What does a symbolic API buy? Start from the **verb**, derive its
polynomial when possible, and show what is still unknown. If the caller
supplies all the data immediately, solve directly. Once a gather has
copied two equal numbers, their equality cannot tell us whether they
had to agree. Keep cross-statement sharing for step 3.

## 1. Inspect the authored phrase

Start with a native `explain --math` experiment in the CLI, then support
the same flag in the prompt. Use
[bin/explain.mojo](https://github.com/davidmashburn/mojj/blob/48e4c5bee74653c93ee7fb8b40507f317782d127/bin/explain.mojo)
and the parser's trace.

For a saved verb, parse its stored `Definition.resolved`, including
modifier declarations. Show `Definition.authored` beside it and use the
prompt's range mapping. In the [saved definition trial](../research/provenance/README.md),
`speed is rate derivative` kept the derivative of square. After
`rate is double`, the saved call at 3 returned 6 and the freshly parsed
expression returned 2. A later noun binding made the fresh one invalid.
The inspector must never rebuild a saved meaning from current bindings.

In [four example programs](../research/coverage/SHOW.md) the first
viewer exposed argument structure in 16 of 31 definitions. Two [small
changes](../research/coverage/spans/README.md) raised that to 24.
[Adding rank](../research/coverage/COMBINED.md) raised it to 26.
Four of the remaining five name only a single operation. The last
uses a table of a ranked verb, which the viewer declines.
Carry modifier body token spans through substitution and recognize a
literal supplied as the left arm of a fork. This lets `minus betweenNeighbors`
show up as `minus(behead(X), curtail(X))`. Adam's `move of remember`
then becomes drawable too, but its 84 calls repeat `remember` six times.
The [saved-name experiment](../research/coverage/names/README.md)
keeps the first view to two calls and lets the reader open one name.

```text
adam           move(remember(X))
adam.remember  plus(retained(X), incoming(X))
```

Each line uses X for that definition’s input. Record direct references
when binding succeeds. Follow those links and flag an earlier binding
when it differs from the current one. Two names can happen to expand
to the same body. Comparing bodies cannot recover the intended name.

First preserve calls through composition, forks, hooks, reflex, bonds
and simple reductions. Quote literal tokens exactly, including vector
boundaries and signed zeros. Keep argument roles and the source token.
At 3, monadic `times` gives 3 and `sign` gives 1 despite a common node
kind. The diagram shows argument flow. It cannot certify that a call
succeeds, which type it produces or the order in which checks run.

Keep the argument even if the outer verb always returns a constant.
For example, `2: of (square of 3037000500:)` looks like the number 2 on
paper. Mojj evaluates the square first and reports integer overflow.
Show `constant(2, 3037000500^2)` to keep that operation visible.

Use a small typed display tree with explicit grouping, function calls,
powers, arithmetic and derivative application. Render ASCII first.
Derive precedence from the tree. Never parse the output of `describe()`.

* Bind one implicit argument at the root of a monadic scalar verb.
  In a fork, pass that same argument to both branches. In a composition,
  pass the inner result to the outer verb. Begin with identity, literal
  bonds, square, double, addition, subtraction, multiplication and sine.
* Preserve the original operand and source span of each derivative in
  trace data before discarding the operand. Index by the new wrapper ID.
  Two applications of a modifier can share one byte offset. Record the use
  site separately. If a saved definition has already expanded,
  label the view accordingly. Never reconstruct the user's spelling by
  guessing from the generated tree.
* Keep unsupported verbs visible as calls where the valence is known.
  Give a source-located diagnostic for an ambiguous use. Bound display
  expansion independently of parser node count because shared subtrees can
  be printed repeatedly. Enforce both node visits and a byte budget before
  each write. The [notation trial](../research/notation/README.md) exceeded
  a visit limit with 25 nodes and a byte limit with 49.

**Make rank visible.** Applying rank zero to a fork runs the whole
fork once per input atom. Moving rank zero to its arms can change the result.
For `2 3 4`, `(right laminate square) rank 0` gives three pairs.
`(right rank 0) laminate (square rank 0)` gives two triples.
Keep the original rank vector and mark which entries govern the call.
For rank zero directly on the input, [a shorter display](../research/coverage/rank/plain/README.md)
can say `each atom t in X → laminate(right(t), square(t))`. The name t
belongs only to that clause. Test it against the detailed view.

**Gate.** Reproduce the census. Count opaque roots separately and report
the first unsupported operation. Test whether a reader can recover the
[calls](../research/coverage/REPLAY.md) and
[rank scopes](../research/coverage/rank/REPLAY.md) from the diagram alone.
Compare native values and errors for each supported operator.
A misplaced rank can parse successfully and change the output shape.
When expansion exceeds the parser limit, [name a repeated call](../research/coverage/sharing/README.md).
Prefer an existing source name with the same meaning. This abbreviation
makes no promise that execution computes a result once.

Add golden cases for the two native probe phrases and all three
[derivative groupings](../ideas/symbolic-phrases.md#mathematical-output-is-useful-even-without-simplification).
Check subtraction order, both noun bonds, unknown names, repeated shared
subtrees at the limit, and inspecting a saved verb after rebinding its
dependencies. Existing explain JSON, session state and evaluation must
stay identical. Keep the unsimplified difference of squares visible even
at inputs where algebraic simplification changes Float64 results.

## 2. Show or select one polynomial

Proceed independently of step 1 in a native test module. Start with the
[checked polynomial extractor](polynomial-phrases.md). On the real line
an indefinite integral represents **all** antiderivatives. The exact API
can select only members whose initial data and intermediate arithmetic
fit the checked rational format. The two requests have different results.

* **Show** the polynomial integrated $r$ times. Keep its original Int64
  coefficients and the depth. Label free terms locally. Integrating zero
  once gives C, integrating identity twice gives `x^3/6 + C1*x + C2`.
  The label C names no session variable.
* **Select** a callable Mojo member from one point and exactly $r$
  rational values there, starting with the value and progressing to the
  derivative of order $r-1$. Solve from the highest derivative down.
  A selected member takes one exact argument. Keep the question of
  exposing a Poem verb open.

For $p''=x$, knowing $p(6)=42$ leaves the slope open. Adding $p'(6)=19$
selects $x^3/6+x$. The [direct native path](../research/family-demo/README.md#one-expression-can-use-local-constants)
uses no identifiers for C. The demo passes the point and values separately.
An ordinary strand `6 42 19` can carry these particular integers. Do not
assume a Float64 literal represents the writer's intended fraction.
The [J, Wolfram and NumPy comparisons](../research/calculus-precedents.md)
illustrate other choices. NumPy takes slope then value here. Omitting the
value selects zero. Prefer value then slope to describe the final curve.
Reject missing data when asked to select one member.

A sensor might instead report positions at two times.
[Two positions](../research/boundary-values/README.md) determine a
second integral just as well. For example, replace the slope at 6
above with $p(12)=300$. Subtract the particular integral from both
positions and fit a line through the residuals. Keep this a separate
experiment so the third entry of a strand always has a clear role.

Use the [deferred coefficient formula](../research/symbolic/README.md#three-ways-to-represent-the-same-family).
Limit total degree to 32 and depth to 3 in the trial. Bound work before
allocating. Reduce fractions with positive denominators, cancel before
multiplication and check signed extremes. Report overflow explicitly.

**Gate.** The [native trial](../research/native-families/README.md) matched
9,375 reference values and 2,673 arithmetic boundary cases. Port those
checks. Cover the velocity example under both spellings, zero, constants,
$x^{21}$, repeated integration, nonintegral initial data, wrong lengths,
zero denominators and both limits. Differentiating a family removes one
layer. Integrating a derivative recovers the function up to a constant.

Once steps 1 and 2 pass, expose `--integral`. Retain the input beside the
formula and label the exact polynomial domain. Reject `sin` here even
though math mode can display it. An ordinary definite integral of a
specified polynomial uses the same antiderivative at both endpoints.
Its newly introduced constant cancels. This release needs no persistent
parameter identities, binding table or public modifier.

## 3. Decide whether to keep open families across statements

**Defer until a program needs shared unresolved choices.** One candidate
is two trajectories with the same unknown initial velocity and separate
initial positions. Integrate identity once, then integrate that same
result in two separate calls. Compare with a third trajectory built
independently. The proposed joint display names each distinct choice once.

```text
left         x^3/6 + C1*x + C2
sibling      x^3/6 + C1*x + C3
independent  x^3/6 + C4*x + C5
```

Each integration creates one fresh identity. Copies preserve identities.
A selection takes prior bindings and returns a new table. Setting the
left slope at zero to 1 forces the sibling slope to 1 in that table.
A request for 2 there conflicts. The independent slope can be 2. Reusing
the original table explores a different solution. Local C labels in
separate displays cannot establish identity.

**Gate for sharing.** Test copying, separate construction, conflicts and
foreign contexts. The [demo](../research/family-demo/README.md) assigns
context numbers by hand. Reuse with a reset counter could select the
wrong curve. Require opaque identities before exposing cross-family
operations. Differentiation drops only the newest integration slot.
If supporting partial choices, solve one remaining unknown from a point
only when its multiplier is nonzero. Otherwise distinguish inconsistent
from insufficient data.

**Endpoint differences of a family.** The change in p equals the integral
of its derivative. Ask only for choices that affect the difference.
For the left curve, `p(2)-p(0) = 4/3 + 2*C1`. Return a rational if all
surviving parameters are bound. Otherwise report the missing choices. Equal bounds on one valid family return zero. Opposite
bounds also cancel even powers. For `x^4/24 + C1*x^2/2 + C2*x + C3`,
the change from −2 to 2 is just `4*C2`. The [endpoint oracle](../research/endpoints/README.md)
assumes independent parameters at zero. Determine dependencies before
computing powers. Recheck cancellation if the origin or constraints change.

Ask readers to predict which calls return numbers and which share C.
If useful programs always supply the data immediately, stop at step 2.
Keep general equation solving, arbitrary products of families, multiple
variables and disconnected domains outside these trials. See the separate
[partial integral plan](multivariate-calculus.md#why-a-partial-integral-needs-a-function)
for the role of C when more coordinates are present.

## 4. Extend the inspector after step 1

**Undo a known derivative on paper.** The [captured operand trial](../research/fundamental/README.md)
shows a narrow way beyond polynomials. For a smooth function F on
the real line, all antiderivatives of its derivative are F(x) + C.
A point (a, b) selects F(x) + b − F(a). Inspect the outermost operation.

| Source | Generated calculation | Can this rule recover F? |
| --- | --- | --- |
| `(square of sin) derivative` | 2 sin(x) cos(x) | Yes, giving sin²(x) + C |
| `square derivative of sin` | 2 sin(x) | No, the outer operation is composition |
| `square of sin derivative` | cos²(x) | No, the outer operation is composition |

Keep this as a real-valued explanation. The trial checks six specific
pairs of operand and derivative trees, with an exact value at zero.
Require a domain argument for each extension. A singularity can divide
a domain into intervals that admit independent constants. Never use the
display to bypass a rejected polynomial extraction or a Float64 call.

**Array addresses.** The [index map model](../research/index-maps/README.md)
matched 245 native results and 1,855 individual offsets on matrices with
both dimensions from 0 through 6. Two reversal recipes gave the same map.
A held-out reversal followed by transpose worked by substitution.
Port the smallest interpreter that can reproduce these maps from the
primitive bodies. Preserve shape, empty domains and diagnostics. Return
unknown for unsupported or data-dependent gathers. No new primitive is
justified by recognizing a recipe.

**Neighbor calculations.** The [stencil trial](../research/stencils/README.md)
matched 1,830 small examples per evaluation mode. Keep these two lines
distinct even when the coefficients seem obvious.

```text
written    (x[i+2] + x[i+1]) - (x[i+1] + x[i])
exact      x[i+2] - x[i]   assuming exact sums and subtraction
```

For Float64 samples `1, 1e16, 2` they give 2 and 1. With integer samples
`Int.MAX, 1, Int.MAX` the first raises an error and the second gives 0.
Require these examples as regression tests for any simplified view.

**Discrete recovery.** Given forward differences, ask which sequences
could have produced them. The [ordinary Poem trial](../research/differences/README.md)
uses `restore is (sum prefix) of append`. With differences `3 _2 4`, a
start of 1 gives `1 4 2 6`. A start of 7 gives `7 10 8 12`.
A matrix allows a different initial value for each column. A scalar start
sets them all alike.
For no differences, zero and one original item are both possible.
Present this as an exact finite-sequence identity. Rounding can erase
a difference and an intermediate sum can overflow.

**Typeset output.** Keep the optional adapter outside the core library.
Generate the ASCII and Moxi views from the same terms. The
[bridge](../research/math-layout/bridge/README.md) did this for five
family and member pairs. The [native render](../research/math-layout/sheet/README.md)
shows the difference between editing and viewing. An indefinite integral
with empty limits leaves two editable holes. Read-only mode hides their
outlines but keeps their space. Empty strings still draw boxes.
Show the family by itself until a limit-free integral has a structured
representation. Verify narrow widths, grouping and accessibility in a
running viewer. [Layout dimensions](../research/math-layout/README.md)
alone do not establish readability. Keep ASCII available independently.

## Verification and stopping point

The [first trials](../research/symbolic/README.md) used
[feat/constructive-primitive-basis at 48e4c5b](https://github.com/davidmashburn/mojj/tree/48e4c5bee74653c93ee7fb8b40507f317782d127).
Later trials also used [a65aa6b](https://github.com/davidmashburn/mojj/tree/a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e).
Their committed `src/mojj` trees agree. Start implementation on a
development branch containing that work. Keep planning history separate.

Commit each passing slice independently. Record fixtures, failures and
source revisions alongside its trials. Run focused parser, prompt and
polynomial tests, then `pixi run test`, `pixi run demo` and
`pixi run package-smoke` for core changes. For array work also run
`pixi run test-primitive-basis-indexing` and
`DERIVED_CHECK=1 pixi run test-primitive-basis-mojj`.
No optimizer rewrite follows from these experiments. A replacement needs
its own evidence for rank, dtype, rounding, overflow and diagnostics.
