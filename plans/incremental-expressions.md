# Incremental evaluation of numerical expressions

Proposed December 17, 2026. For the [Moxi scratchpad](https://github.com/davidmashburn/moxi/blob/project-planning/docs/design/collaborative-scratchpad.md), how often does maintaining a result beat a fresh reduction over contiguous data? Borrow signed changes from [Differential Dataflow](https://docs.rs/differential-dataflow/latest/differential_dataflow/) and test one hand-written reducer. Keep the existing batch evaluator available throughout.

At `main` revision `ea4474a` with Mojo 1.1.0, `tests/test_strings.mojo` exercises `sqrt of mean of square`. Verify the shorter phrase, its description and its empty-input behavior directly. The [streaming reductions plan](streaming-reductions.md) addresses work within a traversal. This trial keeps state between revisions and must pay for detecting changes, retaining state and rebuilding it.

## Start with one exact reduction

Use a one-dimensional array of bounded integers. Maintain a count and a sum of squares. Prove that both the squares and all intermediate totals fit the chosen accumulator, widening before multiplication. Check bounds before mutating state and fall back to batch evaluation outside the supported range. Compare the exact numerator and count before applying the same final division and empty-input policy as the batch expression.

| Input or change | Count | Sum of squares | Mean of squares |
|---|---:|---:|---:|
| Seed `[1, 2, 3, 4, 5]` | 5 | 55 | 11 |
| Replace 3 with 7, subtract 9 and add 49 | 5 | 95 | 19 |
| Redeliver the same revision | 5 | 95 | 19 |
| Remove 7 | 4 | 46 | 11.5 |
| Insert 3 at the original position | 5 | 55 | 11 |

Feed the reducer a transition between two materialized revisions from [ymo](https://github.com/davidmashburn/ymo/blob/project-planning/plans/persistence-and-sync.md). Apply removals and additions as one visible change. Raw CRDT messages can be duplicated, delayed or invisible until dependencies arrive. Ignore already applied transitions, rebuild from current values on a gap or ambiguous base, and recompute from scratch after restart. Keep Mojj independent of the wire protocol.

Check each transition against a fresh batch evaluation. Include repeated equal values, no-ops, negative inputs, deletion to empty, reordered arrivals, concurrent edits and overflow boundaries. Record the failing seed, input, expression, edits and first divergent revision. Return results tagged with the input revision, dataset version, evaluator version and numerical settings so Moxi can discard late completions.

## Find where full evaluation wins

1. Compare full batch, hand-maintained state and rebuild after invalidation. Use identical generated inputs and edit traces. Include the scratchpad, cache-sized arrays and larger arrays, single edits through full replacement, clustered and random positions, cheap and expensive transforms.
2. Measure cold construction, steady-state update latency and tail latency, peak retained bytes, allocations and rebuild frequency. Report both kernel time and end-to-end time including delta extraction, copies and validation. Use optimized builds with the same SIMD settings. Record hardware, compiler, repetitions, variability and the number of edits needed to recover setup cost.
3. Separately test floating-point cancellation, repeated drift, NaNs, infinities, signed zero and changes in reduction order. Declare exact, tolerance-based or unsupported behavior per operation before comparing. Preserve the batch contract when a shortcut changes observable results.
4. Extend to sum and mean if useful. For minimum and maximum, test removal of the last occurrence of an extremum and compare rescanning with an index. Signed multiplicities lose position. Require explicit shape and index semantics before tackling scans, windows, sorting or multidimensional edits.

Keep the specialized path only for a reproducible region where it wins after overhead within an agreed memory budget. Publish losing cases and retain batch as the default elsewhere. If several operations share a useful rule, investigate deriving it in `src/mojj/_syntax.mojo` and `_optimizer.mojo`. Expose eligibility and fallback reasons through expression inspection. Coordinate with [operator fusion](operator-fusion.md) and the [integrated roadmap](integrated-roadmap.md). Defer general joins, iterative dataflow and distributed scheduling until a workload needs them.

## Independent experiment with borrowed buffers

The scratchpad needs only generated values. Separately, test whether one contiguous, one-dimensional Float64 buffer with no nulls can serve both Mojj and Moxi without copying. The `StridedView` in `src/mojj/views.mojo` borrows list storage. Establish a safe external owner before accepting a foreign pointer.

Start with a synthetic producer implementing the [Arrow C Data Interface](https://arrow.apache.org/docs/format/CDataInterface.html). Validate type, length, offset, alignment and null metadata. Keep the owner alive through both readers, prevent escape and mutation during reads, and exercise release exactly once on success and failure. Reject or explicitly copy unsupported layouts. Compare addresses, allocation counts, results and lifetime behavior against an owned copy.

Only then try an existing Arrow or DuckDB producer, sliced arrays, validity buffers and chunks. Borrow IPC and Parquet readers and OS mapping facilities. Measure decoding separately from sharing the decoded array. Extract a shared adapter only if both consumers benefit.
