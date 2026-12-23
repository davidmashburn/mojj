# Real Float64 special functions

The scalar operators `LogExpit`, `Erf`, `Erfc` and `Ndtr` expose `apply`.
The corresponding `scipy_special_` noun functions preserve the shape of
Float64 inputs, including empty axes. They accept one argument.

`log_expit` evaluates the logarithm of the logistic sigmoid using `log1p`
and an exponential with a nonpositive argument. It returns −1000 at −1000,
a negative subnormal at 710, and negative zero at positive infinity.
[SciPy log_expit](https://docs.scipy.org/doc/scipy/reference/generated/scipy.special.log_expit.html)
and [SciPy 1.18.0 implementation](https://github.com/scipy/xsf/blob/f7b85f505a94fd398024478d2e747b01dd2d7a6d/include/xsf/log_exp.h).

`erf` and `erfc` use the platform math library. `ndtr` computes the standard
normal CDF using half the complementary error function. In the negative
tail, a correction for rounding the argument `-x/sqrt(2)` improves accuracy.
Both `erfc` and `ndtr` follow SciPy's early underflow cutoff. For example,
`erfc(27)` and `ndtr(-38)` return positive zero even though the true values
round to positive Float64 subnormals.
The [normal log-CDF trial](../../trials/normal-log-cdf/README.md)
compares this convention with retaining subnormal tails.
[SciPy ndtr](https://docs.scipy.org/doc/scipy/reference/generated/scipy.special.ndtr.html)
and [SciPy 1.18.0 tail logic](https://github.com/scipy/xsf/blob/f7b85f505a94fd398024478d2e747b01dd2d7a6d/include/xsf/cephes/ndtr.h).

Adjacent Float64 arguments can reverse the rounded CDF by one ULP. On the
tested arm64 build this occurs at `-0x1.c494f353775fep-1` and its next
larger Float64 neighbor. Algorithms that require a sorted table need to
account for this rounding behavior.

## Verification

The offline replay checks 17 inputs against 100-decimal-digit references
rounded to Float64, with SciPy's underflow cutoffs, plus scalar, matrix,
empty-axis and integer rejection cases for each noun function. The larger
differential checks 18,533 inputs including subnormals, both zeros,
infinities, NaN, adjacent values at the tail boundaries, seeded samples in
the Gaussian and logistic tails, and arbitrary binary64 patterns.

| Function | Largest observed difference from SciPy 1.18.0 (ULP) | Largest observed relative difference from SciPy | Largest observed difference from 100-digit mpmath (ULP) |
| --- | ---: | ---: | ---: |
| log_expit | 0 | 0 | 1 |
| erf | 3 | 4.85e−16 | 3 |
| erfc | 482 | 8.40e−14 | 4 |
| ndtr | 2,013 | 2.73e−13 | 5 |

Both default and contraction-disabled Mojo 1.1.0 runs on macOS arm64 produced
these maxima. The mpmath column excludes the explicitly clipped tails,
where the absolute errors are below 1.18e−310 for `erfc` and 5.9e−311
for `ndtr`. The tests check NaN by classification, signed zeros and
infinities by bits. These are sampled errors on one math library.

Run from the repository root. The differential compiles both modes.

```sh
pixi run mojo run -I src tests/scipy/special/replay.mojo
uv run --no-project --python 3.13 --with numpy==2.5.5 --with scipy==1.18.0 --with mpmath==1.3.0 python tests/scipy/special/compare_backends.py
```
