# Choose an antiderivative by its initial data

For a polynomial on the real line, a point and an array of initial
derivatives select exactly one member of a repeated integral family.
Ordinary numeric arrays suffice **after selection**. Before selection, two
copies of the same coefficient array cannot tell us whether their unknown
constants are shared. Keep that information in the construction of the
family.

## One point-free operation to try

The following is a design sketch for Poem. None of the new words has been
added to the parser.

```text
velocity is double
positions is velocity integral
position is positions through 3 11
position 5                                      27

curves is identity integral integral
curve is curves through 6 42 19
curve 0                                         0
```

Read the left operand as a family. The right operand is one numeric
vector, the anchor followed by value, slope and further derivatives in
order. In the second example $p''=x$, $p(6)=42$ and $p'(6)=19$, so
$p(x)=x^3/6+x$. The depth determines
the required length. A fully specified result is a scalar verb. A shorter
array must not silently set omitted entries to zero. With one remaining
unknown the [existing proposal](../../plans/symbolic-phrases.md) can also
solve a single point constraint when its multiplier is nonzero.

For velocity $2x$, the member through $(3,11)$ has ordinary coefficients
$[11,6,1]$ in $h=x-3$, or $[2,0,1]$ in $x$. The origin is part of the
meaning of a coefficient array. At 5 the two evaluations give 27.
Subtracting the values at 5 and 3 gives 16 regardless of the supplied
initial value.

## Two constructions

Let $p^{(r)}=f$, with $f(x)=\sum b_k x^k$, and let
$d_j=p^{(j)}(a)$ for $0\le j<r$.

1. **Keep the original base and defer scaling.** Start with no slots. Visit
   the initial derivatives from highest to lowest. At each integration
   prepend a provisional zero and evaluate at $a$ with the
   [existing evaluator](../symbolic/families.py). Replace that zero with
   the requested derivative minus the computed value. This works because
   the newest constant always has coefficient one. Each step preserves all
   the higher derivatives. After $r$ steps the slots are the corresponding
   initial derivatives at zero. This triangular solve needs no equation
   language.
2. **Move the origin and materialize ordinary powers.** Form the coefficients
   of $f(a+h)$ by the binomial theorem,
   $u_j=\sum_{k\ge j}\binom{k}{j} b_k a^{k-j}$. Visit the same data in
   reverse order. For each value $d$, replace the vector by
   $[d,u_0,u_1/2,u_2/3,\ldots]$. Evaluate by Horner at $x-a$. This
   construction never infers a constant at zero. It makes a useful
   independent check on the first method.

**Ranking for the first implementation.** Prefer the first method for a
family API. It reuses the proposed representation and solves for the
existing parameters. Keep the second as a reference and a candidate for
applications working near a large anchor. It requires a translation and an
origin on each selected result. Neither representation dominates on
bounded integers. No execution times were compared.

## Where a vector alone fails

* **Ambiguity.** For $p''=x$, the general solution is
  $x^3/6+C_1x+C_2$. At 2 the condition $p(2)=10/3$ admits both
  $[C_2,C_1]=[2,0]$ and $[0,1]$. The slope 3 selects the latter.
  If $C_2=0$ is already bound, $p(0)=0$ leaves $C_1$ undetermined and
  $p(0)=1$ is inconsistent.
* **Sharing.** Integrate the same first family twice in separate branches.
  The two children share $C_1$ and have different $C_2$ identities.
  Their difference is constant. An independently rebuilt first family
  can give a difference with nonzero slope. At 2 the initial value is
  $4/3+C_2+2C_1$ and the slope is $2+C_1$. Replacing the two free slots
  with two fresh names at 2 would lose the relationship with the parent.
  The trial solves for the original identities in a copy of a binding
  table. Once one child has slope 6 at 2, selecting slope 7 there for the
  other child in that table fails. An independent child accepts it.
  Endpoint subtraction always cancels the newest constant. Earlier ones
  can still matter.
* **Domain.** The proof uses one connected interval. On the real line
  excluding zero, a function equal to 0 on the negative half and 1 on the
  positive half has derivative zero everywhere in its domain. Its value at
  −1 cannot select the value at 1. Restrict input to one global univariate
  polynomial. The script takes only its coefficients and has no domain
  inference or piecewise evaluator.

## Exact arithmetic still has boundaries

These are representability checks in arbitrary precision. Each witness
fits the trial's input degree and coefficient limits.

| Input and constraint | What fails in signed 64-bit arithmetic |
| --- | --- |
| $p'=x^{31}$, $p(4)=0$ | The global member is $x^{32}/32-2^{59}$. The shifted coefficient of $h^2$ is $31\cdot4^{30}/2$, too large even after reduction. |
| $p'=2x$, $p(2^{32})=0$ | The global constant is $-2^{64}$. The shifted member has coefficients $[0,2^{33},1]$ and gives $2^{33}+1$ one unit from the anchor. |
| $m=2^{62}-1$, $p'=2mx-2m$, $p(0)=-m$ | At 3 the first Horner multiplication gives $3m$, too large. The final answer $2m$ fits. |

Check intermediate operations and give explicit errors. A final range
check would miss the third case. The script also tests negation of the
minimum signed integer, a denominator of $2^{63}$ and rejection beyond
total degree 32 or depth 3. It does not implement checked Mojo arithmetic.

## Reproduce

The baseline is planning commit `cc06506` and its sibling
[reference experiment](../symbolic/README.md). Run from the planning tree
with standard-library Python, tested with Python 3.14.7.

```sh
python3 -B research/anchoring/anchors.py
```

```text
125 canonical inputs, 2250 initial-value problems, 6750 point comparisons
anchoring, ambiguity, shared parameters and endpoint checks passed
bounds and three signed-64 overflow witnesses passed
```

The sweep enumerates all degree-at-most-two polynomials over coefficients
−2 through 2, including one canonical zero. It crosses depths 1 through 3,
anchors $0,-2,2/3$ and two data vectors truncated to depth, all zeros or
$[-3/2,4,1/3]$. Each shifted member is translated back, differentiated
coefficient by coefficient, and checked against every requested initial
derivative, the solved zero-origin slots and the full input polynomial.
The three point comparisons per problem use $-1,1/2,3$. These are repeated
checks of the same problems. The separate examples above are outside the
sweep. The script uses `Fraction` for exact divisions. The experiment covers neither
native execution nor parser syntax, context import, general constraint
solving or usability.
