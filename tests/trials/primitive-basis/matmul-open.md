# `matmul` and OpenBLAS outside the phrase basis

Companion note for [PRIMITIVE-BASIS.md](../../../docs/PRIMITIVE-BASIS.md). It records why the basis study does not try to derive dyadic `matmul`, and how the [host-operation rule](../../../docs/PRIMITIVE-BASIS-COUNTING.md#host-operations) applies to the Accelerate and OpenBLAS providers behind it.

**Inventory:** [`matmul`](inventory.md#dense-linear-algebra) is `native-only`, as are the typed exports `matmul_native` and `load_openblas_matmul` in the same table. This note does not change those statuses. It explains why no checked-in phrase can reach `trial-linked` for `matmul` under the current [equivalence rule](../../../docs/PRIMITIVE-BASIS-COUNTING.md#equivalence).

## What `matmul` computes

[`matmul`](../../../src/mojj/matmul.mojo) accepts two contiguous rank-two Float64 nouns of shapes `[m,k]` and `[k,n]` and returns a fresh `[m,n]` Float64 matrix. It raises `matmul requires rank-two matrices` for any other rank and `matmul requires Float64 matrices` for Int64 or Boolean input. An empty outer axis gives an empty matrix, and an empty contraction gives zeros.

Which code computes the result depends on the platform and the size of the product:

| Path | Selected by | Summation |
| --- | --- | --- |
| Native Mojo kernel | `matmul_native`, or `matmul` when `m·k·n` is below `40·40·40` or Accelerate is unavailable | Each output starts at `0.0` and adds `a[i,t]·b[t,j]` in ascending `t`, with fixed-size kernels for 2, 3, 4, and 8 and a 32-wide tiled loop otherwise |
| Apple Accelerate DGEMM | `matmul` on macOS at or above the crossover | Provider-defined reduction order, which may fuse multiply-add |
| OpenBLAS DGEMM | Only `provider.matmul(a, b)` after `jj.load_openblas_matmul(library)` in typed Mojo code | Provider-defined; [tests/openblas/README.md](../../openblas/README.md) says results may round differently from native Mojo |

The OpenBLAS provider is opt-in and has no phrase word. Loading it does not change what `A matmul B` dispatches to, and it has no native fallback. [SYNTAX.md](../../../docs/SYNTAX.md) tells users to choose `A matmul B` only "when BLAS-style rounding is acceptable", since its reduction order and last bits can vary by backend.

## Why it is outside the phrase basis

### 1. The target is not one function

A derivation matches its target only when both produce the same dtype, dimensions, and row-major atom bits on every input in the stated domain. Across the dispatch policy, `matmul` has no single set of result bits to match. The same sentence can take the native kernel on one machine and Accelerate on another, and the crossover is a measured constant that can change. A phrase evaluated by `bin/mojj run` follows one fixed reduction order, so it can at best match one backend on the sizes that backend handles. Any count for `matmul` would have to name the backend, the platform, and the size range in its domain, and that describes a property of the host rather than of the phrase.

### 2. The nearest phrase reduces in a different order

The documented phrase-level product is `dot`, spelled `+/ . *` ([SYNTAX.md](../../../docs/SYNTAX.md)). Its `insert` is right-grouped, so for three terms it computes `x0 + (x1 + x2)`. The native kernel computes `((0 + x0) + x1) + x2`. These spot checks, run with `pixi run python3 bin/mojj run` on 2026-12-08 from scratch files that are not checked in, show where the two agree and where they do not:

| Inputs | `A matmul B` | `A dot B` | Match |
| --- | --- | --- | --- |
| `2 3 reshape 1.0 … 6.0` with `3 2 reshape 0.5 … 3.0` | `shape [2, 2] [11.0, 14.0, 24.5, 32.0]` | same line; `A plus insert . times B` also prints it | exact |
| `2 0 reshape 1.0` with `0 3 reshape 1.0` | `shape [2, 3]` of `0.0` | same line | exact |
| `1 3 reshape 1.0 1e16 _1e16` with three ones as a column | `shape [1, 1] [0.0]` | `shape [1, 1] [1.0]` | no: summation order |
| `1 1 reshape _1.0` with `1 1 reshape 0.0` | `shape [1, 1] [0.0]` | `shape [1, 1] [-0.0]` | no: starting from `0.0` erases negative zero |
| Int64 `2 2 reshape 1 2 3 4` with itself | raises `matmul requires Float64 matrices` | `shape [2, 2] [7, 10, 15, 22]` | no: one raises, one succeeds |
| Float64 vector `1.0 2.0 3.0` with itself | raises `matmul requires rank-two matrices` | `14.0` | no: one raises, one succeeds |

The 1e16 sums were written out in full in the scratch file. Restricting the domain to Float64 matrices removes the last two rows. The bit mismatches remain even on small products, where `matmul` always takes the native kernel.

### 3. Repairing the order still leaves signed zero

Floating-point addition gives the same bits when its operands swap, so a right-grouped sum over the reversed contraction axis, `x2 + (x1 + x0)`, matches the native `(x0 + x1) + x2` apart from the leading `0 +`. A spot check confirms this on the cancellation sample:

```text
Ar is reverse rank 1 A
Br is reverse B
Ar dot Br
```

With the 1-by-3 `A` and the column of ones, this prints `shape [1, 1] [0.0]`, the same as `A matmul B`. That leading `0 +` still matters. When every product for an output is `-0.0`, the native kernel returns `0.0` and the phrase returns `-0.0`: with `A` as `1 2 reshape _1.0 _1.0` and `B` as `2 1 reshape 0.0 0.0`, `A matmul B` prints `shape [1, 1] [0.0]` and the reversed phrase prints `shape [1, 1] [-0.0]`. With one term the reversals do nothing, so the signed-zero row above applies unchanged. A phrase that adds a `0.0` term first would also have to keep a zero-length contraction returning zeros. No such phrase was tried.

The repair also bills `reverse`, `rank` (which is `native-only`), and the literal `1`, beside `dot` or `plus`, `insert`, `times`, and the `.` conjunction. Whether the native kernel fuses `av * bv` into the running sum depends on how the runtime was compiled. `bin/mojj run` evaluates through `pixi run mojo repl` without `--fp-mode contract=off`, while `pixi run test-dense` passes that flag, so the two may differ. The trials did not check this, and the samples above have exact products, so they would not detect it.

## Host billing rule

[PRIMITIVE-BASIS-COUNTING.md](../../../docs/PRIMITIVE-BASIS-COUNTING.md#host-operations) treats Mojo or Python code, native sweeps, runners, and typed `mojj` exports without a phrase word as host operations. Host operations are not billed, and they cannot supply any part of a derivation. Applied to matrix products:

- **`matmul` is a phrase word, so it can be a leaf.** A derivation that uses `A matmul B` bills one leaf for the dyadic meaning. The Accelerate or native kernel behind it is not billed separately. Neither is the size policy, because those are how the leaf is implemented, not more leaves. The result still carries the backend dependence described above, so the derivation's domain must say which backend it ran on.
- **`matmul_native`, `load_openblas_matmul`, and `provider.matmul` are host operations.** They have no phrase word, so no `bin/mojj run` trial can use them as leaves or as witness lines. A Mojo program comparing a phrase with them would be a native sweep. That checks a host computation over more inputs, but the leaf count still belongs only to the checked-in phrase.
- **A provider's output cannot enter a derivation.** If host code computes a product with OpenBLAS and passes the result to a phrase, the phrase no longer computes a matrix product. It works on a given matrix and must be counted as that different function, just as a host-supplied index tensor changes what a gather derivation computes.
- **The OpenBLAS library itself is outside the count.** DGEMM is external native code chosen and trusted by the caller. Its configuration check and LP64 guard belong to the provider contract in [tests/openblas/README.md](../../openblas/README.md), not to the phrase basis.

## Verdict

| Question | Answer |
| --- | --- |
| Can dyadic `matmul` be derived with full semantics? | **No.** Its bits depend on backend and size, and no single phrase covers both the native and provider paths. |
| Does `dot` match `matmul` on Float64 matrices? | **Only on values that do not depend on reduction order.** It differs on cancellation and on negative zero, and it succeeds on Int64 and vector inputs where `matmul` raises. |
| Is there a partial phrase for the native path? | **Nearly.** Reversing the contraction axis before `dot` matched the cancellation sample. Signed zero still differs, fused multiply-add was not checked, and no trial is checked in. |
| Does OpenBLAS affect any leaf count? | **No.** It is reachable only from typed host code, so it is not billed and cannot supply any part of a derivation. |

**Suggested next checks**

- Check in a Float64 rank-two trial that compares `matmul_native` semantics with the reversed-contraction `dot` phrase on sizes below the crossover. Record signed zero as its known mismatch, or find a phrase that adds `0.0` first and keeps empty contractions correct.
- Find out whether the runtime that `bin/mojj run` uses fuses multiply-add in the native kernel, and use inexact products in the sample.
- Add the `.` conjunction to the modifier rows in [inventory.md](inventory.md), since any `dot` derivation bills it.
