# Copy endpoint binary-search model

This standalone Lean 4.36.0 model follows the loop in
[`copy-reference/models.mojo`](../copy-reference/models.mojo): initialize
`lower = 0`, `upper = n`; while `lower < upper`, set
`middle = lower + (upper - lower) / 2`; when `endpoint middle <= query`, set
`lower = middle + 1`, otherwise set `upper = middle`; return `lower`.

`CopySearch.lean` uses natural numbers and structural recursion with `n` fuel.
The explicit invariant is `lower <= cutoff <= upper <= n`, a partition
`endpoint i <= query` iff `i < cutoff` on valid indices, and
`upper - lower <= remainingFuel`. Each active branch keeps the cutoff and
decreases the interval enough to preserve the fuel bound. Exhausting fuel
therefore implies the interval has collapsed, so the fuel is a termination
device rather than a change to the loop's result.

`monotone_partition` constructs a suitable cutoff for every query and finite
length of a monotone sequence. `search_first_strict_upper` proves that the result
is at most `n`, every earlier endpoint is at most the query, and the result's
endpoint is strictly greater than the query when the result is less than `n`.
Otherwise it returns `n`. Duplicate endpoints, empty input, exact boundaries
and queries beyond the last endpoint are included.

`prefixEndpoint` builds inclusive cumulative sums from arbitrary natural-number
counts. `prefix_monotone` and `prefix_search_correct` connect the search to these
endpoints without an assumed arbitrary cutoff. The infinite count function is
only read through its first `n` entries; a finite count list can be extended by
zeroes. This does not prove the separate expansion/list-lookup equivalence in
the adjacent interval experiment.

Reproduce from the repository root, with the installed toolchain explicitly:

```sh
~/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean tests/trials/copy-search-proof/CopySearch.lean
```

The complete file checked successfully with exit code 0 on Lean 4.36.0. It
prints the axioms of all five theorems: `propext` and `Quot.sound`, plus
`Classical.choice` for cutoff existence and the two result theorems. No
`sorryAx` or custom axioms occur. The three boundary examples also checked.

This is a checked mathematical translation of the loop, not verified Mojo code.
It assumes nonnegative counts/query, exact natural arithmetic and valid endpoint
access. Mojo admission, machine-integer overflow, allocation, source-index
integration and translation equivalence are not proved here. No dependencies
were installed, and no project tests or Mojo compiler were run for this unit.
