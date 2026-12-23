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
