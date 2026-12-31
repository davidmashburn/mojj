# An antiderivative as an array

Research snapshot, December 30, 2026. See the [implementation plan](../../plans/symbolic-phrases.md)
for the proposed language boundary and the [original idea](../../ideas/symbolic-phrases.md)
for the design questions. All experiments here are standalone.

## What has to stay symbolic?

On a real interval, a polynomial's antiderivatives differ by a constant.
After two integrations of the identity the answer is
$x^3/6+C_1 x+C_2$. One way to understand these constants is to ask what
data the user would need to supply at zero. The answer is the value $C_2$
and slope $C_1$. This generalizes to an array of initial derivatives.

[J's polynomial calculus](https://www.jsoftware.com/docs/help701/jforc/applied_mathematics_in_j.htm)
lets a caller supply the constant as the left argument to the integration
operation on coefficients. [SymPy's calculus tutorial](https://docs.sympy.org/latest/tutorials/intro-tutorial/calculus.html#integrals)
leaves it to the caller to add the constant for indefinite integration.
Poem could preserve the choice until a caller supplies an initial condition.
A definite integral has no extra parameter.

## Three ways to represent the same family

[Python reference experiment](families.py) uses exact fractions. The input
is an ascending vector of ordinary coefficients. The example starts with
the identity and integrates twice.

| Representation | After two integrations | Cost to watch |
| --- | --- | --- |
| Ordinary powers | `[C2, C1, 0, 1/6]` | Every step divides the old terms by their new degrees. |
| Derivatives at zero | `[C2, C1, 0, 1]` | Conversion multiplies the original degree-k coefficient by k factorial. |
| Deferred scaling | Base `[0, 1]`, parameters `[C2, C1]` | Reading a coefficient requires division. |

The second row uses the basis $x^k/k!$. [JAX's Taylor-mode documentation](https://docs.jax.dev/en/latest/jax.experimental.jet.html)
also distinguishes derivatives from ordinary Taylor coefficients by this
factor. In that basis integration prepends one element and differentiation
drops one. [The Mojj trial](shifts.mojj) ran both operations with concrete
choices of constants on the primitive-basis branch. For velocity $2t$,
`2 append velocity` produced `[2, 0, 2]`, representing $2+t^2$.
For the identity, prepending 4 then −3 gave `[-3, 4, 0, 1]`. Dropping
twice recovered `[0, 1]`. Dropping the only item of a constant gave `[]`,
so a polynomial API needs to restore canonical zero `[0]` in that case.
This trial uses numeric arrays. It adds no symbolic values to Mojj.

A problem with eagerly converting the entire vector is that even the unit
monomial $x^{21}$ needs $21!$, which overflows Int64. Mojj's
[extractor](https://github.com/davidmashburn/mojj/blob/48e4c5bee74653c93ee7fb8b40507f317782d127/src/mojj/polynomial.mojo#L14-L18)
defaults to degree 32. The third row avoids that conversion. After $r$
integrations the original coefficient $a_k$ contributes
$a_k x^{k+r}/((k+1)\cdots(k+r))$. Parameter slot $j$, newest first,
contributes $C_{r-j} x^j/j!$. Divide successively when materializing a
term. For $x^{21}$ integrated once with zero constant this gave $1/22$ at
one. Bounded rational arithmetic can still overflow for other inputs.

**Result.** All three approaches agreed in 9,375 evaluations. The sweep
used all 625 length-four coefficient vectors over −2 through 2, depths
one through three with successive constants 3/2, −4 and 2/3, and points
−2, −1/3, 0, 1/2 and 3. The ordinary-power path integrates one step at
a time and evaluates by Horner's rule. The divided-power path sums terms
directly. The deferred path derives coefficients by degree and uses Horner.
This is finite evidence with arbitrary precision, no timing or Int64 safety claim.

Separate checks covered fresh and retained parameter identities, missing
bindings, anchoring $p(3)=11$ for velocity $2t$, displacement for four
choices of constant, and a second integral whose endpoint difference
still depends on the first constant. The Python object identity used in
this test is local to the process. It does not define a serialization format.

## Can the same phrase print as math?

[Native probe](display.mojo) walked the actual Mojj scalar syntax for
`(square of (plus bind 1)) minus square`. It produced
`((x + 1)^2 - x^2)` and a Moxi document from the same traversal. The
checked extractor independently returned `[1, 2]`. A second phrase,
`square of square`, printed `(x^2)^2`. Grouping the base matters.

Five notation strings survived parse and serialization byte for byte
through the [Moxi model](https://github.com/davidmashburn/moxi/blob/f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f/src/moxi_math/model.mojo).
Two came from the traversal. Three hand-written fixtures covered a fraction
plus C, a bounded integral and an integral with two holes. A malformed
two-argument integral became an error node. Both holes in
`integral(x, ?, ?, x)` were present slots. Moxi treats missing script slots
differently. It [measures holes](https://github.com/davidmashburn/moxi/blob/f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f/src/moxi_math/layout.mojo#L230-L245)
and allocates space above and below the integral. Prefer the resulting
family formula until a limit-free display has been visually checked.
No native window, layout, editing or computer algebra backend ran.

The probe also confirmed that `square derivative` has a derivative node
whose child binds a left operand. The [parser](https://github.com/davidmashburn/mojj/blob/48e4c5bee74653c93ee7fb8b40507f317782d127/src/mojj/_syntax.mojo#L937-L945)
stores its generated calculation there. A printer following that edge alone
cannot distinguish the authored request from its expansion. Preserve the
operand when tracing. The probe's small printer handles fixed examples only.

## Reproduce

Use a clean [Mojj checkout](https://github.com/davidmashburn/mojj/tree/48e4c5bee74653c93ee7fb8b40507f317782d127)
with its pinned Pixi environment and a local Moxi clone containing the
revision linked above. From this planning worktree set MOJJ and MOXI to
their absolute paths. The driver reads the pinned model into a temporary
directory. No Moxi installation or dependency change is needed.

```sh
python3 research/symbolic/families.py
python3 research/symbolic/check_display.py "$MOJJ" "$MOXI"
trial="$PWD/research/symbolic/shifts.mojj"
(cd "$MOJJ" && pixi run mojj run "$trial")
```

The last command printed five arrays in order.

```text
[2, 0, 2]
[0, 2]
[-3, 4, 0, 1]
[0, 1]
[]
```
