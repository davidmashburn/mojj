# Can the reader recover the rank scope?

**All 41 new diagrams gave distinct closed verbs** in the [rank
trial](README.md). Mojj accepted every reconstruction. Printing them again
gave the same calls, argument order, cell occurrences and rank literals.
Only the parser’s local node numbers may change. Ten additional controls
round-tripped, including dyads, nested ranks and a two-slot literal with
an extra space.

The [decoder](replay.py) sees only the text. It reads arguments in the
surrounding scope, then binds fresh cell names for the body. That body
can use only its own cells. The decoder checks the active slots against
the written vector and keeps the entire vector, including unused slots.
It recovers a verb for each body so rank still has a verb to modify.
The check compares diagrams after a native reparse. It cannot recover
original aliases, redundant parentheses or the choice of `"` versus `rank`.

## Losing one pair of parentheses

Both sources parse. On the Float64 vector `2 3 4`, their reconstructed
verbs gave different shapes and values.

| Source | Verb recovered from the diagram | Native rows |
| --- | --- | --- |
| `(right laminate square) rank 0` | `(((right) (laminate) (square)) rank 0)` | `2 4` / `3 9` / `4 16` |
| `right laminate square rank 0` | `((right) (laminate) ((square) rank 0))` | `2 3 4` / `4 9 16` |

Rank in the second line governs only `square`. A third reconstructed verb,
`reverse rank _1`, left the vector unchanged. The trial rejected five
corrupted diagrams by changing the active slot, shadowing a cell, referring
to an outer cell inside the nested body, dropping a delimiter, or using
the right cell twice in place of left and right. Changing the inactive
monad slot in a dyad preserved validity and changed the recovered vector.

Run `python3 -B research/coverage/rank/replay.py ../mojj ../moxi` from the
planning checkout with the same pinned archives and Pixi environment.
Only those three reconstructed examples were evaluated. The round trip
checks structure for the sampled diagrams, with the same viewer at both
ends. It cannot establish general semantic equivalence or readability.
