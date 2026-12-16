# Leading-axis reverse in two array reference cores

**Both definitions match production monadic reverse on the finite suite.**
The list rule reverses leading items while preserving the order inside each
item. The coordinate rule reflects coordinate zero and preserves every other
coordinate. Reverse needs no atom-sized offset list in either implementation.
This is one operation in the [array-core study](../array-reference-cores.md),
not a replacement production kernel or a minimum-basis claim.

## Definitions and dependencies

The domain is well-formed, owned, dense Bool, Int64 and Float64 Mojj nouns of
any admitted rank. Both definitions preserve shape, dtype and atom bits.
Scalars are unchanged. A zero extent produces a typed empty of the same shape
without evaluating the atom rule. There is no axis control argument: reversal
of later axes comes from the shared rank adapter.

| Core | Executable rule | Structural dependencies |
| --- | --- | --- |
| List | At shape `s` with `N > 0` atoms and rank greater than zero, let `w = N / s[0]`. For items `s[0]-1` down to `0`, append flat source atoms `item*w + j` for `j = 0..w-1`. Reshape the typed atom list to `s`. For a scalar, append its sole atom and reshape to the empty shape. | Shape and dtype inspection, ravel/flat scalar pick, typed list allocation and append, ranges, same-count reshape. Ranges are streamed by Mojo loops, not materialized offset lists. |
| Coordinate | Tabulate a typed array of shape `s`. At output coordinate `q`, set `p = q`, then `p[0] = s[0]-1-q[0]` if rank is positive. Return the source atom at `p`. For rank zero the empty coordinate selects the sole atom. | Shape and dtype inspection, typed coordinate tabulation, coordinate pick, coordinate-list allocation, indexing and amendment. |

The [Mojo definitions](models.mojo) explicitly implement coordinate enumeration
and the row-major address calculation; the host supplies no precomputed index
map. Both use literals, local assignment, bounded integer loops, arithmetic,
comparisons, branches and an error mechanism. Both reuse Mojj's owned-storage
admission, checked shape size, typed empty creation, scalar atom access/append
and same-count shape setting. These shared operations are part of the inventory,
including the scalar/vector storage conversion hidden by shape setting. The list
rule computes its item width itself; the coordinate rule computes its own source
address by `address = address*s[axis] + p[axis]`.

The shared `rank_monad`/`Rank` adapter supplies frame/cell splitting, typed fill
prototypes for empty frames, and cell assembly. Cell rank `m > 0` on a rank-`r`
noun reverses axis `r-m`; cell rank zero is identity. Negative explicit ranks
resolve relative to noun rank and clamp to zero; ranks above noun rank clamp to
the whole noun. The tests use production `ReverseRotate.monad` only as an oracle,
directly and through the same adapter. No model calls reverse, rotate or transpose.

For a valid nonempty shape, the list rule's output item `i` reads source item
`s[0]-1-i` and retains each within-item offset. That is exactly the coordinate
rule `p = (s[0]-1-q[0], q[1], ..., q[r-1])`. The map is an involution and a
bijection on the same shape; it therefore preserves dtype and every atom bit.
Index arithmetic is bounded by `N-1`. Both detect the zero domain before item
division or coordinate enumeration, so other extents can exceed a nonempty
product's range without overflow. Rank zero visits the empty coordinate once.

## Executed comparisons

From the repository root, use the pinned environment.

```sh
pixi run mojo run --fp-mode contract=off -j 1 \
  -I "$PWD/src" "$PWD/tests/trials/reverse-reference/run.mojo"
```

On December 16, 2026, with production source at `ca8e421`, the
[runner](run.mojo) passed:

- **Six hand-computed anchors:** leading reverse of `2x3` Int64
  `[0,1,2,3,4,5]` is `[3,4,5,0,1,2]`; rank-one reverse is
  `[2,1,0,5,4,3]`; rank-zero application is identity; rank-two reverse of
  `2x3x4` reverses the three four-atom rows independently inside each plane;
  `(0,2)` Bool retains its shape and type; scalar negative zero retains its bits.
- **1,023 sources and 4,779 ranked comparisons:** every shape of rank zero
  through four with extents in `0..3`, in each of the three dtypes, at every
  cell rank from zero to source rank. Each candidate is checked against native
  reverse in shape, dtype and atom bits, then both candidates and native reverse
  are applied twice and compared with the original. The counts are
  `3 * sum(4^r) = 1,023` sources and
  `3 * sum((r+1)*4^r) = 4,779` comparisons, for `r = 0..4`.
- **Three rank-65 boundaries:** empty Bool `(Int.MAX,2,1,...,1,0)`, empty
  Float64 `(0,2,1,...,1,Int.MAX)`, and an Int64 singleton with all extents one.
  Only whole-cell execution is used on these cases; huge framed prototype
  allocations are deliberately avoided.
- **35 explicit-rank cases:** ranks `0`, `1`, `2`, `-1`, `-2`, `-6` and
  `Int.MAX` on five inputs, covering a nonconstant rank-five Float64 source,
  typed empties with first, middle and last zero axes, and a Bool scalar.
  These compare `Rank` with the independently resolved cell rank as well as
  comparing both models with production. Empty frames and nonempty frames
  containing empty cells are both exercised.
- **Six rank-five axis cases:** every cell rank on nonconstant Int64
  `(2,3,1,4,2)`, including the singleton axis and scalar cells.

Int64 fixtures include both extrema. Float64 fixtures include signed zeros,
a signaling and a quiet NaN with distinct payload/sign bits, both infinities,
and signed smallest subnormals. Comparison bitcasts Float64 to UInt64 instead
of using numeric equality. Bool fixtures are nonconstant when their size allows.

All cases are accepted inputs in the stated domain. Malformed public noun
fields are outside it: the reference wrapper validates owned storage while the
production reverse entry point does not perform that same validation. This
study makes no error-equivalence claim for malformed inputs.

## Bounded cost and interpretation

For rank `r` and `N` atoms, both materialize one typed output and retain shape
metadata. Excluding input, output and shared rank assembly, the list definition
uses O(r) metadata and O(1) atom-index scratch, with O(r+N) work. Its nested
ranges stream the gather; they need no O(N) offset list. The coordinate definition
uses two O(r) coordinate lists and O(r) work per atom, or O(r+N*max(1,r))
including scalar and empty cases. On an empty domain both do O(r) metadata work
and no atom lookup. The rank adapter can add cell copies, prototype evaluation
and assembly; these bounds describe whole-cell execution only.

The runner checks exact agreement on a row-major `32x32x32` Int64 array before
timing. It rotates implementation order between three batches, runs seven calls
per batch, and reads a result atom from every call. On an Apple M4, macOS arm64,
Mojo 1.1.0 (`8189361e`), with `--fp-mode contract=off -j 1`, one run produced
these batch averages in nanoseconds per call:

| Batch | List | Coordinate | Native |
| --- | ---: | ---: | ---: |
| 1 | 458,714 | 709,142 | 566,428 |
| 2 | 458,571 | 708,714 | 563,428 |
| 3 | 477,571 | 718,000 | 564,714 |

This bounded measurement covers one input, whole-cell execution and 21 timed
calls per implementation. It does not establish a general performance advantage
or automatic optimization. Allocator overhead and allocation counts were not
measured. The coordinate model holds six scratch integers (48 bytes) on this
rank-three input; the list model holds no atom-offset array. Both also hold a
three-integer shape list and their output; other runtime temporaries are excluded.

Reverse alone gives no reason to choose a global core. The list definition is
short and streams whole items; the coordinate definition states the unchanged
axes directly. Both require shared typed-empty and rank rules. The finite suite
supports the value-level definitions and sampled adapter behavior with high
confidence; a counterexample within the admitted domain would change that
assessment. Full public phrase substitution, parser depth, descriptions,
insertion, dyadic rotate, blind readability review and near-limit nonempty
allocations were not tested. The reference deliberately rejects dyadic use and
has its own description, so it is not a public drop-in for `ReverseRotate`.
Full project test/demo/package suites were skipped for this isolated trial;
production code and the environment manifest were unchanged.
