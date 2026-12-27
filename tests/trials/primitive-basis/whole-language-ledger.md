# Whole-language primitive basis ledger

The [inventory census](README.md#inventory-census) measures trial coverage.
The [S and K trial](constructive/README.md) changes the representation of
arrays and derives a subset from two combinators. The question here is
which ordinary Mojj meanings suffice when arrays keep their public form.

## Targets and rules

- **Targets:** every public meaning in [inventory.md](inventory.md), split by valence per [PRIMITIVE-BASIS-COUNTING.md](../../../docs/PRIMITIVE-BASIS-COUNTING.md).
- **Phrase-only:** host helpers and typed-only exports (for example `load_openblas_matmul`) stay outside the derivation bill unless a phrase word exposes them.
- **Equivalence:** same dtype, shape, and atom bits on success; diagnostic text is a separate claim.

## Union of checked-in derivations (not minimal)

| Family | Trial | Billed leaves (see trial readme) |
| --- | --- | --- |
| Rank-2 transpose | [transpose.mojj](transpose.mojj) | 13 including `insert` |
| Monadic tally | [tally.mojj](tally.mojj) | `shape`, `head`, `append`, `1` |
| Rank-2 fliplr / flipud / flip | [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj) | 14–15 |
| Index motion | [reindex.mojo](reindex.mojo) | one of `gather` or `numpy.take` |
| Iota (partial) | [iota-open.md](iota-open.md) | trades `iota` for `numpy.cumsum`, `rank`, … |

The transpose and tally pair costs 16 distinct leaves. Both use `shape`,
and `bind` is free wiring. This count covers the two monads only.

[Signed take](drop-take.mojj) can express drop on integral controls, and
[`append rank _1`](assemble-items.mojj) stitches corresponding items.
Substituting these definitions changes the bill. For example, the
laminate trial uses `copy` to construct an optional leading axis. Counting
it as eliminated would require expanding that dependency too.

## What fragment bounds already prove

- [shape-lower-bound.md](shape-lower-bound.md) — SPUC cannot implement monadic `tally`.
- [reduction-lower-bound.md](reduction-lower-bound.md) — finite dyadic wiring cannot replace `insert` for `+/`.
- [matmul-open.md](matmul-open.md) — `matmul` has no backend-stable phrase target.

## What still prevents a minimum claim

1. No rank-generic Mojj phrase for arbitrary axis permutations ([transpose-nd-algorithm.md](transpose-nd-algorithm.md) is native).
2. No phrase for generating every admissible index map ([reindex.mojo](reindex.mojo) assumes indices given).
3. Candidate-set comparison must expand **all** replacements before unioning counts ([take-vs-gather.mojj](take-vs-gather.mojj) is one swap only).

**Closing criterion status:** sufficient basis documented as an ongoing ledger; inclusion-minimal and minimum-cardinality remain **unproven**. See [derivation-backlog.md#whole-language-primitive-basis](derivation-backlog.md#whole-language-primitive-basis).
