# Transpose then signed take: one tabulation

This bounded Mojo experiment compares sequential production
`Take.dyad(counts, Transpose.dyad(axes, source))` with a single typed tabulation
over the final domain. The candidate composes the two inverse coordinate maps;
it never constructs a transposed data noun or a list of source addresses.
Production operations occur only in the oracle. See [fusion.mojo](fusion.mojo)
and the exact comparison in [run.mojo](run.mojo).

## Admission and observable order

The claim concerns whole-cell dyads on well-formed owned Bool, Int64 and
Float64 nouns, including scalars and empty shapes. Each control is an atom or
vector. Source rank is unrestricted by the experiment. Rank frames, prototype
assembly, monads, descriptions and arbitrary modifier/phrase substitution are
outside scope. The candidate explicitly rejects higher-rank controls instead
of supplying the production rank adapter. Malformed take controls are outside
the comparison contract; the candidate validates their storage defensively.

Preparation happens even when the final domain is empty:

1. Validate the source and transpose control storage, in that order. Convert
   the complete axis control before checking its range and distinctness.
   Negative axes normalize against source rank; unselected axes in increasing
   order precede the selected axes in control order.
2. Form only the intermediate shape and check its atom and typed byte count.
   A valid transpose permutes the source shape, so these counts equal the
   already-owned source counts. This check does not allocate the intermediate
   data and cannot predict success of the allocation native transpose makes.
3. Admit take's axis count, then convert every count, then check magnitudes.
   Conversion uses Mojj's tolerant integer rule. Signed infinities mean the
   corresponding intermediate extent (one for a scalar). `Int.MIN` cannot be
   negated to an extent. Scalars lift to one singleton axis per take count;
   an empty count vector leaves a scalar scalar.
4. Validate the final shape and byte count before tabulation. Shape checking
   rejects negative extents, recognizes any zero before multiplying, and
   otherwise checks the product against `Int.MAX`. Byte checking uses the
   source dtype width. Thus huge siblings beside a zero extent are permitted,
   while nonzero shape/byte overflows reject without large allocation attempts.

The two relative symlinks `transpose_baseline.mojo` and `take_baseline.mojo`
give the sibling reference modules distinct import names without copying or
editing them. The candidate reuses axis normalization, result shapes, signed
offsets, size validation and typed zero. Only take count conversion is adapted
to consume shape metadata instead of a materialized intermediate noun. This
experiment therefore depends on those sibling baseline files.

## Atom rule and separating cases

For final coordinate `q`, take maps axis `j` to `p[j] = q[j] + offset[j]`.
The offset is zero unless the count is negative, when it is intermediate
extent minus requested magnitude. Every `p` coordinate must lie within the
effective intermediate shape. If any coordinate is outside, emit zero in the
source dtype. Otherwise assign `original[order[j]] = p[j]` and linearize
`original` in the original source shape. Scalars use address zero after their
lifted singleton bounds pass.

All bounds checks precede any source address arithmetic or pick. For an
in-bounds coordinate of a nonempty source, each Horner prefix is a valid
row-major prefix below the validated source atom count. An empty intermediate
has no valid full coordinate, even when take creates a nonempty final domain.
The coordinate addition itself stays in range: for negative take its largest
mapped coordinate is the intermediate extent minus one; for nonnegative take
it is at most the requested magnitude minus one. No unchecked source stride
products are needed for empty shapes.

The runner includes hand-checked anchors and diagnostic fixtures:

- Transpose axis control `[0,0]` on a `(2,3)` matrix must reject even when
  take counts `[0,2]` request no final atoms. A typed empty of shape `(0,2)`
  can be constructed without evaluating an atom rule; returning it would
  suppress an observable intermediate error. Both oracle and candidate reject.
- Transposing empty shape `(0,2)` with axis control `0` gives intermediate
  shape `(2,0)`. Taking `[-3,2]` produces six fill atoms of shape `(3,2)`.
  This passes for Bool, Int64 and Float64, even with Float64 controls. Fill
  comes from the source type, never from sampling a nonexistent source atom.
- On a `(2,3)` Float64 source, transpose `0` then take `[-4,3]` preserves both
  signed zeros, two signed/payload-distinct quiet NaNs and infinities. Every
  new Float64 fill atom has positive-zero bits. Comparison uses raw UInt64
  bits, not floating equality. Int64 extrema and values beyond exact Float64
  integer range are also compared directly as integers in the sweep.
- Empty shape `(0,Int.MAX,2)` transposed by `0`, then taken with `[-1,-1,-1]`,
  yields one false atom. Checking all intermediate bounds before forming a
  source address avoids overflowing a prefix before noticing the zero axis.

## Reproduction and finite evidence

Run from the repository root with its pinned Mojo toolchain.

```sh
pixi run mojo run \
  --fp-mode contract=off -j 1 -I "$PWD/src" \
  "$PWD/tests/trials/reindex-fusion/run.mojo"
```

On 2026-12-16, with Mojo 1.1.0 (`8189361e`) and repository base `e879bf5`, the runner passed
**5,990** sweep cases: **3,440** accepted results matched shape, dtype and every
atom's bits; **2,550** rejections matched diagnostic text. Eight sources cover
two scalars, an Int64 matrix, a Float64 matrix, a Bool matrix, a rank-three
array, an empty Bool matrix and an empty Float64 vector. For each source the
sweep visits every ordered subset of axes (alternating negative aliases),
and all count vectors with entries `-4,-1,0,1,4` through length
`min(3,rank+1)`; scalars use length three. Counts beyond the rank intentionally
exercise rejection. Separate fixtures test duplicate/out-of-range axes,
conversion and diagnostic order, tolerant/infinite counts, invalid storage,
shape/byte overflow and huge empty shapes.

## Bounds and limits

Let `N` be source atoms, `M` final atoms, `r` source rank, `k` axis-control
length, `t` take-control length, and `R = max(1,r,t)`. Preparation takes
O(r+k+t) work and scratch. The candidate performs O(R) work per final atom,
using O(r+k+t) metadata/coordinate scratch plus O(M) typed output storage.
There is no O(N) transposed data buffer and no O(M) address list. Empty final
domains still perform validation but make no picks. Nonempty final domains
from empty intermediates perform typed fill only.

The sequential oracle materializes an N-atom transpose before its M-atom take;
its loops admit an O(R(N+M+1)+k+t) upper bound and O(N+M+R+k+t) auxiliary/output
storage, excluding input. The additive rank term accounts for shape validation and copying when both arrays are empty. Copies and list capacity can affect actual peak
allocation. These are source-derived bounds, not allocator measurements or
timings. Eliminating the intermediate does not prove equal allocation-failure
behavior: metadata, final output and transient scalar operations still use
host facilities. No near-limit nonempty allocations or allocator-failure
equivalence tests were attempted, and no speedup is claimed.

The finite comparisons support the scoped value/error claim, not a general
proof or full public substitution. Core test, demo, package-smoke and UI suites
were skipped because this change is confined to an experimental trial and
does not modify production code.
