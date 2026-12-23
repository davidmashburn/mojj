# Two tail policies for the normal log CDF

A single Float64 result cannot match both the mathematical log Φ(x) and
SciPy 1.18.0 at every classification boundary. The original simultaneous
acceptance criterion fails on **662 of 28,623 input words**. SciPy clips
661 negative tails to negative zero early and returns negative infinity
once where the rounded mathematical result is finite.

| x | Mathematical Float64 | SciPy 1.18.0 |
| --- | --- | --- |
| 38 | `-0x0.00000037b23b8p-1022` | −0 |
| `-0x1.6a09e667f3bccp+512` | `-0x1.ffffffffffffep+1023` | −∞ |

The [probe](probe.mojo) evaluates both choices separately. If a caller
requires SciPy classification, the clipped variant follows the precedent
of [ndtr and erfc](../../scipy/special/README.md). Use the unclipped
result when retaining representable tail probabilities is essential.
Neither is a public word. No throughput comparison or distribution-wide
accuracy guarantee follows from this experiment.

## Reproduce

Run from the repository root with the locked Mojo toolchain and uv.

```sh
uv run --no-project --python 3.13 --with numpy==2.5.5 --with scipy==1.18.0 \
  --with mpmath==1.3.0 python -B tests/trials/normal-log-cdf/check.py
```

[check.py](check.py) reconstructs the archived sweep, verifies its
SHA-256 over sorted big-endian input words, and builds in a temporary
directory. It prints source and executable hashes, compiler version,
platform and results. Each compiled probe consumes signed decimal bit
patterns and returns two unsigned result words per input.

## Evaluation

For a = |x| below 8, expand Q(a) = exp(a²/2) Φ(−a) about the next anchor
b in 1, 2, 4, 8. With h = b − a the derivative with respect to h is
φ(0) − (b − h)Q. Thus the coefficients obey
k c[k] = c[k−2] − b c[k−1] after the first two terms.
[The generator](coefficients.py) compares rounded coefficients at 120
and 200 decimal digits. It stops at a term below 10⁻²¹ at the widest h
in each interval. This is a heuristic. Horner evaluation uses fused
multiply-adds on nonnegative terms. A second exponential accounts for
the residual of the rounded product −a²/2.

For larger magnitudes use 26 levels of the
[Laplace continued fraction](https://dlmf.nist.gov/7.9#E1) for the
Gaussian Mills ratio. On the negative side, take logs before the
exponential can underflow. On the positive side, apply `log1p` to the
negated tail. Shift the exponent by 512 only below −512 so the shift
is exact and the final product can round directly into the subnormal
range. The clipped variant also checks the rounded erfc argument and its
square, following [SciPy's implementation](https://github.com/scipy/xsf/blob/f7b85f505a94fd398024478d2e747b01dd2d7a6d/include/xsf/stats.h).

## Reference and results

For the unclipped policy, compare 100 and 180 decimal digit evaluations
of log-erfc or log1p of the negative tail. Below −16, bracket the Mills
ratio with consecutive [asymptotic sums](https://dlmf.nist.gov/7.12#E1)
and require the resulting log bounds to round alike. For positive inputs
at least 40 the tail is below half a Float64 subnormal unit.

For subnormal results round once in units of 2⁻¹⁰⁷⁴. Converting the
high-precision result through a rounded significand can double round.
For example, at 37.51937934714451 the last hexadecimal digits should
be `ad9`, one step from the archived `ada`. Independent 90-digit Decimal
bounds check every point in [37.5, 40), including all 36 changed
reference words. Two successive Mills sums through terms 17 and 18
bracket the tail p. Widen each side by 10⁻⁴⁵ subnormal units for
arithmetic error and the log correction, since
0 ≤ −log(1−p) − p ≤ p²/(1−p) and p < 5 × 10⁻³⁰⁸ here.
The sweep contains 1,724 such inputs and the held-out sample adds 91.

Require signed zeros and infinities exactly, quiet NaNs without a payload
promise, and nonpositive, nondecreasing results. Finite nonzero results
must be within eight representable steps of the selected reference.
The SciPy comparison also accepts relative error at most 3.5 × 10⁻¹³.

| Sample | Unclipped maximum steps | Clipped maximum steps vs SciPy | Maximum relative difference vs SciPy |
| --- | ---: | ---: | ---: |
| Original 28,623 words, both hosts | 4 | 2,028 | 2.519 × 10⁻¹³ |
| Held-out 8,192 values, macOS arm64 | 4 | 2,016 | 2.362 × 10⁻¹³ |
| Held-out 8,192 values, emulated Linux x86-64 | 4 | 2,013 | 2.360 × 10⁻¹³ |

Relative differences are rounded up. Both the default and contraction-off
builds used Mojo 1.1.0. On each host, both policies also passed order,
sign and finiteness checks on 514,797 neighborhood inputs. The
[adjacent-pair check](adjacent.mojo) separately checks the unclipped
ordering on eight million signed pairs. These extra order checks have
no high-precision accuracy assertion. Native Linux remains unverified.

## Should the order check use a prepared gather?

Keep ordinary indexing here. To check that the log CDF never decreases,
sort the inputs, discard the NaN inputs and compare the outputs at
neighboring positions. This gives a real mixed-dtype use of
`A numpy.take B`. A holds 28,623 Float64 results from the clipped Mojo
probe. B holds 28,424 Int64 positions for each side of the comparison.
The probe passed. For comparison, the pinned SciPy build had six local
decreases near ±1 on this Mac. At consecutive inputs
`-0x1.fffffffffffd7p-1` and `-0x1.fffffffffffd6p-1` its result fell
three Float64 steps. Tail classification and monotonicity are separate
checks.

[The timing trial](take_order.py) builds and installs two wheels in
temporary directories. The second skips just the five-byte flat-take
shortcut. The ordinary interpreter then materializes both input nouns
before gathering. The harness verifies distinct native function
addresses, exact output bits, independent ownership and unchanged
inputs. Both routes detect an injected reversal. Run this from the root.

```sh
pixi run --locked uv run --no-project --python 3.13 --with numpy==2.5.5 \
  --with scipy==1.18.0 --with mpmath==1.3.0 python -B tests/trials/normal-log-cdf/take_order.py
```

[Two runs](take-order.jsonl) on an M4 with CPython 3.13.11, Mojo 1.1.0
and macOS 27.2.1 used fresh wheels each time. Each row contains 24 blocks.
Each block times 64 checks per route, rotating through all six orders
four times. The file stores block nanoseconds in borrowing, copying and
ordinary NumPy indexing order. Below are median microseconds per check.

| Run | Indices | Borrow | Copy | Index | Borrow faster than copy |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | Contiguous | 293.5 | 319.5 | 40.6 | 23/24 |
| 1 | Negative stride | 297.1 | 342.8 | 40.7 | 24/24 |
| 2 | Contiguous | 320.6 | 371.1 | 47.4 | 23/24 |
| 2 | Negative stride | 346.9 | 379.8 | 47.9 | 20/24 |

The timed operation includes two gathers, comparison and finding any
violations. Sorting, compilation, preparation and constructing the
negative-stride view happen outside timing. The two Mojj routes also
differ in interpreter dispatch and validation. The paired median
copy/borrow ratios ranged from 1.13 to 1.15 under concurrent load.
Ordinary indexing won every block. These observations cover this caller
and do not isolate copy time.

Across both calls per check, borrowing avoids 912,752 input payload bytes
in native nouns. The Python adapter copies zero bytes for contiguous
indices and 454,784 for reversed storage holding the same logical order.
Each Mojj path still produces 454,784 bytes of native gather output and
copies those into 454,784 bytes of owned NumPy results. These totals
follow from sizes and adapter pointer checks. They exclude metadata,
comparison masks and allocator overhead and do not measure peak memory.
