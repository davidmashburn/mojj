# Keep rank around the call it governs

**Show rank when exposing a verb’s argument flow.** On the [same 439
bodies](../README.md), the named-call viewer with `insert` first stopped
at rank in 48 cases. Keeping the rank and opening its operand recovered 41.
Of these, 38 expose two or more named calls. That takes the conservative
count from **315 to 353 of 439**. Counting the three single verbs with an
explicit rank (`reverse rank 2`, `gather rank 1`, `reverse rank _1`) gives
**356 of 439**. Twelve original opaque roots stay excluded and 71 bodies
still decline. All 327 previously emitted displays stayed byte-identical.

## A difference the reader can check

Applying each verb to the Float64 vector `2 3 4` gave these native results.

| Verb | Shape | Rows |
| --- | --- | --- |
| `right laminate square` | 2×3 | `2 3 4` / `4 9 16` |
| `(right laminate square) rank 0` | 3×2 | `2 4` / `3 9` / `4 16` |
| `(right rank 0) laminate (square rank 0)` | 2×3 | `2 3 4` / `4 9 16` |
| `right (append rank _1) square` | 3×2 | `2 4` / `3 9` / `4 16` |

In the second row each cell produces a pair. Removing rank or pushing it
into both arms leaves laminate outside that scope and changes the result.
The fourth row agrees on this input. With matrix inputs, relative rank
`_1` selects rows. See the [assembly checks](../../assembly/README.md).

```text
(right laminate square) rank 0
rank{0}[M=0](X){y6 → «laminate»(«right»(y6), «square»(y6))}

(numpy.sum rank 1) of (0 2 1 bind transpose)
rank{1}[M=1](«transpose»({0 2 1}, X)){y6 → «numpy.sum»(y6)}

right (append rank 2 0 _1) square
rank{2 0 _1}[L=0, R=_1](«right»(X), «square»(X)){x5, y5 → «append»(x5, y5)}
```

The braces after `rank` preserve the literal, including inactive slots.
Both `"` and `rank` display as `rank`. Brackets identify the active slots.
One value applies throughout. Two give left and right, with right also
used for a monad. Three give monad, left and right. A negative value is
relative to the corresponding argument’s rank, floored at zero. `_` selects
the whole argument. The local names after the arguments stand for cells.
Mojj still handles frame agreement, empty frames and result assembly.

The [text decoder](REPLAY.md) recovered the scope of all 41 diagrams.
Removing a pair of parentheses can still give a valid verb with a different shape.

## Replay

From the planning checkout, run
`python3 research/coverage/rank/trial.py ../mojj ../moxi`.
The [trial](trial.py) reuses the archived coverage probe (Mojj `a65aa6b5`,
Moxi `f8d02152`) and the existing Pixi environment. It checks native shapes
and values for the four rows, native pair and triple slot selection, nested
scopes, spelling and refusal without a linked literal. The 44 recovered
rank occurrences in displays are all monadic. Dyadic cases are separate
controls. The trial measures structural coverage only. It does not execute
the corpus, render a UI, or measure reader comprehension.
