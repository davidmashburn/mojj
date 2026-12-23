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
new classification review and pin. The historical snapshot remains the default.

Select `--snapshot current` to use the 34 classified recipes and 221 targets
at `66fe1a3e91362feed1906a93aeb648c24b8a6261`. This snapshot also uses the working
tree when its bytes match. To reproduce it directly from Git, run the following.

```sh
git show 66fe1a3:tests/trials/primitive-basis/phrase-ledger/outputs/ledger.json |
  python3 -B tests/trials/primitive-basis/phrase-selection/check_selection.py --snapshot current --ledger -
```

## Historical minimum leaf unions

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

## Current minimum leaf unions

Each cell gives the minimum number of leaves, followed by the number of tied
assignments. Each enabled named choice is optional. `comparisons` admits the
two shell-preserving dyadic reflections. `all` adds both flips and conjugate.

| Profile | `off` | `flips-and-conjugate` | `comparisons` | `all` |
| --- | ---: | ---: | ---: | ---: |
| `recorded` | 197 / 432 | 194 / 432 | 197 / 1728 | 194 / 1728 |
| `staged-literal` | 201 / 6 | 198 / 6 | 199 / 6 | 196 / 6 |
| `staged-matched` | 200 / 6 | 197 / 6 | 198 / 6 | 195 / 6 |
| `checked-with-fallbacks` | 205 / 1 | 203 / 3 | 203 / 1 | 201 / 3 |
| `direct-with-fallbacks` | 198 / 2 | 195 / 1 | 198 / 8 | 195 / 4 |
| `monadic-rank-with-fallbacks` | 202 / 2 | 199 / 1 | 200 / 2 | 197 / 1 |
| `certified-with-fallbacks` | 202 / 2 | 199 / 1 | 200 / 2 | 197 / 1 |
| `whole-with-fallbacks` | 206 / 1 | 204 / 2 | 204 / 1 | 202 / 2 |

- [Guarded average](../numpy-average-mean.md) saves one leaf in `recorded`,
  `direct-with-fallbacks`, `monadic-rank-with-fallbacks` and
  `certified-with-fallbacks` across all four named-choice settings. Both
  dependencies are already present. All previous optima extend with the
  guarded monad, preserving tie counts. With `--lock-valences` the native
  weighted dyad forces the native monad, so every locked minimum stays
  unchanged. Whole-phrase and staged menus exclude this fork.
- `recorded` withholds the same eight arms as the historical experiment. It
  admits direct, staged, and narrowly scoped recipes across the recorded
  domains. Both inline comparison recipes save a leaf each, so the named
  versions add ties because they have the same bills. The best assignments
  can use the guarded denominator with short standalone copy or with checked
  constructed-zero copy. The guarded recipe calls its own checked denominator.
  The short standalone copy still has the mismatch and negative-count failures
  above. The uniform-count rank-assembly copy is an eligible distinct recipe
  within its recorded domain and appears in no optimum.
  [Rank assembly domain](../copy-assembly-rank.md)
- In all three menus that admit staged transpose, each minimum ties the
  grid, axis-order, and inverse-position dyads. Their ranked bills shrink
  from 26 to 25 to 23 leaves in isolation. The other targets still require
  the saved leaves, including the literal `2` used by cosine. The extra
  choices triple the number of tied assignments without lowering any minimum.
  [Transpose bills](../transpose-axis-order.md)
- `staged-literal` retains the original checked denominator and copy's shared
  Bool vector `[0,0]`. `staged-matched` adds the compact zero-shape construction
  to both. Each checked mean recipe requires its exact standalone checked copy
  counterpart. The constructed pair drops one unique leaf and keeps the
  Float64 rank vector `[∞,1,∞]`. Each minimum ties packed and independent-gather
  monadic transpose. A native tally fallback remains available in each fallback
  menu. The checked fallback menu admits both matched pairs, and its `off`
  minimum uses native dyadic tally and raw dyadic mean.
  [Constructed zero](../copy-literal.md) · [Guarded denominator](../mean-dyad-bounded.md)
- The direct fallback menu admits inline comparisons for direct evaluation.
  The inline phrases reverse the length diagnostic and lack the named Insert
  identities. The proposed named delegation preserves agreement order,
  description, insertion identity, and the inclusive monad in the typed replay.
  The monadic-rank and certified fallback menus have the monadic scopes
  described below. The whole-contract menu admits only native arms, baseline
  sugar, and explicitly enabled named delegations. Its 202-leaf minimum thus
  depends on the recorded shell assumptions for the chosen delegations, which
  reuse the retained axis-flip kernels and the Int64 and Float64 identity
  behavior of `numpy.real`. The named conjugate wrapper still rejects Bool.
  [Reflected comparisons](../comparison-reflect.md) · [Named identity scope](../phrase-ledger/README.md)

The current `--lock-valences` sensitivity retains the inclusive dyad in
whole-contract mode because its monad remains native. The four whole-contract
minima become 206 / 204 / 205 / 203. The four staged matched minima become
200 / 197 / 199 / 196. Use `--json --lock-valences` for every tied assignment
and the count rejected by each compatibility check.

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
  argument requires no huge allocation. The guarded recipes enter only the
  current `recorded` menu. Ranked checks run the typed adapter over left rank-one
  cells and the whole right noun. The direct denominator phrase establishes
  cell behavior, and the typed replay exercises the surrounding rank separately.
  Packed transpose still relies on NumPy permutation, whose
  raw alias rejects rank 65 and the empty shape `[0, Int.MAX, 2]`.
  Independent gather instead has a rank-by-atom table bound.
  [Checked copy](../copy-checked.md) · [Guarded mean replay](../mean-dyad-bounded.mojo) ·
  [Transpose](../transpose-gather-generic.md)
- The current certified and monadic-rank menus admit square, double, tally,
  mean, callable packed transpose and bare NumPy average for the recorded
  dense numeric monadic evaluation with representable intermediates and the
  pinned optimizer evidence. The historical certified menu admits only tally
  and mean. Whole-contract fallback keeps all eight native
  arms and raw mean in both valences. Counting an arm does not count its
  spellings independently. For example, `copy`, `filter`, and `tally` share
  the canonical tally identity, and optimized mean and typed consumers can
  depend on the original AST. `numpy.average` remains a separate contract.
  `--lock-valences` ties native retention across
  the arms of each canonical identity. It leaves mean sugar choices independent.
  In the historical snapshot with that lock, the direct menu costs
  201/200/199, the monadic-rank and certified menus cost 205/204/203, and
  the other minima are unchanged.
  [Dense monadic certificate](../tally-mean.md) · [Average controls](../numpy-average-mean.mojj) ·
  [Ledger scope](../phrase-ledger/README.md)

The audit counts terminal leaves across the classified finite menus. The trial
links document the evaluated contracts and their limits. A combined dispatch
implementation and phrases outside those menus remain untested by this audit.

Run the focused checker tests from the repository root.

```sh
python3 -B -m unittest discover -s tests/trials/primitive-basis/phrase-selection
```
