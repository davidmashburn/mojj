# Float64 logit

`jj.Logit.apply(x)`, `jj.scipy_special_logit(y)`, and the phrase
`scipy.special.logit y` compute natural log odds, `log(x / (1 - x))`,
for real Float64 inputs. Installed Python uses
`jj.prepare("scipy.special.logit A")(A=A)` without SciPy at runtime.

Both signed input zeros produce negative infinity, one produces positive
infinity, and exactly one half produces positive zero. Values outside [0, 1],
including both infinities, produce quiet NaN. NaN inputs produce quiet NaN,
including signaling inputs; payload, sign, floating-point exception flags,
errno, and SciPy warning/error-state behavior are unspecified.

For `x < 0.3` or `x > 0.65`, the kernel calls platform libm `log` on
`x / (1 - x)`. On the closed central interval it computes
`s = 2 * (x - 0.5)` and `log1p(s) - log1p(-s)` through the existing libm
operations. The central form preserves small displacements from one half;
subtracting two logs or rounding the quotient first loses accuracy there.
The algorithm and interval boundaries adapt XSF's
[`logit` in `log_exp.h`](https://github.com/scipy/xsf/blob/f7b85f505a94fd398024478d2e747b01dd2d7a6d/include/xsf/log_exp.h),
at the commit pinned by SciPy 1.18.0. Explicit domain, NaN and midpoint checks
supply Mojj's boundary policy. [Third-party notices](../../../THIRD_PARTY_NOTICES.txt)
retain the XSF BSD-3-Clause license; no unrelated upstream implementation
is vendored. Packaged Mojo output and the Python wheel carry those notices.

Mojo noun mapping preserves Float64 dtype and shape at every rank, including
empty axes, and returns owned storage. The installed boundary accepts rank
zero, one and two Float64 arrays, including read-only, transposed and
negative-stride inputs. It rejects other dtypes and higher ranks, including
empty higher-rank arrays. The verb is monadic and has no axis option.
The append-only shared unary registry assigns logit index 48; exprel remains
46 and softplus remains 47. Expressions retain their composition in descriptions.

`replay.mojo` freezes 64 synthetic binary64 inputs, independent mathematical
references and pinned SciPy 1.18.0 references. Mathematical log odds were
computed from exact integer ratios at 1280 and 1600 binary bits, with the
same rounded Float64 result at both precisions for every finite interior
input in the saved oracle. The offline replay allows at most three
representable Float64 steps from the rounded mathematical reference and,
separately, at most four steps from SciPy. Finite signs must agree; zeros
and infinities require exact bits, and NaNs require quiet classification
without a payload promise. Neither oracle library is imported by the replay.

Frozen cases cover the first subnormals, the normal transition, both sides
of the central interval, immediate neighbors of one half and one, several
ordinary probabilities, out-of-domain inputs, infinities, and quiet/signaling
NaNs. Tests exercise typed and phrase scalars, composition and description,
shape, empty axes, storage ownership, dtype rejection, monadic-only behavior,
and fixed registry indices. Installed tests use the same independent frozen
references on matrices, transposes, negative strides, empty arrays and scalars,
with dtype/rank rejection and an optional live SciPy comparison.

The finite error budgets are sampled validation gates, not a proof over all
binary64 inputs, a correct-rounding promise, or portable bit-exact SciPy parity.
Platform libm can change final bits. Float32, complex inputs, masks, supplied
outputs, and performance are outside this slice. No timings are claimed.

Run the offline replay against source or a precompiled package:

```sh
pixi run mojo run -I src tests/scipy/logit/replay.mojo
pixi run mojo run --fp-mode contract=off -I src tests/scipy/logit/replay.mojo
pixi run package
pixi run mojo run --fp-mode contract=off -I build tests/scipy/logit/replay.mojo
```

The replay is also included in `test-scientific` and `package-scientific-smoke`.
