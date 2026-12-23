# Keep both extrema by position

This experiment asks whether a materializer can update **both** extrema
without retaining a second copy of its integer vector or allocating a bin
per possible value. It can, if it already knows which positions changed.
The benefit depends on how many blocks those edits touch.

## Contract

[BlockRange](blocks.mojo) owns one pair of native integers per block and a
tagged completion. The input is a rank-one `List[Int]`. Each local revision
identifies one immutable materialization during the synchronous call. Start
a new instance on a dataset or formula change, incrementing the corresponding
version even when the formula changes back. Check `matches` against the active
request before publishing. A result with `count == 0` has no endpoints.
Its internal interval is inverted, so a single `Int.MIN` or `Int.MAX` remains
distinguishable from an empty vector. No key is negated or subtracted.

Use `update` to rebuild. For successive revisions of equal length,
`update_changed` takes **all** replaced positions, sorted and unique. An
omitted edit can leave an untouched block stale. Use a full update when
completeness is uncertain. Negative revisions raise. Redelivery and older
revisions return the latest result. An initial call, gap, wrong base,
length change or malformed list rebuilds from the supplied vector.
The check covers removal of the first and last tied endpoints, empty
transitions, invalidations and 6,400 updates per method across five widths.

`update_touched` accepts a complete write log in any order, including repeated
positions. It marks a block dirty with an inverted interval and rereads the
final block once. It has the same fallback rules and completeness requirement.
`update_between` takes the **exact** previous vector and the new vector.
A missing or incorrect base revision or size forces a rebuild. Providing the
wrong contents for a valid base can leave stale results. Comparison stops
at the first difference in each block and then rescans that block. This
method is linear even if the two snapshots are identical.

For n values, k indices, block width w and b touched blocks, each indexed update
validates the indices, rescans each affected block once and merges all
summaries. Work is O(k + b × w + ceil(n/w)), with O(ceil(n/w)) retained
pairs. A full rebuild reads all n values. No source pointer survives a call.

## M4 observations

[Raw paired samples](m4.csv.gz) from macOS 27.2.1 arm64, Mojo 1.1.0,
default release build, shared host. The index and one-pass scan both edit
their own identical producer vectors. Timing starts **after** preparing
the sorted positions. Each edit complements an integer, so it always
changes. Within a sample the same positions toggle back and forth for 512
revisions at length 5, 16 at 4,096 and one at 1,048,576. The next sample
advances the start position. Scattered edits use stride n/k. No random
trace or cost of finding edits is represented.

The 4,428 paired samples covered 285,360 revisions per method. The harness
checks both endpoints at every step and a cold build after each pair.
Method order alternates within 41 samples and reverses in the second trial,
as does width order. `scan_ns` and `index_ns` cover all repetitions in a
sample. `setup_ns` covers one fresh build. The report divides median setup by
the median paired saving per revision and rounds up when positive. This
charges the full build and excludes destruction. Byte counts include the
state and block capacity, excluding producer and benchmark storage.

| Values | Edits | Width | Index bytes | Median scan/index, two trials | Index wins out of 41 |
| ---: | --- | ---: | ---: | ---: | ---: |
| 5 | 1 | 64 | 96 | 0.67, 0.68 | 0, 0 |
| 4,096 | 64 adjacent | 64 | 1,104 | 13.17, 11.88 | 41, 41 |
| 4,096 | 64 spaced | 64 | 1,104 | 0.97, 0.97 | 2, 2 |
| 1,048,576 | 64 adjacent | 64 | 262,224 | 75.14, 78.11 | 41, 41 |
| 1,048,576 | 64 adjacent | 1,024 | 16,464 | 461.64, 412.41 | 41, 41 |
| 1,048,576 | 64 spaced | 64 | 262,224 | 49.72, 49.00 | 41, 41 |
| 1,048,576 | 64 spaced | 1,024 | 16,464 | 14.18, 14.04 | 41, 41 |

At one million values, all sampled widths recovered setup within two
revisions for one or 64 edits. Wide blocks reduced the number of summaries
to merge, while spaced edits made the wider blocks expensive to reread.
At 4,096 values the 64 spaced edits touch every 64-value block. A plain
scan won both medians there and at every size for full replacement.
Use a scan for five values. Measure the actual edit pattern and extraction
cost before adopting a block width. The separate frequency trial measures
one extremum and a bounded domain, so its timings are not a direct comparison.

## When a producer publishes a fresh vector

[events.mojo](events.mojo) charges all three paths for copying the entire
previous vector, applying writes and producing both endpoints. Only the
write-log path pays for allocating and filling a list of positions. The
comparison path reads both snapshots. Each producer starts with zeros and
uses the same draws with replacement within a moving window of the given
span. A write need not change a value. The generator derives both position
and value from the same draw. The three methods rotate order across samples.
The harness checks each pair of endpoints and the final vectors.

[Publication samples](events-m4.csv.gz) cover two seeds on the same shared
M4 with the default release build. Each method completed 93,726 revisions in
1,312 paired samples using the repeat counts above. Each entry below gives
both seeds' medians of the paired scan time divided by the alternative time.
Above one favors the alternative. Initial setup is timed separately. The
report estimates revisions to recover setup by dividing median setup by
median paired savings per revision and rounding up when savings are positive.

| Values | Width | Writes | Span | Compare snapshots | Write log | Log wins of 41 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 5 | 64 | 1 | 5 | 0.75, 0.76 | 0.49, 0.49 | 0, 0 |
| 4,096 | 64 | 64 | 4,096 | 0.80, 0.80 | 1.27, 1.27 | 41, 41 |
| 4,096 | 64 | 64 | 32 | 0.97, 0.97 | 3.70, 3.31 | 41, 41 |
| 1,048,576 | 1,024 | 1 | 1,048,576 | 1.00, 1.00 | 5.08, 5.54 | 41, 41 |
| 1,048,576 | 1,024 | 16,384 | 1,048,576 | 0.88, 0.89 | 0.88, 0.89 | 5, 9 |
| 1,048,576 | 1,024 | 16,384 | 8,192 | 1.00, 0.98 | 3.56, 3.20 | 41, 40 |

Use a scan when only snapshots are available. The largest median advantage
for comparison was below 0.1%. For one write to a million values the log
recovered setup in one or two revisions. At 16,384 writes, locality reversed
the conclusion. A producer that already knows the positions has the best
case for testing an index. No automatic threshold follows from these runs.

## Reproduce

From the repository root, using a temporary directory for the executable.

```sh
trial=tests/trials/incremental-range
work=$(mktemp -d)
pixi run --locked mojo run "$trial/check.mojo"
pixi run --locked mojo build -I tests/perf "$trial/timing.mojo" -o "$work/range"
"$work/range" > "$work/samples.csv"
python3 "$trial/report.py" "$work/samples.csv"
python3 "$trial/report.py" "$trial/m4.csv.gz"
pixi run --locked mojo build -I tests/perf "$trial/events.mojo" -o "$work/events"
"$work/events" > "$work/events.csv"
python3 "$trial/events.py" "$work/events.csv"
python3 "$trial/events.py" "$trial/events-m4.csv.gz"
```
