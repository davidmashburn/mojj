# Author-supplied slopes for an opaque scalar wrapper

This focused caller follows the author-rule item in
`project-planning:plans/polynomial-phrases.md`. It uses the public native
[`ScalarRule`, `Rule`, and `Chain` API](../../../docs/AUTODIFF.md#supply-scalar-slopes-through-typed-composition)
from `mojj`, implemented in [scalar_rules.mojo](../../../src/mojj/scalar_rules.mojo).
There are no trial-local rule helpers.

The real `jj.Log1p` wrapper calls libm through `external_call`. Its body and name
are opaque to the rule machinery. The caller is the smooth residual penalty
**f(x) = log(1 + x²)**: squaring makes the penalty even, and the logarithm
moderates its growth. The author supplies **log1p'(u) = 1 / (1 + u)**, giving
**f'(x) = 2x / (1 + x²)**.

## Explicit typed association

```mojo
import mojj as jj

# Log1pSlope is the author's ScalarOp for 1 / (1 + u); see trial.mojo.
comptime Log1pRule = jj.Rule[jj.Log1p, Log1pSlope]
comptime SquareRule = jj.Rule[jj.Square, jj.Scale[2]]
comptime Penalty = jj.Chain[Log1pRule, SquareRule]

var value = Penalty.Value.apply(2.0)  # log(5)
var slope = Penalty.Slope.apply(2.0)  # 0.8
```

`Rule` pairs two existing `ScalarOp` types. `Chain[F, G]` associates
`jj.Compose[F.Value, G.Value]` with **F'(G(x)) × G'(x)**. Both associated
operations are ordinary `ScalarOp`s reusable in `jj.Map` and `jj.Compose`.
A leaf needs an explicit value/slope pair; an arbitrary `ScalarOp` alone is
not a `ScalarRule`. The tests nest a composed rule in either chain position.
`Chain[SquareRule, Penalty]` represents `log(1 + x²)²`, while
`Chain[Penalty, SquareRule]` represents `log(1 + x⁴)`.

No registry, rule discovery, body inspection, or simplification is involved.
Even a false association preserves the value path and its description:

```text
compose(log1p, square)
product(compose(log1p_slope, square), scale[2])
```

## Caller-owned inputs and mathematics

| Boundary | Contract |
| --- | --- |
| Wrapped leaf | Real `log1p` is differentiable for finite `u > -1`. This caller chooses Float64 `-0.5 <= u <= 16`, with finite supplied slopes throughout. |
| Caller | Float64 `-4 <= x <= 4`; squaring lands in `[0, 16]`. Values and slopes have finite intermediates, including for the squared penalty. The fourth-power caller uses `-2 <= x <= 2` so `x⁴ <= 16`. |
| Rejection | The test's `checked` entry rejects NaN, both infinities, and interval overruns before calling either operation. Checks include `u <= -1` and caller magnitudes that could overflow squaring. |
| Unguarded calls | `ScalarOp.apply` has no raising/domain interface. Direct calls, `Map`, and composition require callers to honor the domain. The guard belongs to this caller, not the reusable API. |
| Supplied math | `Rule` asserts a relationship; the compiler does not prove it, infer a domain, or enforce compatible composed domains. The author must justify the formula and ensure the inner value lands in the outer value/slope domain. A false slope still compiles. |
| Scope | Unary Float64 values and first slopes. Nesting composes functions; it does not provide higher derivatives, array Jacobians, general AD, or treatment of singular/nondifferentiable points. |

These are derivatives of smooth real functions evaluated with Float64 arithmetic,
not derivatives of the rounding map. Analytic checks include accepted endpoints.
Central differences use only interior points so both probes remain accepted.
The samples do not prove an identity for every input or certify libm.

`comptime` selects and composes types. Descriptions can also be evaluated at
compile time. Runtime inputs drive the numerical operations and differences.
There is no speed, caching, inlining, or automatic optimization claim.

The parser's scalar `derivative` modifier remains a separate path. The public
value phrase `numpy.log1p of square` evaluates, but attaching this native rule
does not enable `(numpy.log1p of square) derivative`. That retained diagnostic
is checked in [test_scalar_derivative.mojo](../../test_scalar_derivative.mojo).

## Run the focused checks

From the repository root, with the pinned Mojo 1.1.0 environment:

```sh
pixi run test-scalar-rules
pixi run test-scalar-derivative
```

The public-import caller checks:

- Six exact rational leaf slopes and seven independently written value references.
- Values and slopes at 257 points in `[-4, 4]`. Value references use
  `log(1 + x*x)` through the separate libm `log` entry point, not the wrapper.
  These value paths still share the system math library.
- Independent centered differences of each original value path at 255 interior
  points, for both the penalty and its square. The step is
  `h = 1e-5 * max(1, abs(x))` and absolute tolerance is `2e-9`.
- Nested closed forms, typed `Map`/`Compose`, compile-time descriptions,
  unchanged values under a wrong rule, and 28 guarded domain rejections.
- A false leaf slope (`jj.Identity`) giving `2` at `x = 1`, compared with
  independent analytic and numerical slope `1`. Omitting the inner factor
  gives `0.5` there and even the wrong sign at `x = -2` (`0.2` versus `-0.8`).

The checker also compiles four independent negative fixtures: an unpaired outer
operation, an unpaired inner operation, a non-`ScalarOp` value, and a
non-`ScalarOp` slope. Fixtures and build artifacts are automatically removed.

To repeat against a precompiled package consumer:

```sh
pixi run package
pixi run python3 tests/check_scalar_rules.py --mojj-root build
```

`package-strings-smoke` includes this package path. The caller imports only the
public `mojj` API. Sampled correctness has high confidence on the tested pinned
toolchain; another platform/toolchain or a failing analytic/numerical sample
would require reassessment. No broad suite or performance result is implied.
