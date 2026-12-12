# Scalar counts for generated copy indices

This advances the matched-vector witness at `b3dd73b` in
[copy-gather.mojj](copy-gather.mojj). The same cumulative-end construction
also handles scalar counts after one count reshape. It remains a fragment
of dyadic copy, not a replacement for the whole public word.

## Read the phrase

The [authored verb](copy-scalar.mojj) is:

```text
normalCounts is (tally of right) reshape left
ends is plus insert prefix
sites is iota of (plus insert)
itemIndices is plus insert of (ends (less_equal table) sites)
copyItems is (itemIndices of normalCounts) gather right
```

Read it as: extend the counts to the source's leading items; accumulate their
ends; enumerate the output sites; count the ends at or before each site;
gather those source items. For a scalar count `2` on three rows, `normalCounts`
is `2 2 2`, the ends are `2 4 6`, and the indices are `0 0 1 1 2 2`.
For matched vector counts `2 0 1`, reshaping changes nothing: ends `2 2 3`
give indices `0 0 2`, as in the prior witness. No host map enters the phrase.

The actual native implementation is `_replicate` in
[arrays.mojo](../../../src/mojj/arrays.mojo), reached by `Copy.dyad` and by
the synonymous CLI dyads `tally` and `copy`. With a
nonnegative scalar Int64 count `c`:

- A scalar source is one item, and the result is a **vector of length `c`**,
  including shape `[0]` when `c = 0`.
- A vector or matrix repeats each leading item `c` times, keeping the
  trailing cell dimensions. A `3 2` source becomes `6 2` for `c = 2`;
  a `3 0` source becomes `6 0`, although it contains no atoms.
- Zero leading extent stays zero. A zero count keeps every trailing axis.
  Source dtype is preserved even when the result is empty.

Monadic `tally` gives one for a scalar, so the count reshape supplies a
one-element vector and gather already supplies the correct scalar-source
result shape. There is no result reshape or rank branch. The same body works
on small trailing cells of rank two as well (rank-three sources).

## Meanings and limits

Under [the counting contract](../../../docs/PRIMITIVE-BASIS-COUNTING.md),
this is a **nine-leaf upper bound for the verified fragment**:

| Distinct billed meaning | Purpose |
| --- | --- |
| monadic `tally` | Number of source items, with scalar treated as one |
| dyadic `reshape` | Extend a scalar count; retain matched vector counts |
| dyadic `plus` | Sum counts and comparison columns |
| `insert` | Reduce |
| `prefix` | Apply the sum to each prefix |
| monadic `iota` | Enumerate output sites |
| dyadic `less_equal` | Locate cumulative ends relative to sites |
| `table` | Compare every end with every site |
| dyadic `gather` | Select complete source cells |

The last seven meanings are the prior derivation's leaves. Monadic `tally`
is a retained dependency, distinct from the target's dyadic `tally` meaning;
calling the target by its `copy` alias would not derive it. There are four
helper aliases and one result alias, no candidate literals, and no new word
or modifier. Names, grouping, application, projections and `of` are free
wiring. No minimality, performance, modifier-substitution or whole-word
equivalence claim is made.

The checked Int64 count reshape retains Int64. Generated indices are **Bool
for a one-item source**, including its empty result: a sum over a one-row
Boolean comparison table performs no addition. These are all zero indices.
For zero or at least two source items the indices are Int64. The replay
checks these actual dtypes and values; gather accepts both without losing
source bits. No division, floating index arithmetic or source atom conversion
is involved.

For `n` source items, `m` output items and `w` atoms per cell, the separate
prefix reductions take O(n²) work. The comparison table has `n*m` entries
even for zero-width cells, and gathering writes `m*w` atoms. The `right`
projections also copy the owned source, which costs O(nw) even when a zero
count produces an empty result. The resulting fixed-rank work bound is
O(1 + n² + nm + nw + mw). Reshaping the counts materializes another `n`
atoms. The resource probes below show where allocation or shape limits
prevent the phrase from handling a representable native result.

## Focused evidence

Reproduce from the repository root with pinned Mojo 1.1.0 and source imports:

```sh
python3 -B tests/trials/primitive-basis/copy-scalar.py
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/copy-scalar.mojj
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/copy-scalar.mojo
```

All three commands exited **0** on 2026-12-11. The actual CLI check reported
`13 block(s), 39 compared result(s) match`. The final native replay reported:

```text
Parsed one dyadic body; syntax nodes: 24
975 scalar-count and 2601 matched-vector copies: phrase and native match independent repetition
Outside domain: 8 mismatches; 2 shared rejections; 3 admitted Bool/Float64 controls
Limits: 6 matching extreme empties; 6 resource mismatches; 3 shared overflow rejections
```

Compilation emitted two unreachable-code warnings from unchanged
`src/mojj/strings.mojo` lines 424 and 427. Early replay assertions exposed
the mistaken assumptions that every generated index was Int64 and that
native copy rejected all higher-rank count arrays; the final assertions and
scope below reflect the observed behavior.

The [parity audit](copy-scalar.py) uses the CLI's actual `expand_verbs`, checks
the exact compiled `COPY_ITEMS`, count and index bodies, and audits the leaf
spellings and absence of literals. The body parses as one dyadic verb with
24 syntax nodes. The CLI trial has 13 source blocks and 39 displayed
comparisons of the phrase, `tally` and `copy`; empty cases display shape.
CLI spellings `0` and `1` are Boolean literals; the typed replay explicitly
uses Int64 counts, including zero and one.

The [typed replay](copy-scalar.mojo) independently repeats each source item
in nested loops, without the candidate's ends, sites or gather formula.
Both the exact compiled phrase and native `Copy.dyad` must match that oracle
in dtype, rank, shape, length and every atom bit. The fixtures comprise:

- scalar sources; vectors of lengths 0–4; all 25 matrix shapes with extents
  0–4; all 27 rank-three shapes with extents 0–2;
- Bool, Int64 and Float64 sources; scalar Int64 counts 0–4; every matched
  Int64 count vector with entries 0–2 (a one-element vector for scalar
  sources);
- eight scalar fixtures per dtype to cover integer extrema, both signs of
  `2^53 + 1`, both float zeros, both infinities, signed quiet NaN payloads,
  a signaling NaN payload and the least positive subnormal. Non-scalar
  fixtures cycle through the same patterns.

These give **975 scalar-count cases and 2,601 matched-vector cases** from
195 typed source fixtures. The oracle and native implementation are two
independent comparisons for each candidate result (7,152 comparisons).
Additional assertions check generated count/index values and dtypes.

## Boundaries that remain open

The replay records these out-of-domain results rather than silently guarding
or repairing them with host code:

| Probe | Native copy | Phrase |
| --- | --- | --- |
| Counts `1 0`, source `10 20 30` | length error | cycles counts, gives `10 30` |
| Counts `1 0 0 2`, same source | length error | truncates counts, gives `10` |
| Counts `_1 2`, source `10 20` | nonnegative error | gives `20` |
| Scalar count `0.5`, source `10 20` | integer-control error | gives `10` |
| Counts shape `1 2`, values `1 2`, source `10 20` | rank-lifts, gives shape `1 3` | gather bounds error |
| Scalar count `_1`, source shape `0 2` | nonnegative error | returns empty shape `0 2` |
| Counts `2 1`, scalar source `7` | gives `7 7 7` | uses only the first count, gives `7 7` |
| Empty Int64 count vector, scalar source `7` | empty Int64 vector | cannot reshape empty to length one |

Public native copy rank-lifts left arguments above vector rank before the
internal atom/list control check; that check alone is not its admission rule.
Two further controls reject on both sides, with different diagnostics:
negative scalar count on a nonempty pair (native nonnegative error versus
phrase gather bounds), and empty counts on a nonempty pair (native length
error versus phrase reshape error). Float64 `2.0`, near-integer
`2.000000000000001`, and Bool `true` are admitted and match on the pair;
these three observations do not establish the native conversion contract.

Metadata-only limit probes avoid large allocations:

- For each source dtype, count `Int.MAX` on shape `[0, Int.MAX, Int.MAX]`
  agrees, as does count `2` on `[2, 0, Int.MAX]`, producing `[4, 0, Int.MAX]`.
- For each dtype, native count `Int.MAX` on `[1, 0]` succeeds with
  `[Int.MAX, 0]`; the phrase rejects the byte count for its Int64 site vector.
  Native zero copies of `[Int.MAX, 0]` succeed with `[0, 0]`; the phrase
  rejects the byte count while reshaping its counts. These are six success
  versus error mismatches, **inside** the broad scalar-count domain.
- Count `Int.MAX` on `[2, 0]` is rejected by both, with native copy-product
  overflow versus phrase addition overflow. Counts `[Int.MAX, 1]` on that
  source also reject, naming `copy` versus `addition`. Count `Int.MAX` on
  scalar Int64 `7` rejects storage-byte overflow on both sides.

Evidence applies to base `51c525c258e37b1e764df1b9ed5854431bab9890` plus
these four trial files. Untested: all atom values, large nonempty allocations,
all representable counts/shapes, malformed storage, arbitrary Float64 count
conversion and use beneath valence/rank/identity-inspecting modifiers. Full
test, demo and package suites are intentionally skipped for this isolated
trial. The [derivation backlog](derivation-backlog.md) records the checked fragment.
