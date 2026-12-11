# Author-supplied slopes for an opaque scalar wrapper

This typed Mojo trial follows the author-rule item in
`origin/project-planning:plans/polynomial-phrases.md` and the scoped wrapping
discussion in `origin/project-planning:plans/qualified-library-words.md`.
It reuses the existing `jj.Log1p` wrapper, which calls the library's `log1p`
through `external_call`. Its body is opaque to this trial's differentiation;
neither its name nor its implementation is inspected.

The caller is the smooth residual penalty **f(x) = log(1 + x²)**. Squaring a
residual makes the penalty even; the logarithm moderates its growth. The author
supplies **log1p'(u) = 1 / (1 + u)**, giving **f'(x) = 2x / (1 + x²)**.

## Small local association

```mojo
comptime Log1pRule = Rule[jj.Log1p, Log1pSlope]
comptime SquareRule = Rule[jj.Square, jj.Scale[2]]
comptime Penalty = Chain[Log1pRule, SquareRule]

var value = Penalty.Value.apply(2.0)  # log(5)
var slope = Penalty.Slope.apply(2.0)  # 0.8
```

`rules.mojo` pairs two existing `ScalarOp` types. `Chain[F, G]` associates the
ordinary value type `jj.Compose[F.Value, G.Value]` with the slope type
`Product[jj.Compose[F.Slope, G.Value], G.Slope]`. `Product` supplies the small
pointwise multiplication absent from the core `ScalarOp` operations. There is
no registry, expression walker, rule discovery, or simplification. A leaf needs
an explicit value/slope pair; an arbitrary `ScalarOp` alone is not a `ScalarRule`.
All these helpers live only in this trial.

Both results are ordinary `ScalarOp`s. The checks reuse them in `jj.Map` and
`jj.Compose`, and reuse `Chain` in `Chain[SquareRule, Penalty]`, whose value is
`log(1 + x²)²`. The original caller remains square followed by the library call.
Its description is unchanged by attaching either the correct or the false rule:

```text
compose(log1p, square)
product(compose(log1p_slope, square), scale[2])
```

## Inputs, trust, and unsupported cases

| Boundary | Contract |
| --- | --- |
| Wrapped leaf | Real `log1p` is differentiable for finite `u > -1`. This trial accepts only Float64 `-0.5 <= u <= 16`. The supplied slope is finite throughout that interval. |
| Caller | Float64 `-4 <= x <= 4`; its square lies in `[0, 16]`. Values and slopes have finite intermediates. |
| Rejection | The trial's `checked` entry rejects NaN, both infinities, and inputs outside the stated interval before calling the operation. Tests include `u = -1`, `u < -1`, both interval overruns, and caller magnitudes that could overflow squaring. |
| Unguarded calls | `ScalarOp.apply` has no raising/domain interface. Direct calls and `jj.Map` require the caller to honor the domain; the map test uses valid data. The guard is a trial harness, not a change to library behavior. |
| Supplied math | `Rule` asserts a relationship; the compiler does not prove it, infer a domain, or enforce compatibility of composed domains. The author must justify the formulas and show that the inner value lands in the outer domain. A false slope still compiles. |
| Scope | Unary Float64 scalar values and first slopes only. No array Jacobians, general AD, arbitrary expression differentiation, automatic higher derivatives, domain inference, or treatment of singular/nondifferentiable points. |

The derivative is of the smooth real function, evaluated with Float64 arithmetic;
it is not a derivative of the machine rounding map. Analytic checks include the
accepted interval endpoints. Central differences check only interior points so
both probes remain accepted. These are sampled numerical checks, not a proof for
every Float64 input or a guarantee for other library/toolchain implementations.

**Compile time versus runtime:** `comptime` selects operation types and composes
them. Both descriptions are also evaluated at compile time in the check. The
input loop, squaring, `log1p`, reciprocal, slope multiplication, and finite
differences do numeric work on runtime values. No speed, inlining, or automatic
optimization claim is made.

**Public parser:** the existing scalar `derivative` modifier transforms its
supported syntax tree into an ordinary derived verb tree. That is a separate
path from these typed rule pairs. The public value phrase `numpy.log1p of square`
still evaluates, but `(numpy.log1p of square) derivative` still fails at byte 1
with an unsupported `numpy.log1p` diagnostic. This trial neither registers the
local rule with that parser nor provides a callable author-rule hook to it.

## Run the focused checks

From the repository root, using the pinned Mojo 1.1.0 environment:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/trials/wrapped-scalar-derivative/trial.mojo
pixi run test-scalar-derivative
pixi run test-core
```

The trial checks:

- Six exactly representable leaf slopes and seven leaf value references.
- The caller at 257 evenly spaced points in `[-4, 4]`, comparing values to
  independently written `log(1 + x*x)` through the separate libm `log` entry
  point, and slopes to `2*x/(1 + x*x)`. The two value paths share the system
  math library; this is not independent certification of that library.
- Central differences of the original value path at 255 interior points,
  with `h = 1e-5 * max(1, abs(x))` and absolute slope tolerance `2e-9`.
- Nested composition against independent value/slope formulas, and typed map,
  subsequent composition, description, domain rejection, and parser checks.
- A deliberately false leaf slope (`jj.Identity`) that produces slope `2` at
  `x = 1`, and a missing-inner-factor control that produces `0.5`; the correct
  analytic slope is `1`. Both errors exceed the test tolerance. At `x = -2`,
  omitting the factor even gives the wrong sign (`0.2` versus `-0.8`). Value
  results remain exactly equal across all 257 points with the false rule.

## Observed verification

Verified December 11, 2026 at 05:35 UTC on macOS 27.2.1 / arm64, Mojo
`1.1.0 (8189361e)`, with `--fp-mode contract=off`. Repository base:
`590af38640c831412b337ab6ca3bdf81eae43187`; the only source additions were these
three trial files. The planning ref read was
`9d6b4c2195e03658f46d4a76bfb031f87573c15d`. All three commands above exited 0.

```text
PASS leaf: 6 exact slopes and 7 value references
PASS caller: 257 analytic points; 255 central differences
max value abs error: 0.0
max analytic slope abs error: 1.1102230246251565e-16
max numeric slope abs error: 4.970746037002982e-11
max nested analytic slope abs error: 4.440892098500626e-16
PASS controls at x=1: slope=1; wrong rule=2; missing factor=0.5
compose(log1p, square)
product(compose(log1p_slope, square), scale[2])
PASS composition: nested rule, Map, Compose, compile-time descriptions
PASS domain guards: 14 leaf and 14 caller rejections
PASS parser boundary: Mojj syntax at byte 1: derivative does not support 'numpy.log1p' in this scalar role
PASS wrapped-scalar-derivative
```

The existing `test-scalar-derivative` printed `PASS test_scalar_derivative`;
`test-core` printed `PASS test_core: 10 test groups`. Both checks and the trial
emitted existing `strings.mojo` unreachable-code warnings but passed. The initial
`std.math.log` value oracle differed from libm by about `5.3e-13` at `17`; the
final reference uses the separate libm `log` entry point described above, rather
than relaxing the comparison tolerance.

The default-mode native replay at `cbd267d` also passed. All four sampled
maxima matched the contraction-disabled run, as did both deliberately
incorrect slopes at `x = 1` and the parser diagnostic. To repeat it, omit
`--fp-mode contract=off` from the first command above. In a separate
90-digit Decimal comparison, the largest sampled value error was about
`2.22e-16`. The zero in the native output measures agreement between the
two system-library reference paths.

Confidence is high for the demonstrated typed rule association and sampled
contracts. A failure on another supported platform/toolchain, or a sample that
exceeds these tolerances, would require revisiting the numerical claims.
Full `pixi run test`, `pixi run demo`, and `pixi run package-smoke` were skipped
because no core behavior changed. Linux, exhaustive input
coverage, second derivatives, parser rule registration, and performance were
not verified. There are no core source, syntax, task registry, dependency, or
public API changes.
