# A callable transpose for arbitrary dense rank

The [six definitions](transpose-packed-callable.mojj) turn the
[staged packing algorithm](transpose-basis-packed.mojj) into one monadic
verb. Both forms bill the same 16 leaves. The parser expands the new form
to 44 nodes in 250 bytes. It uses the retained `numpy.transpose` kernel
and no host shape or index calculation.

## Why packing works

For source shape `s`, compute a one-bit indicator `nonempty` by multiplying
the tests `0 less s`. The empty product is one, so a scalar is nonempty.
The vector `keep` marks extents greater than one on nonempty inputs only.
Stable `numpy.argsort` puts those indices last in source order. Taking the
negated sum of the markers selects that suffix, including the empty suffix
when the sum is zero. Gathering the selected extents and appending
`nonempty` gives the packed shape.

For example, shape `1 2 1 3` packs as `2 3 1`. Reversal gives `1 3 2`.
Reshaping the raveled result to `3 1 2 1` restores exactly the reversed
source shape. In general, inserting or removing a length-one axis leaves
the row-major offset of every atom unchanged. All such coordinates are
zero, and their extents multiply strides by one. The remaining axes are
reversed in the same order as in native transpose. Packing and unpacking
only change shape or copy atoms, preserving dtype and bits.

A nonempty noun with `k` extents above one has at least `2^k` atoms.
Its length fits a signed 64-bit Int, so `k ≤ 62`. The appended one brings
packed rank to at most 63, within the NumPy limit of 64. Its byte count
equals the source's. Every empty noun packs as `[0]`, even when multiplying
the nonzero extents would overflow. No source atom is read. The final
reshape uses the reversed original shape, preserving the location of each
zero and the source dtype. A scalar packs as `[1]` and returns to rank zero.

The outer fork reports whole-noun monadic rank, as does native transpose.
The claim covers canonical owned Bool, Int64 and Float64 nouns with
representable intermediate storage and successful allocations. Packing
adds rank-sized vectors and full-size copies. The rank mask and sort avoid
a rank-by-atom index grid. The source argument relies on the current
[stable sort](../../../src/mojj/numpy_sort.mojo),
[NumPy shape admission](../../../src/mojj/_numpy_layout.mojo) and
[reshape and permutation implementations](../../../src/mojj/arrays.mojo).

## Limits and checks

Seven enclosing `plus of (...)` compositions admit `transpose` and reject
this expansion for nesting. Descriptions differ. Native transpose rejects
a Bool scalar with stray Float64 storage, while ravel and reshape can
discard that storage. These differences preclude substituting this
spelling throughout the public language.

The [typed replay](transpose-packed-callable.mojo) compares exact atoms,
shapes and dtypes for every rank zero through four with extents zero through
three. At ranks 64, 65, 128 and 4,096 it checks singleton, mixed and huge
empty shapes. Two more empties put the zero before or after overflowing
extents. Rank-two cells and `shape atop` are checked on two frames, including
an empty frame. The ledger checks the typed spelling against CLI expansion.

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/transpose-packed-callable.mojj
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/transpose-packed-callable.mojo
```
