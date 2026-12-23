# Maintaining a minimum or maximum after edits

**Rescan the five-value scratchpad for either extremum.** The frequency index
retained 1,048,616 extra bytes and never recovered setup cost at that size.
For 1,048,576 values, consider indexing when the producer knows the old and
new values, edits stay sparse and the extra memory is acceptable. Both modes
recovered setup after two sparse revisions in each repeat. Full replacement favored a rescan.

This standalone experiment uses the [mean-of-squares trial](INCREMENTAL.md)
integer domain of −65,536 through 65,536. The index stores 131,073 native
integer counts and a high-water mark. Updates decrement the old bin and
increment the new one. After all edits, the search descends past empty bins
until it finds a live maximum. Removing one of two equal maxima therefore
keeps the answer. Removing the last may scan the entire domain.

The same index handles minima by storing negated keys and negating the
result. The domain is symmetric, so neither negation can overflow. An empty
index returns a sentinel outside the domain (−65,537 for maximum and 65,537
for minimum). These are internal trial values. Each mode checks the first
and last removal of a tied extremum against an independent rescan, deletes
the remaining values, then repopulates the index and replaces both endpoints.

For a producer that needs **both** endpoints, the [block
trial](../tests/trials/incremental-range/README.md) stores one pair per block,
covers the full native integer range and tags each completion with the active
dataset, revision and formula. At 1,048,576 values it retained 16,464 bytes
with blocks of 1,024. For a smaller example with 4,096 values and width 64,
changing 64 adjacent positions favored the index. Spacing those edits one
per block favored a scan.

The same trial measures complete publication including a vector copy.
An unordered log of 16,384 writes into a window of 8,192 positions in a
million values beat a scan in 81 of 82 paired samples. Spreading the same
number of random draws over the full vector cut that to 14. Comparing
snapshots to find the changes gave no meaningful advantage over scanning
in this sweep. Both approaches remain experimental.

## Maximum measurements

The table records the original maximum-only trial at `03d924c`. It does
not establish timings for minimum or the revised harness.

Apple M4, macOS 27.2.1, Mojo 1.1.0, default optimization level 3. First run
times are median/p95 in nanoseconds per revision, truncated to whole ns.
Setup measures one fresh index. Wins count the 41 matched blocks in which
the index beat rescanning. Break-even divides median setup by the median
paired saving per revision and rounds up. A dash means no median saving.

| Values | Edits | Rescan | Index | Setup | Wins | Break-even |
|---:|---|---:|---:|---:|---:|---:|
| 5 | 1 | 3/7 | 4/7 | 9,375/11,083 | 0 | — |
| 5 | all | 17/18 | 17/17 | 9,459/10,167 | 3 | — |
| 5 | 1, wide gap | 5/15 | 11,546/19,333 | 9,459/16,416 | 0 | — |
| 1,048,576 | 1 | 845,812/996,646 | 73/166 | 1,601,542/2,334,958 | 41 | 2 |
| 1,048,576 | 64 | 876,822/1,345,000 | 718/927 | 1,688,167/2,500,458 | 41 | 2 |
| 1,048,576 | 25% | 1,167,552/1,346,625 | 933,250/1,268,479 | 1,366,334/1,766,750 | 35 | 6 |
| 1,048,576 | all | 2,112,927/2,689,937 | 3,324,104/4,063,833 | 1,278,834/1,692,667 | 0 | — |
| 1,048,576 | 1, wide gap | 782,041/962,239 | 13,552/29,770 | 1,153,209/1,887,625 | 41 | 2 |

A second run gave the same break-even counts. At one million values with
64 edits, median index time varied from 645 to 718 ns and rescan time from
719 to 877 µs. The shared host and short timings limit finer comparisons.

The probe alternates method order. Each block averages 512 revisions at
length five, eight for its wide-gap case and four at length 1,048,576.
Single edits raise two cells to 7 in succession and then lower each,
exercising a duplicate maximum and its last removal. The wide-gap variant
uses both domain endpoints. Larger edits flip signs in a contiguous region
of a repeating 1–5 vector. The harness compares every result and both final
vectors. Separate checks delete repeated maxima through an empty vector
and restore the upper endpoint after a full-range drop.

Timings include generating positions, reading old values and writing edits
to a resident vector. They exclude discovering edits from snapshots,
transport and copying the source vector. Memory counts the index structure
and measured counter capacity, excluding the shared input requirement and
allocator overhead. Values are trusted and bounded. These traces do not
establish a general crossover or cover floating-point extrema.

## Minimum and maximum on the revised harness

On December 21 the mirrored minimum and maximum runs checked each
answer and final vector against rescanning. Both used the same host and
compiler as above. The ranges below span **two runs per mode**. Timings
are the block medians in nanoseconds per revision for minimum. Wins and
break-even counts use paired blocks, as in the original trial.

| Values | Edits | Minimum scan | Minimum index | Minimum wins out of 41 | Minimum break-even | Maximum break-even |
|---:|---|---:|---:|---:|---:|---:|
| 5 | 1 | 3–4 | 4 | 0 | — | — |
| 5 | all | 17–18 | 17–19 | 2–7 | — | — |
| 5 | 1, wide gap | 5 | 10,828–11,479 | 0 | — | — |
| 1,048,576 | 1 | 678,635–681,375 | 10–21 | 41 | 2 | 2 |
| 1,048,576 | 64 | 654,875–678,177 | 406–437 | 41 | 2 | 2 |
| 1,048,576 | 262,144 | 891,354–955,312 | 758,020–807,375 | 38–40 | 8 | 8–9 |
| 1,048,576 | all | 1,683,354–1,900,458 | 3,059,552–3,505,896 | 0 | — | — |
| 1,048,576 | 1, wide gap | 628,791–679,135 | 9,958–10,760 | 41 | 2 | 2 |

Each index retained 1,048,616 bytes. Replacing the last copy of an
extremum across a wide gap can cost thousands of nanoseconds even at five
values. On the million-value vector the rescan still cost more in every
wide-gap block. Full replacement favored scanning in all four runs. Treat
the single-digit timings as rough measurements on a shared host.

## Reproduce

From the Mojj root, run the correctness checks without timing. These also
replay single, partial and full replacements against both scans. Omit
`--check` to time maximum, or pass `--minimum` to time the mirrored edits
against a direct minimum scan. Run each timed variant twice on an idle host.

```sh
mkdir -p build
pixi run mojo build --fp-mode contract=off tests/perf/incremental_extrema.mojo -o build/incremental_extrema
build/incremental_extrema --check
```
