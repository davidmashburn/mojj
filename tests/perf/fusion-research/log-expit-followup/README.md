# Log-expit sum and mean with one input traversal

The direct mapped reader can select a different NaN payload on x86-64.
The eight-element witness in experiment `5753bc7` puts two signaling NaNs
at positions 0 and 1. Preserving addition grouping alone did not suffice.
The postscan trial in `84393a9` repeated the map on conflict. This probe
asks whether we can avoid that work while retaining the eager reducer.

For non-NaN inputs, log-expit returns nonpositive values, including negative
infinity and signed zero. Their sums cannot produce a competing NaN. After
the first mapped NaN, the reader can skip mapping all subsequent non-NaNs.
It finishes the current pairwise leaf and scans the remaining input once.
With a single NaN, there is only one payload to propagate.

On the second NaN, even if identical, the reader allocates a zero-filled
Float64 vector of the original length. It puts each mapped NaN back at its
original position, including the first, and calls the same eager sum or mean
as the oracle. This preserves the lane and recursive join positions. It
does cost a full reduction over scratch storage after reducing the prefix.
At 65,536 elements the scratch payload alone takes 524,288 bytes. A late
second NaN can therefore cost nearly two reductions, but no input is mapped
twice. This is a single pass over the input, not a constant-space solution.

Run from the repository root.

```sh
trial=tests/perf/fusion-research/log-expit-followup/replay.mojo
pixi run mojo run -I src "$trial"
pixi run mojo run --fp-mode contract=off -I src "$trial"
```

The probe compares Float64 result bits with public eager operations. One
specialization checks ordered reads and map counts. A second compiles out
both counters and the order check. The prefix returns the index after its
last leaf, so both versions resume from the same point without consulting
a counter. The first two output lines show the historical input's result
bits for eager evaluation, the direct reader and the candidate. The direct
reader is a diagnostic control. Only the candidates must match eager bits.

The [manual Linux workflow](../../../../.github/workflows/log-expit.yml)
runs both commands on x86-64 and records the target and compiler. Inspect
the two witness lines even on a passing run. Code generation can change
whether the direct reader exhibits the historical difference. The probe
covers vectors only and does not inspect floating-point exception flags
or machine code. Production dispatch is unchanged.

On macOS arm64 at `03d924c`, both commands passed 5,246 vector cases each
for both reductions, including the historical witness. All 20,984 result
comparisons and the corresponding read-order and map-count checks passed.

On December 23, both specializations passed in both modes on macOS arm64
with Mojo 1.1.0 (8189361e). The 5,246 vectors yielded 41,968 comparisons
across two reductions, two specializations and two compiler modes. All
three paths returned bits `0x7ff8000000000001` for the historical input
on this host. The x86-64 result remains open.

## Cost of an early or late conflict

[The timing trial](timing.mojo) checks each input against the eager result
bits before timing. Each of 12 paired blocks alternates which path runs
first. A batch processes 262,144 elements, reusing a vector of length
128, 8,192 or 65,536. The finite vector cycles through multiples of 1/16
from −8 to 8. The conflict cases overwrite the first or last two elements
with the two signaling NaNs from the witness. Both paths include their
intermediate allocation and reduction. Input construction is outside the
timer.

Run from the repository root. The last command validates and summarizes
the saved [default](m4-default.csv) and [contract-off](m4-off.csv) samples
when called without paths.

```sh
trial=tests/perf/fusion-research/log-expit-followup
pixi run --locked mojo run -I src "$trial/timing.mojo" > /tmp/mojj-default.csv
pixi run --locked mojo run --fp-mode contract=off -I src "$trial/timing.mojo" > /tmp/mojj-off.csv
python3 "$trial/timing.py" /tmp/mojj-default.csv /tmp/mojj-off.csv
```

For 65,536 elements, median paired **process CPU time** ratios were as
follows. Ratios below one favor replay. The CSV files also report wall
time. CPU values are raw C `clock()` ticks.

| Mode | Reduction | Finite | Early conflict | Late conflict |
| --- | --- | ---: | ---: | ---: |
| Default | Sum | 1.026 | 0.491 | 1.145 |
| Default | Mean | 0.784 | 0.480 | 1.177 |
| Contract off | Sum | 1.204 | 0.390 | 1.170 |
| Contract off | Mean | 1.024 | 0.357 | 1.019 |

These December 23 samples are exploratory. The Apple M4 host was running
other builds. In both binaries, `otool -tvV` showed the eager and uncounted
calls inside the timed loops, and only `counted=false` reader specializations.
At this length every early-conflict pair favored replay. The finite and
late-conflict ranges crossed one in both modes for both reductions. Early
conflicts skip almost all of the expensive maps. The scratch allocation
and replay can outweigh that saving when the conflict comes late.
Keep eager dispatch pending measurements on quiet hosts and the native
x86-64 correctness check.

The December 23 Linux x86-64 replay under Docker emulation on arm64
also passed 41,968 comparisons. It used Pixi 0.81.0, the locked Linux
environment and Mojo 1.1.0 (8189361e). All three witness paths again
returned `0x7ff8000000000001` in both modes. This result applies to the
emulator. It does not establish which payload a native x86-64 host selects.

## Intermediate allocations

The [allocation probe](allocations.mojo) brackets one warmed call to the
same eager and uncounted paths as the timing trial. On the M4, the
[scoped counter](../../convolution/fused/allocation-counts/README.md)
observed the following successful aligned allocation requests. Both
reductions and both compiler modes agreed at lengths 128, 8,192 and
65,536 in all three repetitions.

| Input | Eager | NaN replay |
| --- | --- | --- |
| Finite or one signaling NaN | One 8n-byte vector | None |
| Two identical signaling NaNs | One 8n-byte vector | One 8n-byte vector |
| Two distinct signaling NaNs at either end | One 8n-byte vector | One 8n-byte vector |

The second NaN triggers the full scratch buffer even when its payload
matches the first. Early exit from expensive maps can save time on those
inputs but saves no vector storage. Results must still match the eager
bits in each scope. The probe checks an empty scope, disabled counting,
and one 512-byte list before accepting measurements.

Run `pixi run --locked python3 tests/perf/probe_allocations.py tests/perf/fusion-research/log-expit-followup/allocations.mojo`
from the repository root. On Darwin the probe uses the existing process-local
counter. On Linux the linker wraps calls to `KGEN_CompilerRT_AlignedAlloc`
from the trial executable only. Calls internal to shared libraries can be
invisible to the Linux counter. Both counters measure the evaluating
thread's requests, excluding input creation, unrelated allocators, peak
resident memory and allocator overhead.

The locked emulated Linux x86-64 replay produced the same 180 paired
rows as the M4, including all byte and call counts. Native x86-64
confirmation is still pending. The manual workflow runs this check.
