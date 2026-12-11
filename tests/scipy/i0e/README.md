# Float64 i0e

`jj.I0e.apply(x)`, `jj.scipy_special_i0e(y)`, and the compiled phrase
`scipy.special.i0e y` compute the exponentially scaled modified Bessel
function of order zero, `exp(-abs(x)) * I0(x)`, for real Float64 inputs.
Installed Python uses `jj.prepare("scipy.special.i0e A")(A=A)` with NumPy
and no SciPy runtime dependency.

The implementation translates the direct two-interval Cephes expansion
from SciPy 1.18.0's XSF commit
`f7b85f505a94fd398024478d2e747b01dd2d7a6d`. It retains all 30 and 25
upstream decimal coefficient tokens and the reverse-order Chebyshev
recurrence. It maps `abs(x) <= 8` to `abs(x)/2 - 2`; the upper interval maps
to `32/abs(x) - 2` and divides by `sqrt(abs(x))`. It never forms unscaled
I0 or an exponential, so inputs above the exponential overflow threshold
remain finite. Original Moshier headers and the XSF and bundled Cephes
licenses are retained; [third-party notices](../../../THIRD_PARTY_NOTICES.txt)
ship with the Mojo package and Python wheel.

Both signed zeros return exactly one, both infinities return positive zero,
and NaNs return quiet NaN. NaN payload, sign, errno and exception flags are
unspecified. Finite inputs produce positive finite outputs. The result is
even. This is an approximation rather than a correct-rounding promise:
for example, at `2^-53` it returns one, one ULP above the rounded mathematics.

Noun mapping preserves Float64 shape at every rank, including empty axes,
and returns owned storage. Installed arrays support ranks zero through two,
including read-only, transposed and negative-stride inputs. Other dtypes and
higher ranks (including empty arrays) are rejected. This is a monadic verb
with no axis modifier. The shared unary registry appends index 49; all
previous indices 0 through 48 are frozen by the replay. Composition remains
visible in expression descriptions. No compiler lowering is added.

The offline replay freezes 64 signed input/reference triples from the vetted
50,348-case corpus and its named supplement. The mathematical references
were rounded from high-precision evaluations (100/160 decimal digit checks,
with outward-rounded asymptotic enclosures for huge inputs); SciPy references
come from 1.18.0. NaN classification and the exact bits of special outputs
are checked. Finite results must be within eight ULP and `2e-15` relative
error of each rounded reference separately. Tests include the neighbors of
eight, tiny inputs and subnormals, the exponential overflow region, 710,
1000, `1e308` and the largest finite Float64, both signs, infinities, and NaNs.
All 55 coefficient bits, registry indices, typed and compiled phrase paths,
composition, shapes, empty axes, ownership and rejection behavior are checked.
Installed Python tests repeat the frozen references on strided and owned
rank-zero through rank-two arrays without importing SciPy or mpmath.

These are sampled validation budgets, not a proof over every Float64 input
or portable bit-exact SciPy parity. Float32, complex values, supplied outputs,
masks and performance are outside this slice. No timings are claimed.

Run targeted offline replays from the repository root:

```sh
pixi run mojo run -I src tests/scipy/i0e/replay.mojo
pixi run mojo run --fp-mode contract=off -I src tests/scipy/i0e/replay.mojo
pixi run package
pixi run mojo run -I build tests/scipy/i0e/replay.mojo
pixi run mojo run --fp-mode contract=off -I build tests/scipy/i0e/replay.mojo
```

The replay is included in `test-scientific` and `package-scientific-smoke`.
