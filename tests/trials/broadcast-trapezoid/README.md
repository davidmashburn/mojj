# S1 trial: recording lanes with independent clocks

Two power recorders each produce six readings on two channels. Their clocks
are irregular and distinct; the channels within each recording share a clock.
Power has shape `[recording=2, sample=6, channel=2]`. Time has shape `[2,6,1]`,
broadcasting across channels, with sample axis `1` (equivalently `-2`).
This is a synthetic, reproducible caller, not customer data.

| Recording | Time (seconds) | Power, channel 0 (watts) | Power, channel 1 (watts) |
| --- | --- | --- | --- |
| 0 | 0, .125, .5, 1.25, 2, 3 | 3, 4, 6, 5, 4, 9 | 2, 1, 3, 4, 2, 5 |
| 1 | 0, .25, .75, 1.5, 2.25, 3.5 | 2, 3, 1, 5, 6, 4 | 1, 2, 4, 3, 5, 2 |

[trial.mojo](trial.mojo) gathers each lane into owned Float64 vectors and calls
the **existing** `jj.numpy_trapezoid(lane_y, x=lane_x)` or
`jj.scipy_integrate_cumulative_trapezoid(lane_y, lane_x, initial=...)`.
It assembles an independent output noun in the original axis order. There is
no new integration kernel, public API, phrase, binding or configuration change.
The existing whole-array coordinate calls continue to require a shared vector;
[replay.mojo](replay.mojo) verifies their rejection of the shaped time noun.

## Investigated SciPy behavior

The S1 row of `origin/project-planning:plans/work-packages.md` separates
broadcastable coordinates from the existing shared-vector support.
[result.json](result.json) identifies that planning revision, the implementation
base and tested source checksums. Before choosing this trial's contract, the
installed SciPy 1.18.0 `integrate/_quadrature.py` was inspected and its two calls
were probed. [check.py](check.py) reruns 18 shape probes and asserts both oracle
versions and the exact source SHA-256:

```text
NumPy 2.5.5 / SciPy 1.18.0
350828fd4e972e0d291ae252ce9fcb6c77dd70dae6989e9a80247be4e03091a0
```

For `y.shape == (2,4,3)` and `axis=1`, the following are **observations of this
SciPy version**, not a general broadcasting rule inferred from its docstring.
Raw output shapes, values and errors are retained in the result file.

| Coordinate shape or case | SciPy total | SciPy cumulative, without initial |
| --- | --- | --- |
| `(4,)` | Accept; shape `(2,3)` | Accept; shape `(2,3,3)` |
| `(1,4,1)`, `(2,4,1)`, `(1,4,3)`, `(2,4,3)` | Accept; shape `(2,3)` | Accept; shape `(2,3,3)` |
| Lower rank `(4,1)` | Accept after broadcasting into `y` | Reject: neither vector nor same rank |
| Higher rank `(1,2,4,3)` | Reject | Reject |
| Scalar, or sample dimension one `(2,1,3)` | Accept; constant coordinates give zero | Reject |
| Two-point vector `(2,)` | Accept; its single difference broadcasts over all three intervals | Reject: wrong number of differences |
| Vector `(3,)`, or shaped sample dimension two/five | Reject | Reject |
| Incompatible channel dimension `(2,4,2)` | Reject | Reject |
| `y=(1,4,3)`, `x=(2,4,3)` | Reject: cannot broadcast into fixed `y` | **Accept and expand lanes**; output `(2,3,3)` |
| `y=(2,1,3)`, empty coordinate vector | Accept; zero totals `(2,3)` | Accept; empty output `(2,0,3)` |
| `y=(2,0,3)`, empty coordinate vector | Accept; zero totals `(2,3)` | Reject: no samples |
| `y=(0,4,3)`, `x=(1,4,1)` | Accept; `(0,3)` | Accept; `(0,3,3)` |

SciPy total special-cases vector differences; otherwise it broadcasts `x` to
`y.shape` before differencing. Cumulative integration checks coordinate **rank**
and difference count, then multiplies broadcastable differences and ordinate
panels. Thus its “same as y” rank check does not require identical extents or
preserve the number of lanes. The two functions do not share one coordinate
acceptance contract. Existing Mojj cumulative integration also accepts an empty
coordinate vector for one sample, because it checks difference count.

## Bounded trial contract

`integrate(y, x, Rule.TOTAL/PREFIX/PREFIX_ZERO, axis=-1)` is local to this trial.

| Condition | Trial behavior |
| --- | --- |
| Operands | Well-formed owned Float64 nouns; `y` has rank 1–3. Operands are borrowed, with no mutation. |
| Axis | Signed, within `[-rank, rank)`; output preserves the order of all other dimensions. |
| Vector coordinates | Exactly one coordinate per sample, shared across all lanes. |
| Shaped coordinates | Same rank as `y`; exact selected-axis sample count. Every other extent equals `y`'s extent or is one. Broadcast into existing lanes only. |
| Coordinate order | Use supplied order, including decreasing, repeated and nonmonotone values; never sort. |
| Total | Remove the selected axis. Zero or one sample gives zero per lane. |
| Prefix | Replace the axis extent by `n-1`; reject `n=0`, even with zero lanes. |
| Prefix with zero | Replace the axis extent by `n`, prepend zero; reject `n=0`. No arbitrary initial-value option. |
| Zero lanes | Preserve every output extent, with no elements or lane calls. Validate coordinates even when there are no lanes. |
| Ownership | Independently owned output and copied temporary lanes. Inputs and separate outputs remain independent under mutation. |
| Errors | Reject rank, axis, sample-count, lane-broadcast, dtype, malformed-storage and shape-byte-overflow violations before gathering. |

The exact-count rule rejects SciPy total's scalar/lower-rank/sample-singleton
conveniences and two-point-vector broadcasting. It also rejects the empty
coordinate vector for a singleton sample accepted by SciPy and current Mojj
cumulative integration. The fixed-lane rule rejects SciPy cumulative's lane
expansion. These are deliberate trial restrictions, not fixes to public calls.
No new exceptional-value policy is implemented; nonfinite and extreme-magnitude
coverage is outside this experiment apart from the finite cancellation witness.

## Values, shapes and genuine differences

The recording's total shape is `[2,2]`, with joules
`[[261/16,149/16],[57/4,95/8]]`, or
`[[16.3125,9.3125],[14.25,11.875]]`. Cumulative shapes are `[2,5,2]` without
an initial value and `[2,6,2]` with zero. Every prefix, total and complete shape
matches SciPy and the independent elementary oracle for this recording.
The result file retains every recording output and its exact rational value.

Using the ordinary shared vector from recording 0 on the whole batch instead
produces `[[16.3125,9.3125],[12.4375,10.4375]]`. That call is valid, but it uses
the wrong clock for recording 1. The caller benefit is expressing independent
recording clocks once while reusing each clock across its channels, without
silently replacing them with a common sample grid or duplicating clocks into a
full `[2,6,2]` array. The local adapter still copies the clock into each lane.

The elementary oracle integrates each linear segment exactly using Python
`Fraction`, indexing coordinates directly without SciPy or NumPy broadcasting.
Small dyadic fixtures make the full computation exactly representable in
Float64. Checks require exact rational equality, SciPy numeric equality, dtype,
rank, complete extents and element counts; they do not claim signed-zero parity.
Three negative controls prove that right values with the wrong dtype, rank or
shape fail the decoder. Native ownership checks compare input/output bits.

One cancellation witness intentionally lies outside exact parity. Its 1,024
panels per lane are `[1e16, 1, ..., 1, -1e16]`, with 1,022 ones. For the
strided sample axis of `[1,1025,2]`:

| Evaluation | Total / final prefix per channel | Exact value | Absolute error |
| --- | --- | --- | --- |
| Mojj per-lane total, pairwise | 1008 | 1022 | 14 |
| SciPy shaped total, strided axis | 0 | 1022 | 1022 |
| Mojj and SciPy sequential cumulative, either initial mode | 0 | 1022 | 1022 |

The pinned SciPy contiguous single-lane total also returns 1008. The retained
replay asserts that control and the full cumulative outputs against SciPy,
and the displayed final values and exact errors separately. This is a
summation-order difference, not a coordinate-broadcasting failure. It shows
why a total need not equal the final prefix. No bit-exact equivalence or general
numerical-accuracy advantage is claimed for the lane adapter.

## Reproduce and decision

From the repository root, using the pinned Mojo 1.1.0 toolchain:

```sh
pixi run --frozen mojo run --fp-mode contract=off -I src tests/trials/broadcast-trapezoid/replay.mojo
uv run --offline --no-project --python 3.13 \
  --with numpy==2.5.5 --with scipy==1.18.0 \
  python tests/trials/broadcast-trapezoid/check.py \
  --output tests/trials/broadcast-trapezoid/result.json
```

The first command runs native controls and prints the caller result. The second
probes SciPy, builds both strict and default-contraction executables in a
temporary directory, runs native controls and replays all cases, and writes
evidence only after every assertion passes. It requires the pinned wheels in
the uv cache for offline use; omitting `--offline` permits downloading them.
Temporary executables are automatically removed. No dependency files change.

**Keep this as a trial; it does not yet warrant a public change.** Confidence is
high that the stated recording is expressible with current typed calls, and
moderate that callers would prefer this exact fixed-lane contract. The concrete
benefit is centralizing clock selection and shape assembly; there is no new
quadrature capability. A second consumer needing these shapes, evidence favoring
SciPy's broader acceptance behavior, or measurements showing the copies matter
would change that assessment. No performance, automatic-optimization or
allocation-cost claim is made. See [verification.md](verification.md) for the
coverage reconciliation and skipped checks.
