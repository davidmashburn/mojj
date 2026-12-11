# Float64 i1e

`jj.I1e.apply(x)`, `jj.scipy_special_i1e(y)`, and the compiled phrase
`scipy.special.i1e y` compute the exponentially scaled modified Bessel
function of order one, `exp(-abs(x)) * I1(x)`, for real Float64 inputs.
Installed Python uses `jj.prepare("scipy.special.i1e A")(A=A)` with NumPy;
SciPy and mpmath are not runtime dependencies.

The direct two-interval Cephes expansion comes from SciPy 1.18.0's XSF
commit `f7b85f505a94fd398024478d2e747b01dd2d7a6d`, `cephes/i1.h` and
`chbevl.h`. All 29 small-interval and 25 upper-interval decimal coefficients
are retained. On `abs(x) <= 8`, the argument is `abs(x)/2 - 2` and the
expansion is multiplied by `abs(x)`. Above eight, the argument is
`32/abs(x) - 2` and the expansion is divided by `sqrt(abs(x))`. Each
recurrence step is explicitly `fma(x, b1, -b2) + coefficient`, including
when contraction is disabled. A separate recurrence leaves I0e's original
arithmetic and contraction policy unchanged. Neither unscaled I1 nor an
exponential is formed, so finite extreme inputs remain finite. Original
I1 and Chebyshev source headers and the XSF/bundled Cephes BSD notices are
retained in source and [third-party notices](../../../THIRD_PARTY_NOTICES.txt);
the notices accompany both the Mojo package and Python wheel.

Both signed zero inputs return positive zero. Positive infinity returns
positive zero; negative infinity returns negative zero. NaNs return quiet
NaN; payload, sign, signaling, errno and FP exception flags are unspecified.
Nonzero finite inputs have odd symmetry. This is an approximation, with
explicit underflow error: the smallest positive subnormal returns the
smallest subnormal, one ULP above the correctly rounded mathematical
answer of positive zero. At input bits `0000000000000003` it returns bits
`0000000000000002`, while the mathematical result rounds to bits
`0000000000000001`. The negative inputs have the corresponding negative
results. Correct rounding and pure relative accuracy at underflow are
not promised.

Noun mapping preserves Float64 shape at every rank, including empty axes,
and returns independent owned storage. Installed NumPy arrays support
ranks zero through two, including read-only, transposed, negative-stride
and empty inputs. Other dtypes and higher ranks (including empty arrays)
are rejected. This is a monadic verb without an axis modifier. The shared
unary registry appends index 50 and freezes indices 0 through 49.
Composition stays visible in expression descriptions; no compiler lowering
is added.

The offline replay freezes 64 signed input/reference triples selected from
the vetted 54,516-lane main/confirmation corpus and its named diagnostics.
`frozen.json` records the source pin, upstream evidence hashes and every
input, mathematical rounded reference, and SciPy 1.18.0 reference bit pattern.
Mathematical references use independent 100/160-digit checks, with bounded
asymptotic enclosures for huge inputs. Each finite result must separately
satisfy eight ULP and `abs(error) <= 2e-15*abs(reference) + 2^-1074` against
each frozen rounded reference. Special outputs have exact sign and
classification checks; NaNs must be quiet. The minimum-subnormal allowance
is intentional. The full production scalar corpus is also checked against
the retained high-precision values and SciPy values during implementation.
The replay covers switch neighbors, worst observed FMA errors, subnormal
ties, tiny values, the exponential overflow region, 710, 1000, `1e308`,
DBL_MAX, both signs, signed zeros, infinities and NaNs. It checks every
coefficient bit, all existing registry indices, typed and Expr paths,
composition, shapes, ownership and rejection behavior. Installed frozen
tests repeat independent budgets across owned and strided rank-zero to
rank-two arrays without importing SciPy or mpmath.

These are sampled validation budgets, not a proof over every binary64
input or a portable bit-exact SciPy guarantee. Float32, complex values,
output arguments, masks and performance are outside this slice. No timings
or optimization gains are claimed.

Run the targeted offline replays from the repository root:

```sh
pixi run mojo run -I src tests/scipy/i1e/replay.mojo
pixi run mojo run --fp-mode contract=off -I src tests/scipy/i1e/replay.mojo
pixi run package
pixi run mojo run -I build tests/scipy/i1e/replay.mojo
pixi run mojo run --fp-mode contract=off -I build tests/scipy/i1e/replay.mojo
```

Both modes are included in `test-scientific` and `package-scientific-smoke`.
