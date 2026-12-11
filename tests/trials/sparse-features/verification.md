# S4 verification record

Captured at **2026-12-11 04:57:02 UTC** on macOS/Darwin arm64. The isolated
checkout started at `0c83e3c`; the only source additions were this trial
directory. The caller compiled with `-I src` and imports the existing public
`mojj.scipy_sparse_csr_matvec`, not a replacement multiply or installed Python
binding. No core, grammar, ABI or dependency files changed.

| Component | Observed version |
| --- | --- |
| Mojo | `1.1.0 (8189361e)` |
| Pixi | `0.81.0` |
| Oracle Python | `3.13.11` |
| NumPy | `2.5.5` |
| SciPy | `1.18.0` |

## Commands and outcomes

Ran both Mojo build commands and the offline pinned-oracle command shown in
[README.md](README.md), using temporary runner files named `s4-default` and
`s4-contract-off`. Builds exited successfully with no compiler diagnostics.
The JSON stdout of the comparison is retained in [result.json](result.json).

| Runner build | Valid matrix cases | Rejected shape/descriptor cases | Exact output values | Outcome |
| --- | --- | --- | --- | --- |
| default floating-point mode | 12 | 10 | 154 | PASS |
| `--fp-mode contract=off` | 12 | 10 | 154 | PASS |

A separate build with contraction disabled used the published sources at
`835bc85`. All 12 matrices, 10 rejection controls and 154 exact values
reproduced against the pinned SciPy oracle.

Counts are per build, not distinct coverage summed across builds. Every valid
case invokes the local caller twice and checks native input/result independence.
The two empty-vertex cases and the seven-vertex zero-channel case have no output
values, but their two-dimensional shape and native validation path are checked.
Zero channels still validate CSR via a discarded zero-vector matvec. Rejected
descriptors are not passed to SciPy multiplication.

| Scenario | Expected and observed result |
| --- | --- |
| Base seven-vertex graph | All three channels equal the independent hand table and SciPy; duplicate edges contribute separately; isolated target rows are zero. |
| 0, 1, 2 channels; third alone; reordered channels | Exact requested `(7, channels)` shape and matching selected/permuted answers. |
| Vertex and edge storage order | Relabeling both graph axes and feature rows relabels the answer; reversing each row's edge storage retains this exact-integer answer. |
| Isolated features changed | Changing vertices 4 and 6 does not affect any output. |
| Edgeless and empty-vertex graphs | Exact zero matrix or `(0, channels)` result, retaining the feature axis. |
| Invalid dimensions/storage | Negative dimensions, wrong feature row count, and short/long storage are rejected, including zero-channel shape inconsistencies. |
| Corrupt CSR with zero channels | Out-of-range source index and final offset beyond storage are rejected. |
| Ownership and preservation | Native CSR/feature inputs survive repeated calls and result mutation unchanged; one result survives changes to another result and to input features. SciPy buffers and Python fixtures also remain unchanged. |

The runner compares Float64 bits; there is no tolerance. Only small, finite,
integer-valued fixtures are used. The graph always remains three CSR arrays;
dense feature/result storage is intentional.

## Source identity and limits

SHA-256 of the files used in the successful run:

```text
aggregate.mojo: 283972fbfc4d7822f6274553389fc2633a2faac7c4ebc747e5419340aa6b1b12
check.py: bf4792cb2b000761217642eb88ffc3cbbca4df0988a89b33044253c2d3419541
src/mojj/sparse_csr.mojo: 45e009533c8128c80c31c2703908bb86c96b189d246d8e3e3b3acafb70051512
```

Confidence is high in the recorded exact-fixture results. This evidence supports
keeping the caller experimental, without a public batched representation; that
bounded design inference has moderate confidence, not proof for all consumers.
See the README for evidence that could change it.

Existing CSR and NN coverage was inspected, not rerun. No broad core suites,
package smoke tests, installed-wheel tests, benchmarks, Linux execution, sparse
autodiff, nonfinite/random floating-point sweeps, ndarray layout/dtype protocols
or shared-buffer lifetime tests were run. Subprocess fixture transport copies
data; it establishes no Python sparse API or zero-copy behavior. Temporary
compiled runners/build logs were disposable; the commands and result JSON are
the retained evidence.
