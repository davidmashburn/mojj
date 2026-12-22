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

The probe compares Float64 result bits with public eager operations and
checks ordered reads and map counts inside the reader. It exercises vectors
only. It does not check floating-point exception flags or the machine code
of an uninstrumented build. Native x86-64 replay remains necessary because
the original failure depended on target code generation. This probe changes
no production dispatch and establishes no speedup.

On macOS arm64 at `03d924c`, both commands passed 5,246 vector cases each
for both reductions, including the historical witness. All 20,984 result
comparisons and the corresponding read-order and map-count checks passed.
