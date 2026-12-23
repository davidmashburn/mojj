# Incremental mean of squares

Use `Expr["mean of square"].reduce(values)` by default. For repeated sparse
replacements with trustworthy changed positions, import the opt-in experiment.

```mojo
from mojj.incremental import SquareMean

var state = SquareMean(dataset_version=7, formula_version=3)
var values: List[Float64] = [1, 2, 3, 4, 5]
_ = state.update(0, values)                       # 11
values[2] = 7
_ = state.update_changed(0, 1, values, [2])       # 19
var completion = state.result()
# Compare with the active request when the completion arrives.
if completion.matches(dataset_version=7, revision=1, formula_version=3):
    print(completion.value)
_ = values.pop(2)
_ = state.update(2, values)                       # 11.5
```

Create a fresh instance on restart, dataset change or formula edit. Assign a
new dataset version when restarting a revision counter. Advance the formula
version on every edit, even when returning to the original expression. Both
versions default to zero for a single calculation without competing requests.
Keep them fixed for the lifetime of the instance.

Feed nonnegative, monotonic local revisions of the *visible vector*.
A revision names one
immutable materialization. Duplicate and late revisions return the current
answer. A skipped revision or wrong base rebuilds from the supplied values.
For local requests, `matches` checks all three identifiers and rejects a
snapshot taken before the first update. The evaluator version and numerical
settings belong to the result type. Check those separately when exchanging
results across builds.

- `update` scans matching ends and replaces the changed interval atomically.
  Insertions and deletions copy the new snapshot. A no-op still scans.
- `update_changed` requires a complete, increasing list of changed indices.
  It validates order and bounds and rebuilds on malformed indices or length
  changes. **Omitted changes are undetectable without scanning.** Use
  `update` whenever the producer cannot guarantee completeness.
- `update_touched` accepts a complete list in any order, including repeated
  positions and edits that canceled out. Supply the **final vector** and
  every touched position from one visible revision. For example, after
  replacing slots 2, 0 and 2 again, call
  `state.update_touched(0, 1, values, [2, 0, 2])`. Raw messages that
  have yet to be applied do not identify a materialized revision.
- `describe()` reports the phrase and current eligibility. When `exact` is
  true, inspect `sum_squares` and `count` before division. When false the
  numerator is unavailable and the answer comes from the real batch phrase.
  A subsequent eligible revision rebuilds automatically.

Each finite integral Float64 of magnitude at most 65,536 converts exactly
to Int64 before multiplication. A square is at most 2^32. Up to 2^21
elements sum to at most 2^53, exactly representable in both types. Removing
old contributions before adding new ones keeps every partial total inside
that interval. This also makes the batch summation order immaterial. Division
uses Float64 and empty input yields NaN. Squaring either zero gives positive
zero. Fractional values, NaNs, infinities and out-of-bounds inputs use batch
semantics, including overflow and order effects. No floating delta is carried
through cancellation or repeated edits.

## Reproduce

From the Mojj root with the pinned toolchain, run

```sh
pixi run mojo run --fp-mode contract=off -I src tests/test_incremental.mojo
pixi run mojo run --fp-mode contract=off -I src tests/perf/incremental.mojo
pixi run mojo run --fp-mode contract=off -I src tests/perf/incremental_materialization.mojo
```

The test checks that `square` and `*:` retain their distinct descriptions,
compares both reductions on the example above and checks the integer
numerator and count before comparing results with batch evaluation.
The generated 1,000-edit trace prints the seed, first divergent revision,
input and replacement on failure. A separate exhaustive check compares all
7,225 ordered pairs of vectors up to length three over `[-1, 0, 2, 0.5]`.
It follows each snapshot diff with positional updates to catch stale slots
after permutations and to check recovery from fractional inputs.

## Collaborative replay

Two optional checks use Moxi at `0cf725bd` and Ymo at `a6cb318`. Set
`MOXI_ROOT` and `YMO_ROOT` to the absolute paths of those checkouts
and run from this repository.

```sh
pixi run mojo run -I "$YMO_ROOT" -I src "$MOXI_ROOT/experiments/scratchpad/test_transitions.mojo"
YMO_ROOT="$YMO_ROOT" MOJJ_ROOT="$PWD" pixi run bash "$MOXI_ROOT/experiments/scratchpad/run.sh" formula
```

The [transition replay](https://github.com/davidmashburn/moxi/blob/0cf725bdb783f413b1ee3b01d77e9d815daf1148/experiments/scratchpad/test_transitions.mojo)
checked each peer against batch evaluation, including a dropped deletion
that left equal state vectors and different visible data. After reconciliation
and a late replay both peers held `[-6]`, at local revisions 6 and 5.
Neither a peer's revision nor the state vector alone identifies the visible
input. The [formula replay](https://github.com/davidmashburn/moxi/blob/0cf725bdb783f413b1ee3b01d77e9d815daf1148/experiments/scratchpad/formula.mojo)
rejected old formula and data completions and displayed 19 for version 2
on both peers. These are in-process checks with local fixtures.

## Reducer measurements

Apple M4, macOS 27.2.1, Mojo 1.1.0 (8189361e), base ea4474a, December 21,
2026. Default optimization level 3, identical target SIMD settings and
contraction off. Each row uses 41 matched revisions, seed 1221. Times are
median/p95 in microseconds, rounded. The clock tick is about 0.042 µs.
Five-element delta and kernel medians fell below one tick for one edit and
full replacement. Batch medians were 0.125 µs. No tiny-vector speedup is
claimed.

| Length | Edits | Kernel | Batch | Snapshot diff | Known positions | Gap rebuild | Cold setup |
|---:|---|---:|---:|---:|---:|---:|---:|
| 4,096 | 1 | 3.33/3.38 | 3.88/4.17 | 4.96/6.88 | 0.04/0.17 | 3.21/3.54 | 3.29/3.46 |
| 4,096 | 64 clustered | 3.33/3.38 | 3.88/4.04 | 5.38/6.79 | 0.25/0.29 | 3.17/3.50 | 3.25/3.54 |
| 4,096 | 64 scattered | 3.38/3.54 | 4.25/4.54 | 14.83/25.54 | 0.25/0.88 | 3.50/8.67 | 3.75/6.92 |
| 4,096 | all | 3.42/3.58 | 4.54/6.88 | 16.04/26.58 | 24.92/25.42 | 3.54/7.58 | 3.92/7.04 |
| 1,048,576 | 1 | 929/1237 | 1394/2529 | 1933/3155 | 2.29/6.04 | 1623/3353 | 1581/2605 |
| 1,048,576 | 64 clustered | 935/1981 | 1546/2784 | 1961/3847 | 0.96/1.54 | 2084/4063 | 1680/4543 |
| 1,048,576 | 64 scattered | 925/1266 | 1500/2189 | 5555/8086 | 2.29/5.46 | 1490/2741 | 1745/2966 |
| 1,048,576 | all | 907/1147 | 1431/2056 | 5490/6915 | 5080/6788 | 1635/2752 | 1464/2951 |

Kernel reads the vector directly with `Mean[Map[Square]]`. At that revision batch included
the public Expr input copy. Diff includes detecting changes, validation and
snapshot maintenance. Known positions includes validation and writes given
indices from the producer. Input generation and producer-side edits are
outside the timer. Gap rebuild forces invalidation every revision. Cold
setup constructs a fresh state in a warmed process. The fixed method order
and shared machine limit fine-grained comparisons. A second run gave 1267 µs
batch, 5164 µs diff and 1.75 µs known positions for the large scattered case.

For a costlier transform, a separate run also took the square root of
perfect-square inputs before reduction. Processing all roots for batch versus
only changed roots for known positions took 11.96/21.25 versus 1.13/1.58 µs
at 4,096 and 3252/4548 versus 2.75/7.21 µs at 1,048,576 for 64 scattered edits.

Peak retained state from struct size plus measured snapshot capacity was
120, 32,848 and 8,388,688 bytes respectively. This excludes caller buffers
and allocator metadata. Setup and rebuild each copy one vector. The known
positions path showed zero snapshot buffer changes and no rebuilds in 41
updates, as did the diff path for rebuilds. All 41 invalidations rebuilt.
The measurement covers vector storage only. It excludes allocator internals.

At the reported medians, charging the entire setup cost against savings per
sparse edit takes one edit at 4,096 and two at 1,048,576 for known positions.
Snapshot comparison and full replacement did not recover setup cost at these
sizes. Keep batch for those workloads. No automatic selection or memory budget
is assumed.

## From a visible edit to a result

The second benchmark starts with the producer's private source vector. Each
method independently generates the same positions, applies each replacement,
copies the current vector and computes a result. The delta producer allocates
and fills a list of positions while editing. Its consumer validates indices
and changed values, then updates the retained snapshot. Stratified random
positions are unique and ordered by construction. The [unordered
trial](#unordered-edits) below includes the cost of preparing such lists.

In this December 21 run, `Expr.reduce` copied its argument. Owned batch
uses `Expr.reduce_owned` to consume the producer's copy. Each method rotates
through first, second and third place in 41 matched blocks. The benchmark
checks every result, the final vectors and the number of rebuilds. For
short times, each block groups 512 revisions at length 5 and 16 at length
4,096. At length 1,048,576 a block contains one revision. Times below are
median/p95 of block averages in µs per revision. A win counts a block where
delta beat owned batch. Break-even charges the full median cost of building
the reducer from a ready vector, divided by the median paired saving per
revision and rounded up. A dash means no positive median saving.

| Length | Edits | Borrowed | Owned | Delta | Wins / 41 | Break-even edits |
|---:|---|---:|---:|---:|---:|---:|
| 5 | 1 | 0.188/0.310 | 0.110/0.171 | 0.193/0.301 | 0 | — |
| 5 | all | 0.149/0.169 | 0.078/0.093 | 0.171/0.219 | 0 | — |
| 4,096 | 1 | 5.96/6.57 | 4.42/6.93 | 0.919/1.51 | 41 | 2 |
| 4,096 | 64 clustered | 4.64/7.54 | 4.09/6.60 | 1.02/2.26 | 40 | 2 |
| 4,096 | 64 scattered | 6.31/6.79 | 4.88/5.36 | 2.31/2.74 | 40 | 3 |
| 4,096 | 25% scattered | 11.47/15.21 | 10.90/12.60 | 11.74/19.65 | 4 | — |
| 4,096 | all | 10.36/17.51 | 9.66/11.82 | 28.18/38.94 | 0 | — |
| 1,048,576 | 1 | 1856/3431 | 1461/2308 | 485/986 | 41 | 2 |
| 1,048,576 | 64 clustered | 2248/5781 | 1696/4620 | 606/1396 | 40 | 2 |
| 1,048,576 | 64 scattered | 2174/3278 | 1494/2211 | 486/1125 | 40 | 2 |
| 1,048,576 | 25% scattered | 3334/4398 | 2959/3522 | 3403/4274 | 6 | — |
| 1,048,576 | all | 3085/3865 | 2691/3395 | 6806/9069 | 1 | — |

A repeat with the same optimized binary gave 507 µs for 64 scattered edits
across 1,048,576 elements versus 1485 µs with owned batch. Both runs recovered
setup costs after two such revisions. Two earlier runs with concurrent
compilation needed three. Tail latency varies with other work on the host.

## Intermediate edit densities

The [density sweep](../tests/perf/incremental_density.mojo) compares the same
owned and delta producers directly. Each pair includes generating and
applying the edits, copying the vector and reducing it. The two passes reverse
density order, clustered versus scattered order and which path runs first
in each matched block. Each pass checks every result, compares the two final
vectors and requires only the initial rebuild. The setup measurement uses
a fresh reducer after each pair.

On December 23, 2026, the same M4 and compiler at implementation `ce856ab`
ran the sweep with contraction off while other compilation was active.
The [1,968 paired blocks](../tests/perf/incremental-density-m4.csv) cover two
lengths, two layouts, six densities and two passes of 41 blocks each. Each
entry below counts delta wins out of 41 in the first and second passes.
The two passes reuse the same edit stream.

| Length | Layout | 1/64 | 1/32 | 1/16 | 1/8 | 1/4 | 1/2 |
| ---: | --- | --- | --- | --- | --- | --- | --- |
| 4,096 | Clustered | 41/41 | 41/41 | 41/41 | 22/20 | 0/0 | 0/0 |
| 4,096 | Scattered | 41/41 | 41/41 | 41/41 | 23/38 | 1/0 | 0/1 |
| 1,048,576 | Clustered | 41/41 | 41/41 | 41/41 | 37/40 | 0/0 | 0/0 |
| 1,048,576 | Scattered | 41/40 | 31/39 | 28/41 | 32/41 | 1/0 | 0/0 |

At the sampled densities through 1/16, the median paired saving recovered
cold setup in two to five revisions. At 1/8 the small clustered case changed
winner between passes. At 1/4 and 1/2 owned batch won the median in every
case. The sweep brackets a transition for these producers. Host load, layout
and the cost of collecting positions limit how far it generalizes.

Run the [report](../tests/perf/incremental_density.py) without arguments for
the recorded data. To collect and summarize a fresh run, use

```sh
pixi run mojo run --fp-mode contract=off -I src tests/perf/incremental_density.mojo > density.csv
python3 tests/perf/incremental_density.py density.csv
```

## Synchronous producers

When a producer can lend the current vector during a call, pass that
list directly to `Expr["mean of square"].reduce` or `update_changed`.
Neither requires a fresh materialization. The [allocation
probe](../tests/perf/ownership.md#borrowed-square-reductions) checks that
the public batch call no longer copies its input. The incremental path
still retains the previous vector and requires all changed positions.

A second sweep on the M4 repeated the [fresh-vector
comparison](../tests/perf/incremental-materialized-m4.csv.gz) and ran a
[synchronous version](../tests/perf/incremental-synchronous-m4.csv.gz)
with the same workload. The synchronous batch path borrowed the producer's
list. The synchronous delta path received that same kind of borrow plus
the index list. Each file contains 1,968 paired blocks. The table counts
how many of the eight workload medians favored delta at each density
(two lengths, two layouts, two passes). Contraction was off. Other builds
and a Linux VM were active.

| Delivery | 1/64 | 1/32 | 1/16 | 1/8 | 1/4 | 1/2 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Fresh vector, original run | 8 | 8 | 8 | 7 | 0 | 0 |
| Fresh vector, repeat | 8 | 6 | 6 | 3 | 0 | 0 |
| Synchronous borrow | 7 | 6 | 6 | 3 | 0 | 0 |

Through 1/16 every loss in the repeat runs was at 1,048,576 values with
scattered edits. At 1/64 the synchronous path won only 16 of 41 pairs
in one such pass and 28 in the other. These runs compare delta with batch
within each producer. They do not isolate the effect of borrowing across
runs. Measure actual edit locality and host load before choosing a cutoff.

```sh
pixi run mojo build --fp-mode contract=off -I src tests/perf/incremental_density.mojo -o /tmp/mojj-density
/tmp/mojj-density --synchronous > synchronous.csv
python3 tests/perf/incremental_density.py synchronous.csv
```

## Unordered edits

`update_touched` checks bounds and eligibility before changing the snapshot.
For each visit it subtracts the saved square, adds the final square and
stores the final value. On any later visit the two squares are identical.
This takes two passes over the list, even when it is longer than the vector.
Invalid positions, structural edits and uncertain bases use the same rebuild
rules as `update_changed`. The stricter entry point keeps its order check.
With input and positions already supplied, the [allocation
probe](../tests/perf/incremental_allocations.mojo) saw zero calls to the
aligned Mojo allocator in 18 updates on the same Mac. It visited every
position in reverse plus two repeats, three times per length in both
compiler modes. The producer's list still costs eight bytes per visit.

The [producer trial](../tests/perf/incremental_touched.mojo) draws positions
with replacement from either the whole vector or a moving window half as
wide as the write count. Each write increments the selected value. Counts
below measure writes, including duplicates. Three synchronous producers
start with the same seed. Batch just edits and reduces. The other two also
allocate and record the positions. One sorts and removes duplicates before
`update_changed`. The other passes the list directly to `update_touched`.
Timings include generation, writes and evaluation. They exclude comparison
and the separate cold build. Every result matched batch and all three producers
finished with identical vectors and neither reducer rebuilt after setup.

On a shared Apple M4, macOS 27.2.1, Mojo 1.1.0 with contraction disabled,
two seeds and reversed method rotation gave 1,312 matched blocks and
26,158 revisions per method. Each cell below gives first and second run
medians in microseconds per revision. Each run has 41 blocks, grouping
128, eight and one revisions at the three increasing lengths. Wins count
blocks where direct touches beat batch.

| Length | Writes | Span | Batch | Sort then update | Direct touches | Wins |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 5 | 1 | 5 | 0.027 / 0.033 | 0.157 / 0.188 | 0.143 / 0.185 | 0 / 0 |
| 4,096 | 64 | 4,096 | 5.27 / 5.26 | 2.61 / 2.63 | 0.86 / 0.86 | 41 / 41 |
| 1,048,576 | 16,384 | 8,192 | 1,385 / 1,337 | 1,197 / 1,095 | 236 / 253 | 41 / 41 |
| 1,048,576 | 16,384 | 1,048,576 | 1,409 / 1,503 | 1,620 / 1,929 | 419 / 685 | 41 / 32 |
| 1,048,576 | 262,144 | 1,048,576 | 3,955 / 3,879 | 24,572 / 23,602 | 13,946 / 7,981 | 2 / 1 |

At the two larger lengths, one write through 1/64 of the length recovered
cold setup in two or three revisions on the sampled workloads. This divides
median setup by median paired saving and rounds up. At 1/4 the smaller
vector had mixed outcomes and the larger one favored batch. At length five
batch won all blocks. Single writes need no sorting if already identified.
The [raw blocks](../tests/perf/incremental-touched-m4.csv.gz) include all
cases. The [report](../tests/perf/incremental_touched.py) also gives the
95th percentile of block averages for direct touches.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/perf/incremental_touched.mojo > touched.csv
python3 tests/perf/incremental_touched.py touched.csv
pixi run python3 tests/perf/probe_allocations.py tests/perf/incremental_allocations.mojo
```

## Choosing a path

The [extrema experiment](EXTREMA.md) compares rescanning with a bounded
frequency index for minimum and maximum. Both measured maximum runs
favored rescanning five values.
The index benefits larger vectors with sparse known edits at a cost of
roughly one additional MiB per vector.

For the five-value scratchpad, use owned batch when the producer can hand
off its copy. The same choice is appropriate for broad replacement. Consider
the reducer for repeated small updates when the materializer already knows
the edited positions and can afford one additional
retained Float64 vector. Without reliable indices, snapshot detection alone
can exceed the cost of a full reduction. Measure the actual edit stream before
selecting a density threshold.

Each producer retains its own source. The reducer additionally retains
88 bytes plus 8 bytes per value on this platform after adding the formula
version. The December 21 measurements above predate that extra eight bytes.
The fresh-vector trials allocate a temporary 8n-byte materialization.
Owned batch consumes it. Delta also allocates an 8k-byte index payload
per revision, including in the synchronous trial. These counts describe vector payloads in the benchmark. They
exclude test replicas, result sinks, allocator bookkeeping and unrelated
application state.
