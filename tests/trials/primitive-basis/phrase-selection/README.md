# Finite phrase selection audit

Run from the repository root with Python 3.9 or later.

```sh
python3 -B tests/trials/primitive-basis/phrase-selection/check_selection.py
```

The menu comes from the [phrase ledger](../phrase-ledger/README.md) at
`3470d06606b6db0fc209a8fca6ff8854611cad33` (ledger census base `b476752`).
The checker uses the working-tree ledger when its SHA-256 matches the pin and
reads the Git snapshot otherwise. To audit that snapshot explicitly:

```sh
git show 3470d06:tests/trials/primitive-basis/phrase-ledger/outputs/ledger.json |
  python3 -B tests/trials/primitive-basis/phrase-selection/check_selection.py --ledger -
```

`--ledger PATH` accepts the same pinned bytes from a file. Changed bytes need a
new classification review and pin. The smaller copy literal construction and
later ledger recipe additions are outside this snapshot.

## Minimum leaf unions

All 220 canonical targets receive one choice. Native arms and typed literal
values are terminal leaves. Free wiring has no bill. The checker follows the
selected dependencies, rejects cycles, and bills each terminal once, including
recipe adapters. `--json` reports every tied assignment with its additions,
removals, and direct or transitive literal users.

| Profile | Delegations off | Flips allowed | All named allowed | Ties in those three modes |
| --- | ---: | ---: | ---: | --- |
| `historical-graph` | 199 | 197 | 196 | 80 / 80 / 80 |
| `historical-recorded` | 200 | 198 | 197 | 80 / 80 / 80 |
| `historical-checked-copy` | 200 | 198 | 197 | 40 / 40 / 40 |
| `historical-shared-tally` | 200 | 198 | 197 | 20 / 20 / 20 |
| `historical-staged` | 200 | 198 | 197 | 2 / 2 / 2 |
| `historical-callable` | infeasible | infeasible | infeasible | 0 / 0 / 0 |
| `direct-with-fallbacks` | 200 | 199 | 198 | 1 / 2 / 2 |
| `monadic-rank-with-fallbacks` | 202 | 201 | 200 | 1 / 2 / 2 |
| `certified-with-fallbacks` | 204 | 203 | 202 | 1 / 2 / 2 |
| `whole-with-fallbacks` | 205 | 204 | 203 | 1 / 2 / 2 |

The baseline is 205 leaves. Withholding eight arms leaves 197. The graph-only
minimum adds Bool scalar `0` and the Float64 rank vector `[∞,1,∞]`. Its raw
dyadic mean can inherit short copy, which falsely succeeds on mismatched
lengths and negative counts. The recorded-witness profile requires explicit
mean recipes when the corresponding native tally arm is withheld. Its inlined
checked denominator also bills Bool vector `[0,0]`; public copy can still be
short in 40 optima. The next two profiles require checked public copy, then
also require standalone monadic tally to use the same no-append recipe inlined
in monadic mean. The staged profile additionally uses atomic arithmetic monads
and either packed or independent-gather monadic transpose, with the staged
gather for dyadic transpose. Bool scalar `1` and Int64 scalar `2` already
occur in baseline sugar. Each allowed named delegation is optional and assumes
preservation of dispatch identity and semantics. Flipud saves one in the
historical menus and ties native in the fallback menus, where Bool `0` costs
a new leaf.

## Scope of the witnesses

- The historical staged and direct fallback menus admit NAND and NOR as
  direct-call witnesses. Native dyads give shape `[2,0]` under `shape atop`
  on the recorded Boolean arrays. The phrases give `[2]`, and an atomic rank
  lift can validate a prototype where native has no pairs. The callable and
  monadic-rank menus exclude both recipes. The callable menu also lacks
  checked copy and both transposes at that scope. Dyadic mean has no eligible
  explicit callable recipe, and its raw fork requires native dyadic tally.
  Atomic square and double preserve monadic rank in the scoped menu and still
  have parser-depth, diagnostic, or typed-consumer limitations.
  [Arithmetic and predicate controls](../square-double.md)
- The checked copy witness uses a typed rank adapter and Int64 positions.
  Its positions can exceed the signed byte bound for a logically representable
  native Bool output. For dyadic mean, an admitted nonempty Float64 quotient
  bounds the logical scan and position lengths when other intermediates fit.
  The guarded-mean trial still identifies a List doubling overflow in size
  arithmetic and uses a typed rank adapter on the denominator. The capacity
  argument requires no huge allocation, and the guarded recipe is outside
  the pinned menu. Packed transpose still relies on NumPy permutation, whose
  raw alias rejects rank 65 and the empty shape `[0, Int.MAX, 2]`.
  Independent gather instead has a rank-by-atom table bound.
  [Checked copy](../copy-checked.md) · [Guarded mean replay](../mean-dyad-bounded.mojo) ·
  [Transpose](../transpose-gather-generic.md)
- The certified fallback menu substitutes tally and mean only for the recorded
  dense numeric monadic evaluation with representable intermediates and the
  pinned optimizer evidence. Whole-contract fallback keeps all eight native
  arms and raw mean in both valences. Counting an arm does not count its
  spellings independently. For example, `copy`, `filter`, and `tally` share
  the canonical tally identity, and optimized mean and typed consumers can
  depend on the original AST. `numpy.average` remains a separate contract.
  `--lock-valences` ties native retention across
  the arms of each canonical identity. It leaves mean sugar choices independent.
  With that lock, the direct menu costs 201/200/199, the monadic-rank and
  certified menus cost 205/204/203, and the other minima are unchanged.
  [Dense monadic certificate](../tally-mean.md) · [Average controls](../numpy-average-mean.mojj) ·
  [Ledger scope](../phrase-ledger/README.md)

These bounds apply to the classified finite menus. The audit exercises neither
a combined dispatch implementation nor unrecorded phrases.
