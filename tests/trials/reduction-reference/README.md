# Ordered reduction needs a fold in either array core

Both definitions reduce a selected axis by the same strict right fold. The list
definition constructs each lane from flat source offsets, then folds its atoms.
The coordinate definition inserts a changing axis digit into each output
coordinate and folds the resulting source atoms directly. Coordinate lookup
saves the explicit lane and frame-offset lists; it does not supply aggregation
by itself. These are Mojo-hosted reference definitions, not Mojj phrases or a
minimum-basis claim. [Definitions](models.mojo) · [Oracle and fixtures](run.mojo)

The domain is valid dense Bool, Int64 and Float64 nouns, with a nonnegative axis
below rank. Rank-zero input is copied, matching monadic insert; its axis argument
is unused. The scoped dyads are `Plus`, `Minus`, `Times`, and the atomic behavior
of `Right`. Signed or vector axis controls, malformed storage, other cell verbs,
and NumPy reduction semantics are outside this experiment. For an axis other
than zero, the oracle moves it to the front using native transpose and applies
native `Insert[Op]`. Only the oracle uses either native structural operation.

## Shared rules and separate dependencies

For source shape `s`, axis `a`, and extent `A=s[a]`, remove axis `a` to get output
shape `d`. Let `F=product(d)`. When `A>0` and `F>0`, the atom at output coordinate
`q` is `x[p(0)] Op (x[p(1)] Op ... x[p(A-1)])`, where `p(k)` inserts `k` into
`q` at position `a`. A singleton lane copies its atom without applying `Op`.

Both definitions use shape and dtype inspection, literals, checked shape size,
integer arithmetic, bounded loops, conditions, errors, indexed mutable metadata
lists, typed empty construction and output append/reshape. The arithmetic dyad,
its checked Int operations, promotion rules, and dtype-indexed identity lookup
are shared semantic dependencies. The recurrence specifies both direction and
parenthesization; permission to loop is explicitly part of this host language.
Scalar `Op.dyad` calls and the recurrence implement the fold. Nothing derives
fold from array selection alone.

| Model | Additional construction | Derived metadata |
| --- | --- | --- |
| List | Flat scalar pick; list expansion of frame offsets; typed lane construction; lane scalar pick | Row-major strides and each frame base offset |
| Coordinate | Typed output tabulation; coordinate lookup, with its row-major address calculation shown | The source coordinate obtained by inserting the lane digit into `q` |

Empty behavior needs an explicit type rule in addition to atom enumeration.
First compute the checked frame size `F`. When `A=0`, request
`Op.insert_identity(source.dtype)` even if `F=0`, then fill `d` with that identity. Thus `(0,0)` with an unsupported identity still
raises. When `A>0` and `F=0`, there is no output atom to infer a dtype from. One
row preserves the source dtype; two or more rows use one empty `Op.dyad` to
determine the stable result dtype. This rule is valid for the four scoped dyads:
Bool arithmetic promotes to Int, while `Right` preserves Bool. It is an explicit
shared empty-cell prototype operation, not a host-invented fill. It is not
claimed sufficient for an arbitrary verb whose empty-cell type changes again
on later applications.

For nonempty lanes the base-offset expansion enumerates all coordinates except
`a` in row-major order. Adding `k * stride[a]` addresses the same atom as inserting
`k` into the coordinate. Induction from `k=A-1` down to zero therefore gives the
same scalar recurrence in both models. The scoped arithmetic verbs act
pointwise on equal-shaped cells, so this recurrence also matches native insert
on each successful lane. Native insert evaluates a whole cell at each fold
step; these definitions finish one scalar lane at a time. Their success values
and sampled overflow diagnostics agree. Arbitrary verb side effects or distinct
per-atom errors could distinguish this interleaving and are outside the domain.

## Fixtures and order witnesses

Run from a pinned Mojo 1.1.0 environment at the repository root:

```sh
pixi run mojo run --fp-mode contract=off -j 1 -I src tests/trials/reduction-reference/run.mojo
```

The runner compares shape, dtype and every atom's bits, or the exact rejection
text. It covers all shapes of ranks one through three with each extent in
`0..3`, every axis, all three source dtypes, and all four dyads. Separate tests
cover two axes of a Float64 matrix containing both signed zeros, two distinct
NaN bit patterns and infinities. Thirteen anchors include scalar and singleton
negative zero, zero-axis identities, missing identities, empty output frames,
and Bool promotion. The matrix `[0,1,2;3,4,5]` sums to `[3,5,7]` on axis zero and
`[3,12]` on axis one.

On baseline revision `ca8e421` with the pinned Mojo 1.1.0 environment, all
**2,744** sweep comparisons, all **13** anchors and the grouping witnesses
passed. This is finite agreement for the four scoped dyads.

Three executable witnesses rule out common regroupings:

- Float64 `[1,1e16,-1e16]` right-folds to `1`, while a left fold produces `0`.
  Reshaping it to `(3,1)` preserves the right-fold result as the one-atom vector
  `[1]`, checking native cell and scalar paths.
- Int64 `[Int.MIN,Int.MAX,1]` overflows in the right fold, while its left grouping
  produces `0`. Conversely, `[Int.MAX,1,-1]` succeeds as a right fold.
- Float64 `[1,1e16,-1e16,1]` right-folds as a vector to `1`. Shape it to `(2,2)`,
  reduce the leading axis, and reduce again: the result is `0`. Repeated leading
  reduction and a raveled right fold are different operations.

No identity is inserted into a nonempty fold. In particular, singleton `-0.0`
remains negative zero. An implementation that always seeds addition with `0`
can lose that observable distinction.

## A real verb distinguishes error order

The separate [counterexample runner](error_order.mojo) leaves the baseline
models and their four-verb comparison unchanged. It applies the actual models
and native `Insert[Logarithm]` to the Int64 matrix `[-1,2;2,0;4,0]`.

Native insert first combines the final two rows. Column zero succeeds, but
column one attempts the base-zero logarithm of zero and raises
`Logarithm is undefined for two infinite logarithms`. Both reference models
finish column zero first: after combining 2 and 4, they reach the invalid base
-1 and raise `Logarithm requires Complex for a negative argument` instead.
Thus lane-by-lane evaluation cannot substitute for native cell-by-cell insert
while preserving diagnostic order, even with a built-in pointwise verb. The
original scoped success-value comparisons still hold; a broader reference core
must specify evaluation order across output coordinates as well as within each
lane, or explicitly give up this part of substitution.

```sh
pixi run mojo run --fp-mode contract=off -j 1 -I src tests/trials/reduction-reference/error_order.mojo
```

## Costs and limits

Let rank be `r`, reduced extent `A`, frame size `F`, and input atoms `N=A*F`.
Both models materialize `F` result atoms and perform `(A-1)*F` scalar dyads when
`A,F>0`. The list model also materializes `F` machine-integer base offsets and
one `A`-atom lane at a time, plus `r` strides. Frame expansion can temporarily
retain old and new offset lists and takes at most O(rF) work. Gathering and
folding cost O(N); scratch payload is O(F+A+r), excluding output, source,
allocator overhead and scalar noun temporaries. It checks the final frame
offset list's signed byte range before allocation.

The coordinate model keeps `r` source-coordinate digits and `r-1` result digits;
its implemented address calculation takes O(r) per lookup, giving O(rN) work and
O(r) scratch beyond result and scalar temporaries. Either model skips all source
reads when `A=0` or `F=0`. For a `(32,32,32)` input reduced on axis one, the list
holds 1,024 base offsets, 32 lane atoms, and three strides; the coordinate
vectors hold five integers. These are derived payload counts, not measured
allocation or speed results. No benchmark or compiler optimization claim is
made.

The native-oracle checks are finite evidence for the stated domain. They do not
establish public phrase substitution, parser depth, description equality, rank
or insertion modifier behavior, arbitrary custom-verb error order, or a global
primitive minimum. Full project suites and performance measurements are skipped
for this isolated research trial.
