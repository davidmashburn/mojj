# Stable two-column integer row grade (J3)

[rowgrade.mojj](rowgrade.mojj) orders a rank-two `n × 2` Int64 table by
`(parent, orderKey)`. [billing.mojj](billing.mojj) uses that permutation to
gather aligned synthetic billing record IDs. It uses existing words only;
there is no core change or new public syntax.

The phrase grades the less significant `orderKey` column first, gathers
`parent` over that permutation, then stably grades the gathered parents and
gathers the first permutation with the second. Thus secondary order survives
within each parent, and identical rows retain their original record-ID order.
Descending applies descending grade at **both** stages; reversing the final
ascending permutation would reverse identical rows too.

The vector grade phrases come from
[integer-grade](../integer-grade/README.md): ascending is `numpy_argsort`,
descending is ascending grade after `_1 - key`. That transform reverses
Int64 order and swaps its endpoints exactly, without overflowing or converting
to floating point. Rank-two `numpy_argsort` alone sorts within each row; it
does not provide this row comparison.

The billing fixture's six displays are checked, including both gathered key
tables. Its permutations and aligned IDs are:

| Direction | Original row indices | Billing IDs |
| --- | --- | --- |
| Ascending | `3 8 6 1 5 2 7 0 4 9` | `504 509 507 502 506 503 508 501 505 510` |
| Descending | `9 0 4 2 7 1 5 6 3 8` | `510 501 505 503 508 502 506 507 504 509` |

For example, identical `(20, 2)` rows keep IDs `501 505` in both directions.
The fixture deliberately interleaves parents and gives each parent's secondary
keys a different unsorted arrangement. A second case reorders rows and IDs
together to check that tie order follows the input rather than the IDs.

## Boundary and exclusions

- The contract is exactly two Int64 key columns and a same-length Int64 ID
  vector. Zero rows (`0 × 2`) and one row work. IDs are payload, never keys.
- Columns are extracted by scalar gather of positions 0 and 1 after transpose.
  The phrase does not validate a table schema: a wider table silently ignores
  later columns. The checker pins a width-three counterexample: rows
  `(4, 2, 9), (4, 2, -9)` yield ascending indices `0 1`, whereas J's full-row
  grade yields `1 0`. Wider rows are unsupported.
- Zero columns are unsupported by the phrase: `0 × 0` and `3 × 0` fail with
  `gather index out of range` in both directions. Separate J rank-two probes
  return the identity permutations `[]` and `[0, 1, 2]`, respectively: all
  empty rows compare equal. Zero rows and zero columns are different cases.
- No Float64, NaN, heterogeneous-key, arbitrary-rank, or performance claim.
  This trial does not widen the domain of grade.

## Repeatable check

With the [checksum-pinned J runtime](../../reference/README.md) installed:

```sh
pixi run python tests/trials/integer-row-grade/check.py
pixi run mojj run tests/trials/integer-row-grade/billing.mojj
```

Use `--jconsole /path/to/j64/jconsole` to reuse an existing runtime; its
executable and both libraries must match `tests/reference/runtime.json`, and
the runtime version must match too. `--mojo /path/to/mojo` can select the
compiler in an **activated** Pixi environment. The checker compiles this
checkout's `src/`, reuses the reference noun/serialization/runtime helpers
and the CLI's verb expansion, and removes its trial-local temporary directory.
It does not download J or create a root-level build directory.

Every supported case compares exact permutations, gathered key tables and
aligned IDs, including rank, shape and Int64 dtype, against **both** J's
rank-two `/:` / `\:` and independent stable Python tuple ordering. Missing,
extra or duplicate result IDs fail the check. The checker also evaluates every
display line in `billing.mojj` through Mojj's Session API and reconciles it
with the independent billing expectation.

The bounded corpus has eight named cases (billing, reordered ties, empty,
singleton, identical rows with unsorted distinguishable IDs, both Int64
endpoints in both columns, neighbors above `2**53`, and 41 merge-spanning
tie-heavy rows), plus all 85 length-0-through-3 sequences over four signed
two-column rows. The two references use direct row comparison, not the
two-pass algorithm being tested.

## Verification record

On 2026-12-11, the focused checker passed on Darwin arm64, Mojo 1.1.0
(`8189361e`), Python 3.15.2 and checksum-verified J 9.6.3
(`j9.6.3/j64arm/darwin/commercial/www.jsoftware.com/2026-02-02T04:34:00/clang-17-0-0/SLEEF=1`).
It compiled this checkout's library at `218dd0389059605bdd8febf27f4295efafdd252b`
with only this directory's uncommitted additions. The invocation used an
existing activated Pixi environment and `--jconsole` pointing to the existing
pinned runtime; an initial unactivated compiler invocation could not find `std`.

- **Passed:** 93 supported cases × two directions × three outputs = 558 exact
  results, six billing fixture displays, four zero-column probes in each
  runtime, and six width-three witness outputs in each runtime. Result identities
  reconcile to 568 J records and 574 Mojj records; no duplicate or extra IDs.
- A separate public CLI run loaded the `rowgrade` module and produced all six
  billing displays in the expected order.
- **Skipped:** full `test`, `demo` and `package-smoke` suites (no core changes),
  interactive REPL use, Float64/NaN behavior, other ranks and widths, Linux
  and performance measurements.
- **Confidence:** high for the bounded two-column Int64 finding, supported by
  exact agreement with two independent row-order references, stable duplicate
  IDs and endpoint probes. This is experimental evidence, not exhaustive Int64
  coverage; a counterexample or a change to vector comparison/stability would
  require rechecking. No broader row-grade API is proposed here.
