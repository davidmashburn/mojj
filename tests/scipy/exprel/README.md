# Float64 relative exponential

`jj.Exprel.apply(x)` evaluates `(exp(x) - 1) / x` using the existing
`Expm1` kernel. `jj.scipy_special_exprel(y)` and the compiled phrase
`jj.Expr["scipy.special.exprel"]` preserve Float64 noun shapes, including
empty axes. The installed Python sentence
`jj.prepare("scipy.special.exprel A")(A=A)` follows the existing rank-zero,
vector and matrix ndarray contract. Neither the Mojo kernel nor prepared
evaluation calls Python SciPy.

The slice follows SciPy 1.18.0: both signed zeros and `abs(x) < 2**-52`
return exactly positive one; negative infinity returns positive zero;
positive infinity returns positive infinity; quiet NaN sign and payload
are preserved. Finite arguments above `709.782712893384` (`log(DBL_MAX)`)
return positive infinity, including the next representable argument,
although the mathematical ratio can still be finite. The representable
argument at the cutoff and its lower neighbor remain finite.

[SciPy's source](https://github.com/scipy/xsf/blob/f7b85f505a94fd398024478d2e747b01dd2d7a6d/include/xsf/log_exp.h)
uses `expm1(x)/x` outside the tiny-unity band. Mojj explicitly pins the
overflow boundary rather than relying on a backend's overflowing `expm1`.
The scalar operator describes itself as `exprel`; the noun verb retains
the full `scipy.special.exprel` name. Unary registry index 46 is appended
after the existing entries, preserving prepared-program opcode meanings.

## Verification

`replay.mojo` freezes 149 corrected oracle lanes generated with NumPy 2.5.5,
SciPy 1.18.0 and mpmath 1.3.0 at 160 decimal digits. It requires exact bits
for special lanes, the tiny-unity band and the overflow clip; remaining
finite lanes allow at most 2 ULP against the independently rounded mpmath
reference. This is a bounded regression corpus, not an all-input error bound.
It also checks typed/compiled parity, shaped empties, ownership, integer
rejection, dyad/axis rejection and expression descriptions.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/scipy/exprel/replay.mojo
pixi run mojo run -I src tests/scipy/exprel/replay.mojo
```

The existing scientific source and package-smoke tasks include the replay.
Installed Python tests cover frozen exceptional bits without SciPy and
compare finite boundary values with SciPy when it is available.
