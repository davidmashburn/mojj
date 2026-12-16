# Append insert changes the folded cell shape

Public `append insert` supplies a concrete boundary for the scalar-lane
reduction models. Native `Insert[RavelAppend]` folds whole cells. The unchanged
[whole-cell lowering](../reduction-lowering/lowering.mojo) matches native on all
13 fixtures here; the unchanged [lane models](../reduction-reference/models.mojo)
cannot represent several results. This extends beyond those models' stated
atomic-dyad domain, so it does not invalidate their existing scoped results.
[Executable fixtures](checks.mojo)

The public spelling is exercised directly by
`Expr["append insert i.2 3"].value()`. `RavelAppend` is the public array verb
behind append/comma. Its dyad adds the leading extents, takes the maximum of
trailing extents, and promotes dtype as needed. Native insert is a strict right
fold, so each intermediate appended noun becomes the next right argument.

All shapes and atom sequences below are asserted, as are dtype and exact
Float64 bits. A shape `()` is a scalar. Matrix inputs use row-major atom order.
`scalar error` means the exact diagnostic
`atomic verb must return a scalar per cell`; `identity error` means
`Insert identity is unsupported for this verb`.

| Source and reduced axis | Native and unchanged lowering | Both unchanged lane models |
| --- | --- | --- |
| Int `(2,3)`, atoms `0 1 2 3 4 5`, axis 0 | Int `(6)`, `0 1 2 3 4 5` | scalar error |
| Int `(3)`, `10 20 30`, axis 0 | Int `(3)`, `10 20 30` | scalar error |
| Int `(2,3)`, atoms `0 1 2 3 4 5`, axis 1 | Int `(6)`, `0 3 1 4 2 5` | scalar error |
| Int `(1,3)`, `0 1 2`, axis 0 | Int `(3)`, `0 1 2` | same |
| Int `(1)`, `7`, axis 0 | Int `()`, `7` | same |
| Float64 scalar `-0.0` | Float64 `()`, original sign bit | same |
| Int `(2,0)`, axis 0 | Int `(0)`, no atoms | same |
| Bool `(3,2,0)`, axis 0 | Bool `(6,0)`, no atoms | Bool `(2,0)`, no atoms |
| Bool `(1,2,0)`, axis 0 | Bool `(2,0)`, no atoms | same |
| Bool `(2,2)`, `1 0 0 1`, axis 0 | Bool `(4)`, `1 0 0 1` | scalar error |
| Float64 `(2,2)`, bits listed below, axis 0 | Float64 `(4)`, same bits in order | scalar error |
| Int `(0,3)`, axis 0 | identity error | identity error |
| Bool `(0,0)`, axis 0 | identity error | identity error |

The Float64 matrix contains `-0.0`, signaling NaN `0x7ff0000000000001`,
`+0.0`, and quiet NaN `0xfff8000000001234`, in that order. Native and lowering
retain all four original bit patterns. Displaying `nan` alone would not verify
that property.

For the non-leading axis, the oracle uses native transpose to move axis 1 to
the front, then native insert. The lowering gathers the corresponding whole
columns directly. Appending the columns gives `0 3 1 4 2 5`; flattening the
original matrix would give a different order.

The empty-cell witness distinguishes shape independently of atoms and errors.
Native folds three cells of shape `(2,0)` into `(6,0)`. The lane models' shared
empty-result path evaluates one unshaped empty dyad and then restores the fixed
frame `(2,0)`. That shortcut is valid for their scoped atomic shape law, but
does not implement append's shape law. Singleton and scalar fixtures agree
because no dyad is invoked. A zero-length reduced axis requests an identity
even with an empty frame; append supplies none.

Run from the repository root:

```sh
pixi run mojo run --fp-mode contract=off -j 1 \
  -I "$PWD/src" \
  -I "$PWD/tests/trials/reduction-reference" \
  -I "$PWD/tests/trials/reduction-lowering" \
  "$PWD/tests/trials/reduction-shape/checks.mojo"
```

Observed on 2026-12-16, repository base `ca8e421`, Mojo
`1.1.0 (8189361e)`, Apple M4 / Darwin arm64: exit 0,
`passed 13 four-way fixtures and 1 public append-insert phrase`.
The compiler also emitted two
existing unreachable-code warnings from `src/mojj/strings.mojo` through the
public phrase import. No production or existing reduction-trial files changed.

This is finite evidence for native append and these dense homogeneous nouns.
The runner delegates the dyad to production in every candidate; it is not an
independent implementation of append. It does not establish arbitrary custom
dyads, modifier contexts, or a general lane equivalence. The unchanged lowering
retains each whole intermediate result, which is the relevant capability here.
For `A` nonempty equally shaped source cells of `W` atoms and rank `r`, its
coordinate gathers cost O(AWr), while repeated append copies growing results
of `2W` through `AW` atoms: O(A²W) atom work. An append output's rank also
contributes to its coordinate lookup cost. A future direct flattening for this
dyad needs its own dtype, shape, empty, error, and order argument; no such
optimization is implemented or measured here.

Full project suites, benchmarks, huge extents, overflow diagnostics, and mixed
dtype append/padding behavior are unverified in this bounded experiment.
