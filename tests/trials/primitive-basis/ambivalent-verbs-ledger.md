# Paired operations — coverage ledger

The table groups operations that share a J glyph. Each English spelling is listed under the argument count it accepts.

| Word | Valence | Trial evidence | Full-word gap |
| --- | --- | --- | --- |
| `square` | monad | [Atomic self-product](square-double.md) preserves dense values and monadic rank | Overflow naming, reverse-mode behavior and parser depth |
| `nand` | dyad | [Guarded NAND](square-double.md#boolean-dyads) preserves direct dense outcomes | The [rank obstruction](square-double.md#why-the-two-boolean-dyads-cannot-both-be-removed) excludes a retained callable with atomic ranks |
| `double` | monad | [Atomic self-sum](square-double.md) preserves dense values and monadic rank | Overflow naming and parser depth |
| `nor` | dyad | [Guarded NOR](square-double.md#boolean-dyads) preserves direct dense outcomes | The same rank obstruction applies |
| `tally` | monad | [Leading count](tally-mean.md) preserves dense values and monadic rank | Descriptions, intermediate storage and parser depth |
| `copy` | dyad | [Checked copy](copy-checked.md) and [uniform copy](copy-assembly-rank.md) | Staged rank and index storage for checked copy, unequal counts and prototype admission for uniform copy |
| `halve` | monad | [scalar-derivations.mojj](scalar-derivations.mojj) — `halve` alias path | — |
| `match` | dyad | [scalar-derivations.mojj](scalar-derivations.mojj) — scalar `equal` only | Vector `match` vs `equal` shape behavior |
| `transpose` | monad | [Packed transpose](transpose-packed-callable.md) handles arbitrary dense rank | Extra storage, parser depth and malformed storage admission |
| `transpose` | dyad | [Staged gather](transpose-basis-cells.mojj) handles signed partial-axis permutations | Rank wrapper supplied by [typed replay](transpose_basis_cells.mojo), with additional index storage |
| `reverse` | monad | [reverse-1d.mojj](reverse-1d.mojj), [reverse-2d.mojj](reverse-2d.mojj) | Leading-axis 2-D only in phrase form |
| `rotate` | dyad | — | Rotation / partial reverse controls |

**Row status:** ledger complete for pre-alpha; eliminating both valences under one leaf set remains **unfinished** where the gap column is non-empty. Future work adds per-valence `trial-linked` rows or native retention notes — not a single monadic witness per spelling.

See [derivation-backlog.md#ambivalent-public-verbs](derivation-backlog.md#ambivalent-public-verbs) for guard and modifier caveats (`rank`, `insert`, empty frames).
