# S4: sparse graph feature pullback

Planning source `9d6b4c2`, [work-packages S4](https://github.com/davidmashburn/mojj/blob/9d6b4c2/plans/work-packages.md),
asks for a real transposition caller before extending the sparse representation.
This bounded follow-on to [sparse-features](../sparse-features/README.md) trains
source features through a fixed weighted directed graph. The candidate uses the
shipped `mojj.scipy_sparse_csr_matvec`; only a trial-local owned CSR transpose
and row-major feature-column adapter are added. It never builds dense adjacency.

## When training needs the transpose

The graph convention remains `A[target, source]`. With `T` targets, `S` sources,
and `C` channels, the forward layer is `Y = A X`, with shapes `(T, S)`, `(S, C)`
and `(T, C)`, respectively. For fixed graph weights and a squared-error loss:

```text
L = 1/2 sum((Y - target)^2)
G = dL/dY = Y - target                   # target-by-channel cotangent
dL/dX = A.T G                           # source-by-channel cotangent
X_next = X - (1/64) * dL/dX
```

For each stored edge `(target=t, source=s, weight=w)`, the forward contribution
is `Y[t, c] += w * X[s, c]`; reverse accumulation is `dX[s, c] += w * G[t, c]`.
The reverse RHS is the downstream cotangent, not the input features. Rectangular
axes make substituting `A G` dimensionally invalid; an asymmetric square graph
makes that substitution legal but wrong. `feature_training_step` in
[pullback.mojo](pullback.mojo) forms the loss residual, applies the transpose,
and returns fresh updated source features. The driver applies the original
graph to those updated features as well.

This backward operation is needed when learning `X` (such as source embeddings)
or propagating through `X` to an upstream model. A graph used only for frozen
preprocessing does not need it merely to train downstream weights. This is an
explicit author-supplied VJP, not Mojj sparse autodiff or a registered rule.
Graph weights, topology, normalization, and activations are fixed here.

## Existing callers inspected

- The [forward feature trial](../sparse-features/aggregate.mojo) extracts each
  column for the shipped matvec and reassembles a row-major result, but assumes
  a square graph. Its [checker](../sparse-features/check.py) supplies the same
  seven-node fixture, exact-bit comparisons, and private wire helpers reused
  here. Mojo includes its transport helpers via `-I tests/trials/sparse-features`.
- [CSR source](../../../src/mojj/sparse_csr.mojo) and
  [replay](../../scipy/csr/replay.mojo) establish validation, logical entry
  count, retained duplicates/unsorted entries, trailing storage, and fresh
  matvec results. There is no transpose flag on the shipped matvec.
- The [XOR caller](../xor-network/xor.mojo) already differentiates dense layers
  and checks finite differences. The [array-rule trial](../array-pullback-rule/README.md)
  pairs a dense forward operation with a supplied VJP. Neither covers this
  sparse graph backward layout or its source/target orientation.

These comparisons were source inspection. Those suites were not rerun.

## Independent checks and controls

[check.py](check.py) imports the checked-in forward fixture without altering it.
An independent literal edge list drives direct forward/reverse accumulation;
it never traverses the candidate's CSR transpose. The base forward result also
matches the previous hand table. The signed three-channel seed and hand reverse
answer are:

| Node | Incoming cotangent `G` | Source cotangent `A.T G` |
| --- | --- | --- |
| 0 | `(2, -1, 3)` | `(2, 16, -19)` |
| 1 | `(-4, 5, -2)` | `(4, -3, 5)` |
| 2 | `(1, 3, -5)` | `(5, -5, -7)` |
| 3 | `(-2, 4, 1)` | `(6, -3, 9)` |
| 4 | `(7, -3, 2)` | `(0, 0, 0)` |
| 5 | `(3, -2, 4)` | `(-3, 2, -4)` |
| 6 | `(-6, 1, 5)` | `(0, 0, 0)` |

The source formulas are `[4G2+G3, -G0+2G5, G2-2G3, 3G0, 0, -G5, 0]`.
Source 1 receives a nonzero gradient despite having no incoming graph row;
isolated sources 4 and 6 receive zero. Signed seeds at empty target rows cannot
affect source gradients.

For every valid case, the checker compares native forward, pullback, update,
and updated forward results with direct edge accumulation and pinned SciPy
`csr_array @ X` / `csr_array.T @ G`. It checks every logical transpose value,
index and offset, including duplicate/zero retention and stable scatter order.
It also checks the adjoint identity `<A X, G> = <X, A.T G>` using native outputs.
For the square and both rectangular fixtures, central finite differences of an
edge-only squared-error loss check every source-feature coordinate. The fixed
synthetic training targets are constructed in Python as `edge_forward(X) - G`;
native training recomputes the residual from those targets. No oracle gradient
is supplied to the training step.

Fixtures include both `(T, S) = (5, 7)` and `(7, 5)`, repeated/unsorted directed
edges, reversed row storage, explicit zeros, ignored trailing storage containing
an invalid index, 0/1/2/3 channels, reordered channels, negated seeds, empty rows,
isolated features, an edgeless graph, zero sources, zero targets and zero nodes.
Negative dimensions, row mismatches, short/long storage, corrupt offsets and
columns are rejected, including controls with zero channels. Invalid CSR is
never passed to SciPy multiplication.

The wrong-orientation control obtains `A G` from a real native forward call on
the asymmetric square graph and requires both an answer mismatch and a failed
adjoint identity. Training must strictly lower loss when the fixture's gradient
is nonzero. Empty/edgeless/zero-channel cases with zero gradient must retain the
features and loss exactly; unreachable target residuals may remain nonzero.

All selected products, sums, updates and finite-difference probes are small
integers or dyadic Float64 values. Outputs are compared by bits; there is no
numerical tolerance and no claim about arbitrary floating-point parity.

## Layout, ownership and costs

`OwnedTranspose` first validates the original CSR with one discarded zero-RHS
shipped matvec. It counts entries by original source, prefix-sums the counts,
then stably scatters entries while scanning original targets in order. Its rows
are original sources; its columns are original targets. It copies the logical
`E = indptr[T]` entries only, without coalescing duplicates. Trailing storage is
ignored just as in the shipped kernel. Transpose construction is `O(T + S + E)`.

The transpose retains `E` Float64 weights, `E` machine-Int target indices and
`S+1` machine-Int row offsets. On the tested 64-bit toolchain this is
`8 * (2E + S + 1)` bytes of logical element payload (208 bytes for the nine-edge,
seven-source base graph), excluding List headers, spare capacity and allocator
overhead. Construction additionally uses an `S+1`-Int cursor copy and the
validation call's zero vector/output. These are structural counts, not measured
allocations or peak memory.

Features, cotangents and outputs are dense row-major buffers. Each nonempty
channel call copies a length-`T` cotangent into a vector, receives a fresh
length-`S` matvec result, and assembles a fresh `(S, C)` buffer. This entails
`C` matvec calls and their repeated CSR validation, plus column-copy/assembly
work `O(C * (T + S))`. Zero channels still validate via one zero-vector matvec.
The trial trainer also allocates residual and updated-feature buffers. There
are no measurements of speed, allocations or memory, and no fused-kernel claim.

Native checks cover bit-preserved original buffers, repeated calls, independent
results, and mutation of all three original CSR arrays after transpose creation.
The snapshot remains usable and unchanged; subsequent feature/seed/target
mutation cannot alter earlier outputs. Python fixture bytes and SciPy inputs
are checked separately. The private subprocess protocol copies everything and
tests no shared Python/Mojo buffer lifetime or zero-copy ABI.

The caller must keep the forward graph and its transpose snapshot consistent.
Changing graph weights/topology requires rebuilding the snapshot. This local
type provides no cache invalidation, concurrency policy or public encapsulation
guarantee. Whether a public API should expose an owned transpose, a CSR/CSC view,
a transpose mode, batched matmat, or caller-managed caching remains undecided.
This caller establishes a concrete transpose need; it does not establish that a
new public sparse type is necessary. A second caller or measured reuse/copy costs
could change that decision.

## Reproduce from the repository root

Use the Mojo version pinned in `pixi.toml` and an existing oracle environment
with exactly NumPy 2.5.5 / SciPy 1.18.0. The offline command below reuses cached
packages and fails if unavailable. It does not edit dependency declarations.

```sh
trial_tmp="$(mktemp -d)"
trap 'rm -rf "$trial_tmp"' EXIT
pixi run mojo --version
pixi run mojo build -I src -I tests/trials/sparse-features \
  tests/trials/sparse-graph-pullback/pullback.mojo -o "$trial_tmp/s4-pullback-default"
pixi run mojo build --fp-mode contract=off -I src -I tests/trials/sparse-features \
  tests/trials/sparse-graph-pullback/pullback.mojo -o "$trial_tmp/s4-pullback-contract-off"
PYTHONDONTWRITEBYTECODE=1 uv run --offline --no-project --python 3.13 \
  --with numpy==2.5.5 --with scipy==1.18.0 \
  python -B tests/trials/sparse-graph-pullback/check.py \
  "$trial_tmp/s4-pullback-default" "$trial_tmp/s4-pullback-contract-off"
```

The checker exits nonzero on any failure and prints JSON containing timestamp,
versions, exact case inventories, per-runner counts, controls and source hashes
with repository-relative paths. See [verification.md](verification.md) and
[result.json](result.json) for the retained run. Focused native builds/checks
only: no broad test/demo/package suites, benchmark, installed-package, Linux,
large-graph, nonfinite, general-dtype/layout, complex-adjoint, graph-weight
gradient or sparse-autodiff checks are claimed.
