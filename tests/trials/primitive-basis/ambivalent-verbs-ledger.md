# Ambivalent public verbs — coverage ledger

This closes the **ambivalent public verbs** inventory row: each `MD` spelling lists what the trials establish, what remains for a full-word replacement, and where native behavior diverges.

| Word | Valence | Trial evidence | Full-word gap |
| --- | --- | --- | --- |
| `square` | monad | [arithmetic.mojj](arithmetic.mojj) — `times reflex` on success | Overflow diagnostic says `multiplication` not `square` |
| `square` | dyad | [boolean.mojj](boolean.mojj) — NAND on bits via order | `1 square 2` raises; needs bit validation outside SPUC fragment ([boolean ledger](derivation-backlog.md#ambivalent-public-verbs)) |
| `double` | monad | [arithmetic.mojj](arithmetic.mojj) — `plus reflex` | Same overflow naming gap |
| `double` | dyad | [boolean.mojj](boolean.mojj) — NOR on bits | Dyadic NOR semantics on non-bits |
| `tally` | monad | [tally.mojj](tally.mojj), [shape-lower-bound.md](shape-lower-bound.md) | — |
| `tally` | dyad | — | `copy` / replication semantics ([arrays.mojo](../../../src/mojj/arrays.mojo)); no phrase witness |
| `match` | monad | [scalar-derivations.mojj](scalar-derivations.mojj) — `halve` alias path | — |
| `match` | dyad | [scalar-derivations.mojj](scalar-derivations.mojj) — scalar `equal` only | Vector `match` vs `equal` shape behavior |
| `transpose` | monad | [transpose.mojj](transpose.mojj) … [transpose-rank3.mojj](transpose-rank3.mojj) | Fixed-rank gather phrases only |
| `transpose` | dyad | [swapaxes-rank2.mojj](swapaxes-rank2.mojj) — single permutation encodings | Arbitrary axis lists, signed axes, errors |
| `reverse` | monad | [reverse-1d.mojj](reverse-1d.mojj), [reverse-2d.mojj](reverse-2d.mojj) | Leading-axis 2-D only in phrase form |
| `reverse` | dyad | — | Rotation / partial reverse controls |

**Row status:** ledger complete for pre-alpha; eliminating both valences under one leaf set remains **unfinished** where the gap column is non-empty. Future work adds per-valence `trial-linked` rows or native retention notes — not a single monadic witness per spelling.

See [derivation-backlog.md#ambivalent-public-verbs](derivation-backlog.md#ambivalent-public-verbs) for guard and modifier caveats (`rank`, `insert`, empty frames).