# Constructed zero shape for staged copy and mean

The checked copy and guarded mean denominator both use a Bool vector `[0,0]`
to make a zero-volume seed for count conversion. Constructing it with dyadic
append yields the same dtype, shape and values.

```mojj
zeroShape is 0 append 0
emptySeed is zeroShape reshape controls
counts is curtail shape ((ravel controls) reshape emptySeed)
```

The empty seed still supplies the trailing zero needed to validate all
counts without allocating atoms for the count extents. `reshape` still uses
the same Bool, Int64 and tolerant Float64 conversion as native `copy`, and
the same count, rank and checked arithmetic stages follow. In the mean
fixture the addition table is still evaluated first. [Checked copy](copy-checked.md) · [Guarded mean](mean-dyad-bounded.md)

## Leaf count

The construction bills `RAVEL_APPEND/D` and `literal/Bool/scalar/0`. Both
are already present in the checked copy body. Guarded mean already bills
the scalar zero and now also bills append D. The concrete vector leaf
`literal/Bool/vector[2]/0,0` drops from both bodies. The quotient adds
`modifier/INSERT/D` and `DIVIDE/D`. The rank convention also bills
`modifier/RANK/D` and the literal Float64 vector `[∞,1,∞]`.

| Staged witness | Original leaves | Constructed leaves | Constructed with rank |
| --- | ---: | ---: | ---: |
| Checked copy | 25 | 24 | 26 |
| Mean using checked copy | 27 | 26 | 28 |
| Guarded mean denominator | 23 | 23 | 25 |
| Guarded mean quotient | 25 | 25 | 27 |

In the historical staged selection at `3470d06`, append D is already
retained. With both copy and mean using constructed zero shapes, the shared
union drops by one leaf. The unions are 199 with delegation disabled, 197
with both fixed-axis flips, and 196 when conjugate delegation also applies.
These are bounded witness bills on that recorded menu. A different selected
recipe can keep the vector in the union, and unresolved public arms still
prevent a whole-language basis certificate.

## Rank control

`right rank 1 _` specifies monadic and right whole-noun rank and dyadic left
rank one, the same slots as `right rank _ 1 _`. Each form charges rank D and
one concrete Float64 vector, with different literal identities for the two
lengths. The audited cheaper construction was
`right rank (1 append (1 divide 0))`. Its noun expression bills append D,
divide D, and the Bool scalar literals zero and one. The parser rejects the
adapter with `rank requires a verb and one to three integer rank literals`.
The implementation accepts only a literal node for the rank conjunction's
right operand. The typed wrapper remains the rank evidence, and the shorter
literal cannot lower the shared bill by itself. [Rank parser](../../../src/mojj/_syntax.mojo)

## Domain and reproduction

The proof and existing limits still apply to the transformed stages. Checked
copy requires a dense Int64 position per copied item when an array cell has
atoms. Its byte check rejects the first position count over
`Int.MAX // size_of[Int]()` even though a native Bool result of that length
passes its byte check. Guarded mean bounds logical position lengths by a
successful native Float64 result. The pinned List capacity can still overflow
signed byte arithmetic while growing the staged Int64 scan. Rank framing,
padding and empty prototypes use the existing typed wrappers. Diagnostics
and resource failure order can differ from native. Both variants remain
staged, so callable expansion within the parser's limits and whole-context
substitution remain open. Physical allocations at the cited limits were
skipped.

The generator removes the exact original count conversion alias and replaces
its count assignment in both source files. Audit parses the resulting leaf
dependencies. Typed replay evaluates the generated copy and denominator stages with
contraction disabled. The typed mean driver supplies the numerator and division.
The guarded CLI fixture evaluates the authored numerator and division as well. CLI mode runs both transformed
`.mojj` files against their original native displays with `DERIVED_CHECK=1`.
The generated sources and modules use temporary directories.

The native replay matched 48,279 direct copy outcomes plus the framed-rank,
extreme-shape and diagnostic controls. Mean via checked copy matched six
results and five rejections. The guarded-mean driver passed its rank,
padding, empty, tolerant-control, overflow and evaluation-order checks.
The standard CLI runner matched both displays in each transformed fixture,
with one derived and one native result per fixture.

```sh
pixi run python3 -B tests/trials/primitive-basis/copy-literal.py audit
pixi run python3 -B tests/trials/primitive-basis/copy-literal.py typed
pixi run python3 -B tests/trials/primitive-basis/copy-literal.py cli
```
