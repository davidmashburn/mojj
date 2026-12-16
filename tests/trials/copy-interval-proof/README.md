# Counted-copy interval lookup

From the repository root, replay with the existing Lean 4.36.0 binary:

```sh
"$HOME/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean" tests/trials/copy-interval-proof/CopyInterval.lean
```

Only the toolchain's bundled `Std` is imported; no Lake project, downloads,
dependencies, or toolchain changes are needed.

`lookup_eq_first_strict_upper` proves, for every `counts : List Nat` and
`query : Nat`, that `(expand counts)[query]? = prefixLookup counts query`.
`expandFrom` independently concatenates `count[i]` copies of source index `i`.
`cumulativeFrom` builds inclusive cumulative sums; `prefixLookup` uses
`List.findIdx?` to select the **first** endpoint strictly greater than `query`.
Neither definition uses the other.

The theorem has no positivity or in-range premise. Empty lists, zero counts,
duplicate endpoints, exact boundaries, and out-of-range queries are covered.
`prefixLookup_none_iff` proves that the result is `none` exactly when
`counts.sum ≤ query`. Nine kernel-checked examples illustrate these cases.

The four `#print axioms` commands report only Lean's standard `propext` and
`Quot.sound` (the length lemma uses only `propext`). There are no custom axiom
declarations, proof placeholders, or native-evaluation proof shortcuts.

This proves the mathematical natural-number list model. It does not verify
Mojo code, a binary-search implementation, count admission/conversion, scalar
extension, shapes, machine overflow, allocation feasibility, or performance.
The full Mojo suites are outside this trial and were not run.
