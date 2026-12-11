# Float64 i0

`jj.I0.apply(x)`, `jj.numpy_i0(y)`, `jj.scipy_special_i0(y)`, and the compiled
phrases `numpy.i0 y` and `scipy.special.i0 y` compute the modified Bessel
function of order zero, `I0(x)`, for real Float64 inputs. Installed Python uses
`jj.prepare("numpy.i0 A")` or `jj.prepare("scipy.special.i0 A")` with NumPy and
no SciPy runtime dependency.

Both spellings share one direct scalar kernel: `exp(abs(x)) * I0e(x)`, where
`I0e` is the exponentially scaled Cephes expansion documented in
[i0e](../i0e/README.md). NumPy 2.5.5 and SciPy 1.18.0 both overflow to
`+infinity` below the mathematical `I0` limit—for example at exactly
`0x1.6300000000000p+9` (`710`)—and return quiet NaN at either infinity.
Mojj follows both libraries at these boundaries.

Both signed zeros return exactly one. NaNs return quiet NaN. Payload, sign,
errno and exception flags are unspecified. Results are positive for finite
inputs, including positive infinity on overflow. The function is even.

The shared unary registry appends indices 51 (`numpy.i0`) and 52
(`scipy.special.i0`); indices 0 through 50 remain frozen by earlier replays.
This is a monadic verb with no axis modifier.

The offline replay freezes 51 inputs with independent mathematical references
and pinned NumPy and SciPy observations. Classification and exact
bits of special outputs are checked. Finite results must be within eight ULP
and `2e-15` relative error of both library references and, where they stay finite, the mathematical reference. Witnesses include
neighbors of eight, `710`, exponential overflow brackets, infinities, and NaNs.
Typed, compiled phrase, shape, empty-axis, ownership and rejection behavior are
checked for both spellings. Installed Python tests repeat frozen references
without importing SciPy or mpmath.

Run targeted offline replays from the repository root:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/scipy/i0/replay.mojo
pixi run mojo run -I src tests/scipy/i0/replay.mojo
pixi run package
pixi run mojo run --fp-mode contract=off -I build tests/scipy/i0/replay.mojo
pixi run mojo run -I build tests/scipy/i0/replay.mojo
```

The replay is included in `test-scientific` and `package-scientific-smoke`.
