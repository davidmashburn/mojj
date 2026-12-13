# NumPy average and mean comparison controls

Retain `NUMPY_AVERAGE/M`, `NUMPY_AVERAGE/D` and `NUMPY_MEAN/M` under the
phrase counting rules. The unweighted average wrapper validates the owned
Float64 layout, calls the same mean kernel and checks the result length.
The native fixtures compare bits on the common accepted domain around
contiguous pairwise boundaries, on strided lanes and for signed zero.

- **Explicit axis.** A Float64 noun with shape `[0,0]` and axis `0` gives
  mean shape `[0]`, while average raises on the empty output. With typed
  `keepdims=True`, mean gives `[1,0]` and average still raises. Rank two
  and zero atoms attain the minimum for this explicit-axis failure. Rank
  zero rejects explicit axes and a rank-one empty reduces to one NaN lane.
  Shape `[1,0]` also distinguishes the verbs. Shape `[0,1]` gives both one
  NaN lane.
- **Bare admission.** Bare mean returns `1.0` on a one-atom all-ones shape
  at rank 65. Average accepts rank 64 and rejects rank 65. Bare mean also
  returns NaN on shape `[0, Int.MAX // 8 + 1]`, where average rejects the
  byte product of nonzero extents. Both accept ordinary bare empty nouns.
- **Weighted dyad.** `numpy.average` applies Float64 weights. It supports
  full-shape weights and axis-vector weights with an explicit axis. The
  [native fixture](numpy-average-mean.mojo) checks the weighted results,
  missing axis, zero weight sum and NumPy mean's unsupported dyad.
- **Context.** Bare mean after parsed `numpy.absolute` or `scipy.entropy`
  is eligible for mapped reduction. Average and explicit-axis mean are
  excluded by the consumer check. The absolute composition in the native
  fixture reproduces the average layout rejection at rank 65. Runtime
  fallback is possible for scalar and conflicting-NaN cases. The parsed
  unary entropy accepts rank 65 in the independent probe, whereas typed
  entropy has its own layout guard.

The [ledger](phrase-ledger/outputs/ledger.md#numpy-average-comparison-controls)
bills the parser forms by valence. A literal axis adds its valence-specific
Axis leaf and one literal. Axis `0` is Bool scalar zero and `_1` is Int64
scalar minus one. The two fixed-axis mean M forms share four leaves in total.
Rank 2 adds its valence-specific Rank leaf and the Int64 scalar `2`.
These comparison bills do not enter the recipe union or reduce the basis.

## Reproduction

```sh
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/numpy-average-mean.mojo
python3 -B tests/trials/primitive-basis/phrase-ledger/ledger.py --check
```

The native executable covers the explicit-axis, bare, weighted, rank,
derivative and absolute-mapping controls. The separate [.mojj
fixture](numpy-average-mean.mojj) contains five accepted comparison blocks
with ten displayed results. Independent review replayed those session calls
in an AOT executable and checked all ten displays. The standard REPL runner
timed out during that review.
