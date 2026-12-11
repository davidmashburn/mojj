# Float64 softplus

`jj.Softplus.apply(x)`, `jj.scipy_special_softplus(y)`, and the phrase
`scipy.special.softplus y` compute `log(1 + exp(x))` for real Float64 inputs.
Installed Python preparation uses `jj.prepare("scipy.special.softplus A")(A=A)`.
The kernel reuses `-LogExpit.apply(-x)`: `log1p(exp(-abs(x)))` supplies the
correction, with the linear term on the positive side. Large positive inputs
remain finite and representable subnormal negative tails survive.

Both signed input zeros produce positive `log(2)`. Negative infinity produces
positive zero, positive infinity produces positive infinity, and NaNs produce
NaNs. NaN payloads and signs are not part of the contract. Finite negative inputs
whose true results round below the smallest subnormal produce positive zero.
There is no artificial tail cutoff. Mojo noun mapping preserves shape and
Float64 dtype for scalars, arrays of every rank, and empty axes. Outputs own their storage. The
installed boundary accepts noncontiguous Float64 arrays of ranks zero through two; integer and Float32
inputs are rejected. The verb is monadic and has no axis option.

`replay.mojo` freezes 64 synthetic binary64 input/output pairs. Expected results
come from independent mpmath 1.3.0 calculations at 100 and 200 decimal digits,
with identical binary64 rounding at both precisions. Inputs are reconstructed
from exact integer ratios, never from rounded decimal text. The oracle evaluates
`log1p(exp(x))` for nonpositive inputs and `x + log1p(exp(-x))` for positive
inputs. Beyond ±1024, elementary exponential bounds establish rounding to `x`
or positive zero. Nonzero finite results allow at most 2 ULP; zeros and
infinities require exact bits, and NaNs require matching classification.

The replay covers both zeros, subnormal inputs, quiet/signaling NaNs, infinities,
small and larger finite values, neighbors of negative-tail underflow and the
normal/subnormal transition, and neighbors of the vanishing positive correction.
It also checks typed/phrase agreement, composition, shape, empty axes, ownership,
dtype rejection, and fixed registry indices (exprel 46, softplus 47). Installed
Python tests include an independent 32-lane frozen matrix, transpose and negative
strides, empty arrays, higher-rank and dtype rejection, and ownership. SciPy is
needed only for the optional reference test, never for production evaluation.

A deterministic local trial on macOS arm64 with Mojo 1.1.0 tested 9,638 inputs,
including raw binary64 samples, grids, and transition neighborhoods. In both
default and `contract=off` modes, the largest observed error was 1 ULP versus the
two-precision mpmath oracle and 0 ULP versus SciPy 1.18.0 (NumPy 2.5.5). Special
classifications and zero signs matched. These are sampled accuracy observations,
not an exhaustive proof or a performance claim; no benchmarks were run.

Offline replay:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/scipy/softplus/replay.mojo
```
