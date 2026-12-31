# Can a reader recover the calls from the diagram?

**309 of 315** distinct diagrams from the [coverage trial](README.md)
reconstructed as noun sentences in Mojj's session parser. All 315 yielded
distinct strings. In six cases, writing out the calls exceeded the parser's
64-node limit. For example, the variance expression repeats the centered
argument under both `numpy.sum` and `tally of ravel`, growing from 184 to 472
bytes. Keep the original expression for execution.

The decoder sees only the displayed text. It binds `X` to `sample`, retains
the literal and verb spellings, and uses argument count and order to put
each call back into Mojj syntax. For example,

```text
(times insert) of (0 bind less)
«insert[times]»(«less»({0}, X))
((times insert) ((0) (less) sample))
```

## Native spot check

We chose seven bodies with bounded allocations and ran each on six inputs.
The original verb used `Expr.monad`. The reconstructed sentence used
`evaluate` with the same noun in a session. The pinned phrase-ledger
comparator checks dtype, dimensions, length and values, including Float64
bits. Exceptions must match in full.

| Original verb | Same value | Same error |
| --- | ---: | ---: |
| `times reflex` | 6 | 0 |
| `numpy.minimum bind _0.0` | 3 | 3 |
| `0 2 1 bind transpose` | 1 | 5 |
| `(times insert) of (0 bind less)` | 6 | 0 |
| `numpy.argsort gather right` | 6 | 0 |
| `numpy.transpose right numpy.mean` | 3 | 3 |
| `(0 bind gather) of (1 bind take)` | 6 | 0 |

Inputs were an Int scalar and vector, a Bool vector and three Float64
arrays (empty vector, 2×2 with negative zero, 2×1×2). Six failures required
Float64 and five rejected transpose axes. **31 value matches, 11 matching
errors, no disagreements.** Only seven bodies were evaluated. Parsing the
rest cannot verify argument order, valence, evaluation order or error
behavior. Both sides share the same Mojj implementation. A larger 24-body
build hit a 150-second limit.

## Reproduce

From the planning checkout with the existing Pixi environment, run
`python3 -B research/coverage/replay.py ../mojj ../moxi`. Add
`--syntax-only` to skip the seven-body compile. This uses the same archived
Mojj `a65aa6b5` and Moxi `f8d02152` as the coverage trial. The script checks
the parser and comparison counts and prints each rejected source.
