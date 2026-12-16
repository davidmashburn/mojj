# Signed take in two executable reference cores

Both definitions derive signed take from the source shape and the count control. Neither calls the production take, drop or slicing kernels. The source dtype determines fill: false, Int64 zero or positive Float64 zero. The coordinate definition exposes the source of one output atom directly; the list definition additionally materializes a flat address list with a fill sentinel. This is a comparison of Mojo-hosted reference models, without a claim about Mojj primitive counts or compiler optimization.

## Domain and definitions

The domain is valid dense owned Bool, Int64 and Float64 nouns, with scalar or vector numeric controls. Higher-rank controls use the shared Mojj rank adapter. Malformed public noun fields are excluded. Controls use Mojj's tolerant integer conversion, with positive and negative infinity denoting the full source extent on that axis. Scalar sources acquire one singleton axis per control. A nonscalar source rejects more controls than axes before converting any control. All controls are converted before checking their magnitudes. `Int.MIN` cannot be an extent.

For source shape `s`, let the result shape `d` initially be `s`; replace each controlled extent with the count magnitude. The start offset `o[i]` is `s[i]-d[i]` for negative counts and zero otherwise. Uncontrolled axes retain their source extent. Output position `q` maps to `p=q+o`. A position outside any source extent produces the typed fill atom; otherwise it copies the source atom exactly.

| Model | Executable construction | Structural dependencies |
| --- | --- | --- |
| List | Begin with address list `[0]`. For each axis, expand every partial address with each result digit in row-major order. Append `base*s[i]+q[i]+o[i]` when both the partial address and digit are valid; append sentinel `-1` otherwise. Pick valid addresses from the ravel, replace sentinels with typed fill, and reshape. An empty source fills directly, before computing partial addresses. | Shape/type inspection, flat pick, typed list creation/append, indexed metadata, same-count reshape. |
| Coordinate | Tabulate the typed result at shape `d`. For each valid result coordinate, compute `p=q+o`, check every source bound, then perform coordinate lookup. Bounds precede address arithmetic. An empty result evaluates no atom rule. | Shape/type inspection, typed coordinate construction and coordinate pick, indexed metadata. |

Both definitions explicitly admit finite loops, list indexing/amendment, branches, integer arithmetic, comparisons, literals and raising errors. Both reuse `_integer_control`, `shape_size`, `_empty`, `_append_atom` and Mojj's `Rank` adapter. Integer magnitude, result shape, signed offsets, infinity handling, output byte checks, typed fill and address calculations are visible in [models.mojo](models.mojo), rather than supplied by the fixture generator. Type information remains available on empty input. Rank's prototype evaluation, prefix frame agreement, typed fill and result assembly are shared capabilities and must be counted separately from the cell equations. Native `Take` appears only in [the oracle fixtures](run.mojo).

Seven hand-computed anchors precede the sweeps:

- Taking 4 from `[10,20]` produces `[10,20,0,0]`; taking -4 produces `[0,0,10,20]`.
- Taking `[-3,4]` from row-major `2×3` integers 0 through 5 produces shape `(3,4)`, with rows `[0,0,0,0]`, `[0,1,2,0]`, `[3,4,5,0]`.
- Taking `[2,-3]` from scalar 7 produces shape `(2,3)` with rows `[0,0,7]` and `[0,0,0]`.
- Taking 2 from empty Bool shape `(0,2)` produces four false atoms at shape `(2,2)`.
- Taking -3 from scalar negative Float64 zero produces `[+0,+0,-0]`, retaining the copied atom's sign bit.
- An empty count vector leaves scalar 7 scalar.

The list invariant is that after axis `j`, each nonsentinel address is the row-major address for the first `j` source coordinates, while a sentinel records an out-of-bounds prefix. Extending a sentinel preserves fill. At full rank the address is exactly the coordinate lookup address. The empty-source branch matters: with source shape `(Int.MAX,2,0)` and counts `[-1,-1,-1]`, calculating partial source addresses before discovering the zero axis would overflow; both definitions instead produce one false atom at `(1,1,1)`. The coordinate model checks all bounds before linearization. No general proof checker was used.

## Reproduction and observations

Run from the repository root in the pinned Mojo 1.1.0 environment:

```sh
pixi run mojo run --fp-mode contract=off -j 1 -I src tests/trials/take-reference/run.mojo
```

The signed-control sweep covers all vectors of lengths zero through three with entries -4 through 4, for eight sources: two scalars, Int64 extrema, a `2×3` integer matrix, Float64 shape `(3,1,2)` containing signed zeros, two NaN payloads and infinities, a Bool matrix, empty Bool shape `(2,0,3)`, and an empty Float64 vector. Comparisons require matching acceptance/rejection, exact diagnostic text, shape, dtype and each atom's bits. Separate fixtures cover tolerant conversion, signed infinities, zero extents with huge siblings, rank 65, checked shape and storage-byte overflow, count admission before conversion, conversion before magnitude validation, rank frames and insertion.

On revision `ca8e421`, with the pinned Mojo 1.1.0 toolchain, all **6,560** sweep cases passed: **3,482** accepted results matched shape, dtype and atom bits; **3,078** rejections matched diagnostic text. Seven anchors, 20 boundary cases, eight frame checks (including an explicit assembled value), and two insertion cases for each implementation also passed. The suite also observed the description and monadic-substitution counterexamples below.

The examples distinguish several requirements that a weaker cell specification can miss:

- Flat pick alone cannot obtain a padding atom from an empty source. The restricted list vocabulary therefore needs typed fill construction in addition to shape and pick. For this witness, take 1 from an empty Bool vector must return `[false]`; choosing a fill by sampling the source is impossible.
- Fill is not copied floating zero: taking -3 from scalar `-0.0` must create two positive zeros while preserving the source negative zero. Control dtype does not promote source dtype.
- Cell shapes do not determine framed results without assembly. Counts 1 and -3, each in a separate left cell, applied to the same `2×3` source yield cell shapes `(1,3)` and `(3,3)`; rank assembly returns `(2,3,3)` and pads the smaller cell at its end.
- Empty output frames still evaluate prototypes. A control array of shape `(0,3)` against a matrix raises the too-many-axes diagnostic, while `(0,1)` and `(0,2)` are accepted.
- The pair implements the take dyad only. Production `Take` also has the head monad: on `[10,20]` it returns scalar 10, while the reference monad raises. Descriptions differ as well. These are executable public-substitution counterexamples even where dyadic values agree.

## Bounded costs and limits

Let `r` be effective source rank, `k` control length and `M` result atom count. Shared preparation uses O(r+k) time and storage, with checked shape and byte counts before output construction. Output storage is O(M) atoms in both models. An empty result performs no source picks; an empty source may still produce a nonempty filled result.

For nonempty source and result, list expansion uses the sum of result prefix products, bounded by O(rM), plus O(M) final picks/fills. During expansion it retains both the old and new address lists, at most 2M machine integers, excluding list overhead and output. The final list needs `M*sizeof(Int)` bytes even for Bool data; this model explicitly rejects an address list beyond signed byte range. That extra resource bound is part of this executable model, not a new native-take acceptance rule. Nonempty allocations near machine limits were not attempted. The empty-source shortcut uses O(r) scratch instead of an address list.

The coordinate implementation uses two O(r) coordinate vectors and O(r) work per output atom, including bounds and row-major lookup. For a `(2,3)` source taken to `(3,4)`, the list's last expansion retains three plus twelve addresses (120 bytes at eight bytes per Int), while the two coordinate vectors contain four integers (32 bytes); these are derived payload sizes, without allocator measurements. No runtime or allocation benchmark was performed, so these bounds imply no measured performance recommendation.

The fixtures establish finite agreement, supplemented by the address invariant above. They do not establish full phrase substitution, parser-depth behavior, every modifier context or a minimum primitive basis. Core test/demo/package suites and production UI checks were skipped because this directory changes only experimental reference programs.
