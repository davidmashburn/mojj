# Generalizing operator fusion in Mojj

Build a small internal representation for pure array operations. It should explain which input elements each output uses and how they must be combined. A separate scheduler can then emit one loop, reuse an intermediate per tile, store it once, or call an existing tuned kernel. The first implementation target is automatic lowering of contiguous Float64 compositions on CPU. This requires no new Mojj syntax.

## What the evidence supports

On the Apple M4 a hand-composed Mojo producer evaluated a length-1,024, five-tap convolution in 6.35 µs versus 659.20 µs through the generic Mojj expression. The same output traversal evaluated a scalar offset followed by first difference in 0.96 µs versus 2.85 µs with the two native array operations. In a separate same-semantics comparison the convolution producer took 6.216 µs versus 6.202 µs for a direct Mojo loop. A held-out second difference reused the same producer twice and passed eight bitwise fixtures with no extra implementation. This is evidence for reusable code generation. The follow-up below tests automatic extraction through native Expr and prepared Python.

Unconditional inlining has a clear counterexample. For 8,192 values, inlining sine into a one-tap convolution took 32.9 µs versus 44.0 µs to store its output. At 31 taps inline took 848.4 µs, full storage 365.6 µs and tiling 384.4 µs. The tiled producer needed room for 752 bytes of elements versus 64 KiB for the whole signal. Squaring the input instead of taking its sine made inline competitive even at 31 taps. The work estimate needs producer cost and the number of *distinct input indices* requested across consumers. The experiment does not establish a portable threshold. The tracked-artifact location in the implementation checkout is `tests/perf/fusion-research/`, including sources, raw timings and rerun commands.

## Proposed representation and scheduling

The native entry points to inspect first are `Expr` in `src/mojj/strings.mojo` and `_lower` in `src/mojj/_optimizer.mojo`. The prepared route spans `python/phrase_runtime.mojo` and `python/array_runtime.mojo`. Use `_pairwise_sum` in `src/mojj/numpy_arrays.mojo` as the reference when introducing a NumPy-compatible reduction consumer.

1. **Describe operations as Mojj evaluates them.** Lower the parsed tree to a graph of input slots, scalar primitives, index transformations, consumers and opaque kernels. Keep the tree and its source spans for Explain and diagnostics. Give each supported node a shape and dtype rule, an output-to-input index mapping per operand, validation order and a statement of whether element evaluation can fail. Share a node for a repeated binding only when it denotes the same value. A reduction owns its axis, traversal, seed, empty result and grouping. A right-fold insert and a NumPy-style pairwise sum can use the same producers but require different consumers.
2. **Prove a region legal before costing it.** Handle input checks and empty-cell prototypes at the point the existing evaluator would observe them. Interleaving two fallible stages can change which exception wins. The counterexample for checked square followed by sum changes an overflow in square into an overflow in addition. Seeding convolution with zero loses negative zero, and telescoping a Float64 sum of differences changes a tested result from 2 to 1. Preserve contraction and reduction order. If indices, observable errors or ownership are uncertain, cut the region and execute the existing operation. Treat BLAS/LAPACK calls, opaque verbs and effectful code as boundaries until their contracts justify more.
3. **Choose where intermediate values live.** Inline cheap, singly consumed maps. If two branches ask for the same pure scalar at the same index, compute it once. If they ask at shifted indices or across overlapping windows, estimate repeat count, producer cost, temporary bytes and stride. Consider a tile with halo or storing the whole producer. Keep a bounded set of compiled schedules, including the ordinary eager path. A rolling buffer is a later candidate if repeated halo work matters. Measure preparation and code size before increasing the schedule set.
4. **Use the same descriptions at both entry points.** Start with compile-time Expr and typed Mojo emitters. For runtime phrases, have prepare select ahead-of-time region kernels and defer shape-dependent choices to call entry. Dispatch once per region. Keep the current Python ownership boundary for this experiment. Measure end-to-end because input/output conversion, rank checks and preparation can obscure a kernel win. The prototype's two inputs and fixed output/tap parameters belong to the experiment. A reusable representation needs operand slots and maps appropriate to rank, broadcast and stride.

## How the compiler literature informs this choice

- Halide separates an algorithm from its storage and loop schedule. Its worked producer/consumer example shows how inlining, full storage and tiled storage change repeated work and memory use. That is precisely the choice the sine experiment exposed. [Halide scheduling tutorial](https://halide-lang.org/docs/tutorial/lesson_08_scheduling_2.html)
- Futhark demonstrates composition of maps and reductions over an array representation. Mojj can use the graph structure while keeping each verb's own reduction contract. Parallel reassociation would require a separate semantic justification. [Design and GPGPU Performance of Futhark’s Redomap Construct](https://futhark-lang.org/publications/array16.pdf)
- MLIR Linalg describes structured operations with indexing maps and iterator types. OpenXLA documents how different index requests to the same producer duplicate work and can expand generated code. These supply concrete design patterns for a small Mojo implementation. Neither establishes CPU performance for Mojj. [MLIR Linalg](https://mlir.llvm.org/docs/Dialects/Linalg/) · [OpenXLA emitter partitioning](https://openxla.org/xla/emitters#partitioning)

- TorchInductor’s CPU max-autotune measures compiled candidates against library-backed kernels and supports fusing work immediately after GEMM. For Mojj, compare a fused postprocessing loop with the existing provider route when a real dense workload reaches that boundary. Include preparation cost when judging the winner. [TorchInductor CPU autotuning](https://docs.pytorch.org/tutorials/unstable/max_autotune_on_CPU_tutorial.html)

Phrase-specific kernels still serve tuned routines and make good baselines. A push/streaming pipeline is worth trying as a schedule for sequential windows. A full MLIR/JIT backend or an algebraic rewrite search brings compilation, packaging and equivalence costs. Revisit them if several workloads repeatedly hit an AOT limitation that the small representation cannot express economically.

## Next experiments and decision gates

| Work item | Test that decides what happens next |
| --- | --- |
| F1 · Automatic extraction (first) | Lower offset, difference and a composition withheld during implementation from their normal entry points. Force eager and planned paths, record which nodes lowered, and test a near-miss that must fall back. Require the held-out composition to lower by combining existing operations. A new whole-phrase matcher for every spelling would invalidate the generalization. |
| F2 · Numerical and error oracle (parallel with F1) | Assert shape, dtype, Float64 bits, selected exceptions and observable order. Include empty/short cells, cancellation, signed zero, checked overflow, repeated operands and invalid axes. For NumPy-style sums, test lengths 7/8/9 and 127/128/129 on both axes with contiguous, reversed and transposed inputs. A mismatch narrows eligibility before performance work continues. |
| F3 · Strict convolution consumer (after F1, with F2 fixtures) | Express window, reverse, product and right fold. Run existing nine convolution shapes via public Expr with forced eager/planned and direct comparisons. Count temporary elements or allocations: elimination of the window matrix is a separate claim from wall time. Exercise zero-width and longer-than-signal inputs through normal evaluation or fallback. |
| F4 · Prepared matrix phrase (after F1) | Lower the installed row-offset/diff/axis-sum pilot with named operands. Verify the pinned NumPy oracle, layout conversion and result ownership. Separate prepare, warm call, boundary and native kernel costs. If runtime dispatch erases the benefit, reduce dispatch or keep that region eager. |
| F5 · Calibrate storage (can start with the prototype) | Hold out producers, widths, strides and shapes. Measure inline, full storage, tile and a rolling buffer where applicable. Record temporary bytes, compile time, binary growth and steady-state latency. Compare on M4 and native x86-64 Linux before generalizing a crossover. Prefer the simpler schedule where timings overlap. |

## Implementation rounds on M4

1. **F1 met the held-out composition gate.** Native Expr extracts scalar additions and first differences from whole-result compositions on Float64 vectors. A previously withheld three-stage phrase with both binding directions and an explicit negative axis selected one compiled loop. At 1,024 elements it took 0.96 µs against 4.66 µs through the earlier Expr. The same matrix input took the fallback. Regions cap nested differences at two to bound duplicate reads. See `tests/perf/fusion-research/automatic/` in the implementation checkout.
2. **F2 established a reusable axis-sum consumer.** Virtual sources and ordinary arrays now call the same code for pairwise and strided sums. A virtual diff of a row addition matched eager Mojj on 184 cases across axes, reduction boundaries, empty shapes, exceptional values and transposed storage. NumPy 2.5.5 independently agreed on 6,595 exact values and the classification of 17 NaNs. Both comparisons used the array adapter's normalized logical layout. The rank-two experiment supports studying column fusion separately. See `tests/perf/fusion-research/axis/`.
3. **F4 met the installed-call gate for last-axis row reductions.** Prepare combines addition and/or first difference with a sum across each row, using the native reduction consumer. An early prototype borrowed input pointers; the integrated version uses the existing owned input copies and the same output ownership as eager evaluation. Warm installed calls on a held-out 53 × 137 matrix took 10.91 µs fused and 49.59 µs forced eager in the same wheel. The 1,024 × 256 case took 133.76 versus 1,553.27 µs. At 2 × 3 the difference was only 0.76 µs versus forced eager. See `tests/perf/fusion-research/prepared/`.

Confidence is high for the tested M4 slices. Their entry points select bounded regions independently. A universal planner, threshold for storing repeated values, and performance on other hosts remain open. Subsequent F3 and F5 trials are recorded below. The first preparation after import cost 20 µs more for this phrase, and the installed Mojo library grew by 1,344 bytes. Track both as the kernel set grows, and repeat the measurements on native Linux.

### Window products and repeated producers

F3 now lowers both directions of the window inner product from ordinary native expressions. The M4 benchmark compared the public convolution, the explicit eager fork, and a handwritten right fold with the same seed on nine original shapes. At 1,024 samples and seven taps the median call took 9.77 µs, versus 738.47 µs eager and 8.98 µs direct. At 8,192 samples and 15 taps the source-level window matrix held 122,670 Float64 values; the selected loop allocates only its output list. Fallbacks cover empty kernels and NaN results. A separate differential compared both kernel directions over 1,152 inputs with equal outputs, including NaN payloads and errors. Allocator calls, peak RSS and Linux remain unmeasured. See `tests/perf/convolution/fused/` in the implementation checkout.

For F5 the existing pull schedule won on a cheap offset followed by two differences. At 8,192 values rolling storage took 15.0 µs versus 8.75 µs for pull. A synthetic sine producer reversed the choice, 23.42 µs rolling versus 69.92 µs pull. A blanket storage policy would slow a real expression. The public scientific-unary trial below tested that distinction on four held-out sizes. See `tests/perf/fusion-research/storage/`.


### Scalar-bound arithmetic and virtual quadrature panels

The native vector region now accepts Float64 subtraction, multiplication, and
division with the scalar on either side. Across lengths 32, 1,024 and 8,192,
the two new compositions measured 3.02–8.00× faster than evaluating their
native words separately on M4 with contraction disabled. Default-mode
verification exposed a multiply–subtract contraction across an expression
boundary. A shared rounding fence now preserves the eager product. The focused
regression passes with default flags and with contraction disabled.
See `tests/perf/fusion-research/dyads/` in the implementation checkout.

The same contiguous pairwise reducer now accepts borrowed quadrature panels.
With eight panels a cancellation fixture yields total 4 while the last
sequential partial is 0. NumPy 2.5.5 and SciPy 1.18.0 produce those same
two answers. Total and cumulative consumers can share a panel producer while
retaining their distinct accumulation orders.


### Scientific unary producers in native expressions

Scientific unary words can now precede an indexed consumer in an ordinary
Float64 vector expression. The planner retains at most two prior values when a
difference would recompute an expensive unary result. It selects this schedule
for eight measured producers. Absolute value and square root keep the original
pull schedule, as do new descriptors until measured. At 4,096 elements, two
differences separated by a scalar addition after sine ran 1.60× faster than
separately evaluating the words. Rolling was 3.31× faster than pulling from
the same expression at each index. The public regression checks complete
results under both floating-point contraction modes.

For a straight sine, absolute value, cosine composition, separate maps were
faster in all three holdout seeds at 32,768 elements. The public fused path
achieved 0.82× eager throughput in aggregate. Test a split between the two
transcendentals and inspect emitted machine code before proposing any threshold.
The M4 experiment supplies no portable crossover. See
`tests/perf/fusion-research/scientific/` in the implementation checkout.


### Straight maps and prepared axis consumers

The straight vector lowering now hoists the validated length and uses a single
loop. On the M4, checked versus lowered wall time was 2.34–3.34× for the
measured cheap chain. Mixed transcendental chains have weaker evidence.
[Implementation and paired controls](https://github.com/davidmashburn/mojj/tree/447a1a9/tests/perf/fusion-research/straight-unary)

Prepared Python expressions now reduce first differences and trailing
vector additions along either matrix axis. The native consumer preserves
pairwise or ordered reduction semantics. A NaN result replays the original
instructions to preserve the eager payload. Across 54 larger M4 cases,
installed eager time was 2.10–11.46× fused time. Keep small-input and
platform crossover questions open.
[Benchmark and implementation](https://github.com/davidmashburn/mojj/tree/fd9701e/tests/perf/fusion-research/prepared-axis)

The prepared axis kernel now borrows contiguous inputs through the synchronous
Python call. On an M4 with a 257 × 513 input, borrowing improved median time
by 1.31–2.52× on rows and 1.40–1.54× on columns against the owned path in the
same wheel. Allocation on the native evaluating thread fell from about 1 MB to
2–4 KB. Normalization of strided inputs and Python output creation still have
costs. A separate audit exercised exporter lifetimes, aliased arguments,
invalid descriptors, and released outputs after Python construction errors.
The next experiment should measure how much cost remains when an ordinary
multi-operation expression crosses the current region boundary.
[Implementation and measurements](https://github.com/davidmashburn/mojj/tree/772899a/tests/perf/fusion-research/prepared-borrow)

### Whole-array reductions and arithmetic identities

A native `numpy_absolute` followed by whole-array sum or mean can use the same
pairwise reduction order as a materialized Float64 array. On M4 the finite
benchmarks ran 7.50–9.69× faster. Conflicting NaN payloads require replay
to recover the eager result and took 1.22–1.39× as long as eager execution in
the measured cases. Evaluate additional maps separately for operation order,
exception behavior and profitability. [Implementation and replay](https://github.com/davidmashburn/mojj/tree/1b74bd7/tests/perf/fusion-research/map-reduce)

A bound literal that appears to be an identity still executes arithmetic on a
signaling NaN. Preserve the eager operation at the affected constant-folding
boundary and compare exact payloads in both compiler modes when adding a
pointwise rule. [Identity fixtures](https://github.com/davidmashburn/mojj/blob/b79fc1a/tests/perf/fusion-research/ranked-pointwise/bound_identities.mojo)

### Signed-axis predicates and virtual products

Four total classifiers followed by any, all or count can scan contiguous lanes directly. Classifications that are constant for the input dtype can fill the output from the axis extent. On the M4, full contiguous scans and counts ran 1.25–2.18× faster than separate evaluation. On a 32 MiB strided full scan, direct traversal took 2.56–2.86× the eager time. The feature branch keeps the materialized Bool mask on data-dependent strided axes. [Layouts, allocation counts and measurements](https://github.com/davidmashburn/mojj/tree/4c59afd/tests/perf/fusion-research/predicate-axis)

Weighted average reduces products through an indexed source while preserving the reduction order. Binary elementwise broadcasting also coalesces contiguous runs. A useful next test for a common lowering is a second arithmetic producer with the same access pattern and different exceptional values. The [restart queue](work-packages.md#where-to-resume-after-the-december-2-feature-run) records the first failed entropy prototype and its next decision. [Weighted average](https://github.com/davidmashburn/mojj/blob/7957ec9/src/mojj/numpy_average.mojo) · [Broadcast implementation](https://github.com/davidmashburn/mojj/commit/6e57ee7)
