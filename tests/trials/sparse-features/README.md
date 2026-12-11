# S4: sparse graph aggregation of vertex features

This bounded trial asks whether a concrete caller needs a public batched sparse
representation. A weighted directed graph combines a few feature channels per
vertex: `Y[target, channel] = sum(weight * X[source, channel])` over stored edges
in that target's CSR row. [aggregate.mojo](aggregate.mojo) extracts each dense
feature column and calls the existing public Mojj `scipy_sparse_csr_matvec`.
It reassembles a row-major `(vertices, channels)` result. This is a local
experimental caller, not a new sparse primitive, grammar feature, ABI or Python
sparse binding. No graph is densified.

## Coverage checked before implementation

- [CSR replay](../../scipy/csr/replay.mojo) already checks duplicates, unsorted
  entries, empty rows, two RHS vectors using the same buffers, floating-point
  storage order, exceptional values, empty dimensions and invalid descriptors.
- [CSR differential](../../scipy/csr/differential.mojo) and its
  [holdout](../../scipy/csr/holdout.py) compare individual vectors with pinned
  SciPy and a structural model, including a larger sparse operator.
- The shipped [neural step](../../../examples/algorithms/neural_step.mojj),
  [XOR layers](../../../examples/algorithms/xor/layers.mojj) and
  [XOR gradient trial](../xor-network/xor.mojo) use dense dot/matmul operations.
  The latter already tests distinct dense axes and training gradients.

The new coverage is **sparse vertex-by-channel aggregation**, column extraction
and assembly, graph relabeling, independent channel selection/order, a zero-width
feature matrix, and ownership controls around repeated real Mojj calls. Basic
CSR semantics and dense NN batching alone are not new coverage. This comparison
was source inspection; it did not rerun the existing CSR or NN suites.

## Exact graph and independent answer

Seven vertices have three distinct feature channels. Vertices 4 and 6 have no
incoming or outgoing stored edges. Vertex 1 has no incoming edges but contributes
to other vertices. Self-edges at 2 and 5 are intentional. `A[target, source]`
specifies direction; no normalization or activation is applied.

| Target | Stored `(source, weight)` in order | Feature row `X` | Hand-calculated `Y` |
| --- | --- | --- | --- |
| 0 | `(3, 2), (1, -1), (3, 1)` | `(1, 10, -2)` | `3 X3 - X1 = (13, 3, -19)` |
| 1 | empty | `(2, -3, 7)` | `(0, 0, 0)` |
| 2 | `(0, 4), (2, 1)` | `(-1, 4, 8)` | `4 X0 + X2 = (3, 44, 0)` |
| 3 | `(2, -2), (0, 1)` | `(5, 0, -4)` | `X0 - 2 X2 = (3, 2, -18)` |
| 4 | empty | `(11, 13, 17)` | `(0, 0, 0)` |
| 5 | `(1, 2), (5, -1)` | `(3, -2, 6)` | `2 X1 - X5 = (1, -4, 8)` |
| 6 | empty | `(19, 23, 29)` | `(0, 0, 0)` |

The graph stores nine entries. The duplicate source 3 in row 0 is retained, and
several rows have unsorted sources. The expected table is literal fixture data,
independent of both CSR traversals. Small integers keep products and partial
sums exactly representable in Float64, so every shape, dtype and output bit must
match; there is no numerical tolerance or FMA-dependent oracle adjustment.

[check.py](check.py) compares pinned SciPy `csr_array @ feature_matrix` with the
hand answer, then compares native Mojj output with that answer. It also checks:

- Feature counts 0, 1, 2 and 3; the third channel alone; reordered channels.
- Vertex relabeling on **both** graph axes and feature rows, including moving
  empty rows; reversed edge storage within rows; changed features at isolated
  vertices; a wholly edgeless graph; zero vertices with 0 or 3 channels.
- Rejection of negative dimensions, wrong vertex/feature row counts, short or
  long feature storage, and corrupt CSR columns/offsets even with zero channels.
- Native input preservation at the bit level for weights/features and exactly
  for indices/offsets; repeatable calls; changing one result does not affect the
  next result or inputs, and changing input features does not affect a past
  result. SciPy buffers and Python fixture bytes are checked separately.

The private test protocol carries explicit two-dimensional shape metadata and
Float64 bits across a subprocess boundary. It necessarily copies; it tests no
shared NumPy/Mojo buffer lifetime or zero-copy interface. Only feature and output
matrices are dense. Graph relabeling traverses CSR slices without a dense graph.

## Reproduce from the repository root

Use the toolchain pinned in `pixi.toml` and an existing oracle environment with
exactly NumPy 2.5.5 and SciPy 1.18.0. No dependency declarations change. This
offline command reuses cached oracle packages; it fails if they are unavailable.
Alternatively run `check.py` with an existing Python containing those versions.

```sh
trial_tmp="$(mktemp -d)"
trap 'rm -rf "$trial_tmp"' EXIT
pixi run mojo --version
pixi run mojo build -I src tests/trials/sparse-features/aggregate.mojo \
  -o "$trial_tmp/s4-default"
pixi run mojo build --fp-mode contract=off -I src \
  tests/trials/sparse-features/aggregate.mojo -o "$trial_tmp/s4-contract-off"
uv run --offline --no-project --python 3.13 \
  --with numpy==2.5.5 --with scipy==1.18.0 \
  python tests/trials/sparse-features/check.py \
  "$trial_tmp/s4-default" "$trial_tmp/s4-contract-off"
```

The driver prints JSON with capture time, oracle versions, case names and counts
per compiled runner. A failed assertion or subprocess fails the command. See
[verification.md](verification.md) for the recorded run and limits.

## Representation decision

**This caller does not require a public batched representation.** For this small,
fixed graph and few channels, ordinary row-major feature storage plus repeated
existing matvec calls expresses the operation. Explicit shape metadata matters,
especially for `(vertices, 0)`, but the experiment can keep it local. A zero-channel
call validates CSR using one discarded zero-vector matvec; other calls use one
matvec per channel. Column extraction, output assembly and repeated validation
remain the caller's responsibilities.

Confidence is high for this fixture's correctness and moderate for the bounded
API conclusion. Evidence that could change the latter includes a second real
caller with incompatible layout/ownership needs or measurements showing these
copies or repeated calls matter. This trial establishes no speed, allocation,
peak-memory or optimization advantage and does not evaluate a fused batched
kernel. Large graphs/channel counts, general floating-point parity, nonfinite
values, arbitrary ndarray layouts/dtypes, autodiff, graph training and installed
Python/package interoperability remain outside its scope.
