# Separate take traversal from atom storage

The [first span experiment](../take-lowering/README.md) changed both traversal and atom storage. This small 2×2 experiment varies them independently on the same signed-take inputs. It reuses the reference count/shape/offset rules and the existing typed span implementation, leaving both earlier directories unchanged.

| | Boxed append | Direct typed storage |
| --- | --- | --- |
| Per atom | Map every result coordinate, check bounds, form its source address and append a scalar noun or cached typed fill noun. | Use the same mapping loop, initialize typed result storage, and write a valid atom directly at its result position. |
| Per span | Map outer coordinates once per row; append the left fill, the valid source span as scalar nouns, and the right fill. | Map outer coordinates once per row; initialize typed result storage and copy valid raw typed spans. |

The per-atom candidates share one function with a compile-time storage choice, so their coordinate enumeration and bounds/address calculation are identical. Both boxed candidates cache their typed fill noun. Both typed candidates initialize the full result and overwrite valid positions. Typed direct copying includes dtype dispatch per call to the span-copy helper: once per atom for the per-atom candidate and once per row for the span candidate. The storage axis includes scalar boxing, append growth versus fixed allocation, and zero initialization versus append fill. It does not isolate those components individually. [Candidate implementations](candidates.mojo)

## Reproduce and verify

Run from the repository root in the pinned environment:

```sh
pixi run mojo run --fp-mode contract=off -j 1 -I src -I tests/trials/take-reference -I tests/trials/take-lowering tests/trials/take-traversal-cost/checks.mojo
```

The oracle requires matching shape, dtype, atom bits, acceptance/rejection and error text for all four candidates. The sweep uses all 6,560 baseline control/source combinations, including signed zeros, two NaN bit patterns, Int64 extrema, Bool and typed empty data. Additional cases check the empty `(Int.MAX,2,0)` source with nonempty and empty output, and signed infinite controls. The three benchmark fixtures also pass exact oracle comparison before timing.

On revision `ca8e421`, all four candidates passed the **6,560**-case sweep: **3,482** accepted results matched shape, dtype and atom bits, and **3,078** rejections matched error text. The three additional boundary inputs and all three benchmark fixtures also passed.

The following are nanoseconds per call on Apple M4, Darwin arm64, Mojo 1.1.0 (`8189361e`).

| Counts | Batch | Atom boxed | Atom typed | Span boxed | Span typed |
| --- | ---: | ---: | ---: | ---: | ---: |
| `[96,-192]` | 1 | 442,285 | 308,571 | 304,571 | 31,142 |
| `[96,-192]` | 2 | 442,285 | 307,285 | 284,428 | 32,142 |
| `[96,-192]` | 3 | 455,428 | 297,857 | 297,857 | 30,714 |
| `[96,-192]` | 4 | 453,000 | 300,142 | 291,571 | 31,285 |
| `[-160,320]` | 1 | 1,066,285 | 610,285 | 657,571 | 52,857 |
| `[-160,320]` | 2 | 1,051,285 | 602,000 | 655,285 | 53,000 |
| `[-160,320]` | 3 | 1,057,142 | 610,285 | 655,714 | 62,428 |
| `[-160,320]` | 4 | 1,061,285 | 603,571 | 728,142 | 53,142 |
| `[96,-1]` | 1 | 4,285 | 2,142 | 3,571 | 2,285 |
| `[96,-1]` | 2 | 4,142 | 2,714 | 3,142 | 2,285 |
| `[96,-1]` | 3 | 3,571 | 2,571 | 3,285 | 2,714 |
| `[96,-1]` | 4 | 3,714 | 2,142 | 3,142 | 2,142 |

On both wide-row fixtures, span traversal improved both storage variants in every batch, and direct typed storage improved both traversal variants in every batch. Width-one typed traversal had mixed ordering: spans were slower in two batches, faster in one and tied in one. The narrow result supports the predicted loss of row amortization. The large gain in the earlier experiment therefore cannot be attributed solely to either fewer coordinate calculations or typed storage. These are observations from these fixtures, without a general performance claim.

A second run on the same host again placed typed spans first on both wide inputs. At width one it recorded 1,428–1,571 ns/call for typed spans and 2,142–2,428 ns/call for typed per-atom traversal. The width-one ordering therefore varied between runs. The structural bound predicts how many coordinates can be reused, while these short timings also reflect constants and host activity.

## Cost interpretation

Let `r` be effective rank, `M` result atoms and `F` result rows. The per-atom candidates perform O(rM) coordinate work; the span candidates perform O(rF) coordinate work plus O(M) output handling. All use O(r) scratch beyond the output. Boxed candidates create a scalar noun for each copied atom and append one atom at a time; typed candidates allocate and zero the output and then copy the valid atoms. These loops do not materialize an O(M) source-offset list.

All timings use a `(128,256)` row-major Int64 source. Counts `[96,-192]` produce 96 rows of width 192 without padding. Counts `[-160,320]` produce 160 rows of width 320, including leading row padding and trailing column padding. The narrow-row fixture `[96,-1]` produces 96 rows of width one, where spans cannot amortize mapping across a row. Each of four batches rotates the four candidates through every execution position, averages seven complete calls, and reads a middle output atom from each call.

This is a bounded implementation comparison. Wider rows can amortize traversal work; width one leaves O(rM) mapping in either traversal. Absolute timings also include control conversion, shape preparation and allocation. Host activity was not isolated. No allocation profiler, statistical confidence interval, general cross-platform claim or production optimization is supplied. These additional candidates have not been replayed through the full rank/insertion boundary suite or parser/modifier contexts; earlier experiments cover those contexts for their own candidates. Full core test/demo/package suites were skipped for this research-only directory.
