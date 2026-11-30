# Expr performance tuning

Reviewed 2026-11-20 against [main at 13336b8](https://github.com/davidmashburn/mojj/tree/13336b8).
Slices 1–3 landed in `5dc7477`, `f0b7994` and `7bc6930`. The
[post-change measurements](https://github.com/davidmashburn/mojj/blob/13336b8/tests/perf/README.md)
include the pinned J rerun. At 100,000 elements, the recorded Mojj/J ratios
fell to 2.10× for double, 9.44× for strict sum and 3.97× for RMS.

Slice 4 covers both the ordinary result transfer and opt-in input transfer. The typed map already moves its result list
into a noun. [The ownership change](https://github.com/davidmashburn/mojj/commit/1e042d2) also transfers that list out of `Expr.map`. On an M4 the
matched 100k-element double fell from 492 µs to 91 µs per call (three runs).
See the [matched measurements](https://github.com/davidmashburn/mojj/blob/1e042d2/tests/perf/README.md#public-float64-map-boundary-2026-11-20) for the method.
Borrowing entry points preserve caller-owned data. The opt-in transfer path and its identity measurements are described below. The [original
baseline](evidence/performance-baseline.md) and projections below describe
the implementation before slices 1–3.

The [ten SIMD experiments](https://github.com/davidmashburn/mojj/blob/f4467f1/tests/perf/simd/README.md)
evaluated slice 5 for Float64 vector double. [The implementation](https://github.com/davidmashburn/mojj/commit/e0ed509)
retains scalar tails and leaves other verbs on their existing paths. Width
four won all eight primary public comparisons against the scalar baseline
and seven of eight in a fresh build and timing repeat.
Width eight won three of eight head-to-head comparisons with width four.
Further kernel proposals need an end-to-end workload and per-verb contract
checks. Fast reduction remains contingent on a workload and a rounding decision.

## Input transfer and square SIMD results

[Owned Float64 map and reduce](https://github.com/davidmashburn/mojj/commit/c2d75a2)
accept a moved input list. The arm64 public-wrapper assembly shows the entry
payload copy disappears. Existing borrowing consumers preserve input ownership.
[Direct owned identity](https://github.com/davidmashburn/mojj/commit/eb4b89a)
also returns the original allocation. Identity won all 16 matched timed batches
at 100,000 elements on an M4. The benchmark excludes preparation of the consumed input.

[The square trial](https://github.com/davidmashburn/mojj/commit/444db48)
compares four builds through public square and RMS calls. The
[three runs](https://github.com/davidmashburn/mojj/blob/acbf0ad/tests/perf/simd/square/README.md)
support keeping scalar square. Width four won five of eight primary comparisons
on the loaded M4 repeat. Linux won eight of eight with a median of 1.093×
against a 1.10× threshold. A quiet M4 repeat could clarify the RMS regressions.

[Float64 vector dot](https://github.com/davidmashburn/mojj/commit/cabe6f5)
now builds one typed intermediate for two nonempty Float64 vectors when the
cell advertises an equivalent scalar kernel. The reduction still receives the
whole product vector. Tests cover result dtype, strict cancellation, negative
zero, error order, mixed types and generic reductions. The optimization won
79 of 80 paired samples on an M4 and 80 of 80 on an AMD EPYC runner.
[Measurements and reproduction](https://github.com/davidmashburn/mojj/blob/cafdc9c/tests/perf/dot/README.md).

## Candidates requiring new evidence

- Eliminating the product vector would require proving that cell effects,
  errors and strict right-fold rounding stay in order. Start only with a
  measured workload where that intermediate matters.
- Revisit square SIMD on a quiet M4 if large square maps or RMS are a
  bottleneck. Use the existing selection criteria and include small inputs.
- A separately named blocked sum needs a real caller who can specify the
  permitted rounding difference. The existing sum retains strict right-fold
  semantics.

## Aim and evidence

Reduce overhead in the compiled `Expr` API while preserving its noun, rank,
dtype, error, evaluation-order and description contracts. Measure where time
goes; then remove one demonstrated cost at a time. Do not promise J performance
parity or a speedup factor.

The [recorded comparison](https://github.com/davidmashburn/mojj/blob/09cf8d4df865581b60727b11ecddb512de3dcc13/tests/reference/RESULTS.md)
found J faster on all nine Float64 double, sum and RMS benchmarks (1k–100k
items), with final median ratios of roughly 19–219×. A same-host rerun on
2026-11-15 reproduced the direction and magnitude: 17–38× for double, 40–177×
for sum and 36–65× for RMS, with 33/33 conformance expectations still passing.
These are API timings, including allocation and destruction, not bare arithmetic
kernels.

The bottleneck report below is now measured rather than inferred, so the earlier
"likely targets" ordering has been replaced by an implementation order grounded
in those numbers. Confidence is high that per-element `Noun` construction and
generic verb dispatch dominate these three workloads. Confidence is moderate in
the projected post-fix figures, which are derived from raw-loop floors rather
than from an implemented change.

## Measured baseline, 2026-11-15

Apple M1 (8 cores), macOS 26.2, Mojo 1.1.0 (8189361e), `--fp-mode contract=off`,
release binaries. The host was not quiet (load average 2.1–6.4, other
applications using CPU), so absolute values are not portable; every comparison
below was run back-to-back in one process on the same host and session. Pinned
J 9.6.3 build 96 supplied the reference.

End-to-end medians from `pixi run compare-j --fetch-j`, per API call:

| Workload | 1,000 elements | 100,000 elements | Mojj / J at 100k |
| --- | ---: | ---: | ---: |
| double `+:` | 7.73 µs | 765 µs (7.65 ns/element) | 37× |
| sum `+/` | 15.74 µs | 1,614 µs (16.1 ns/element) | 147× |
| RMS | 23.90 µs | 2,284 µs (22.8 ns/element) | 65× |

J at 100k: 20.4 µs double, 11.0 µs sum, 34.9 µs RMS (0.20, 0.11 and
0.35 ns/element).

Controlled probes, 100,000 elements, same host:

| Path | Time | ns/element |
| --- | ---: | ---: |
| Bare Float64 loop, `List` indexing | 92 µs | 0.92 |
| Bare Float64 loop, `unsafe_ptr` | 59 µs | 0.59 |
| Bare Float64 loop, 4-wide `SIMD` | 47 µs | 0.47 |
| Serial add fold (either direction), `unsafe_ptr` | 100 µs | 1.00 |
| Serial fold, 8 independent accumulators | 12 µs | 0.12 |
| `noun.at(i).as_float()` loop | 690 µs | 6.90 |
| `Insert[Plus].monad` (boxed right fold) | 2,318 µs | 23.2 |
| `Expr["+/"].monad` | 2,493 µs | 24.9 |
| `Noun(list)` constructor (one copy) | 17 µs | 0.17 |
| Scalar `Noun` construction plus `as_float` | — | 1.0 |
| Dependency-chain calibration (`total += 1.0`) | 98 µs | 0.98 |

The measured cost is per element, not per call: Mojj's double workload costs
7.7 ns/element at both 1,000 and 100,000 elements. Fixed per-call overhead is
therefore not the problem, and small-input ratios are dominated by the same
per-element tax.

## Where the time goes

1. **Per-element `Noun` boxing and generic dispatch.** Map verbs construct one
   scalar `Noun` per input cell (and another per output cell); `Insert` builds
   two per step and re-enters `Verb.dyad`, which repeats dtype, rank and
   agreement checks. Measured tax relative to the typed loop: about 13× for
   map, 16× for sum, 23× for RMS. This is the dominant cost in all three
   workloads and the only change that moves all of them at once.
2. **Reduction order.** `Insert` is a strict right fold, one dependent
   floating-point add per element. A single accumulator cannot retire faster
   than add latency, measured at 0.98 ns/element on this host. At 100k that is
   ~100 µs, or ~9× J's 11 µs, no matter how the loop is written.
3. **Missing vectorization in elementwise loops.** Even the bare loop runs at
   0.59–0.92 ns/element, while 4-wide SIMD reaches 0.47. Small (2× at
   cache-resident sizes) next to the boxing tax, but it is what remains after
   the tax is removed.
4. **Copies.** `Noun(vector)` copies its argument, `as_floats()` copies the
   result, and some verbs copy whole vectors for identity. At 100k each copy is
   ~17 µs. Negligible today (2% of a 765 µs call) but up to ~25% of the
   projected post-fix map cost, so it belongs after the boxing fix, not before.
5. **Ruled out for now.** Parser and `Expr` compile-time dispatch add ~7%
   (`Expr["+/"]` 2,493 µs against a direct `Insert[Plus]` 2,318 µs), so
   rewriting parsing buys little. `List` indexing costs 0.33 ns/element more
   than `unsafe_ptr`, which matters only inside the vectorized kernels.

## The reduction-order decision

Mojj documents and tests a strict right fold. J does not preserve it for
floating-point sums. On a 4-element Float64 vector `1 1e16 _1e16 1`, J returns
`0`, while a strict right fold (and a strict left fold) returns `1`; J's answer
matches pairwise accumulation. On 100,000 elements J returns neither the strict
right-fold nor the strict left-fold result. J's float `+/` reassociates, and its
exact rounding depends on vector length and implementation.

Consequences:

- Removing boxing alone takes sum from 16.1 to ~1.0 ns/element: a 16× gain that
  still leaves ~9× against J.
- Reaching J-comparable sums (~0.12 ns/element) requires blocked, pairwise or
  SIMD accumulation, which changes results on cancellation-sensitive input.

This is a semantic choice, not a micro-optimization, and the plan does not
decide it silently:

| Option | Effect | Consequence |
| --- | --- | --- |
| A. Keep the strict right fold everywhere | Sum floor ~1.0 ns/element (~9× J at 100k) | No rounding change; sum stays visibly slower than J |
| B. Add a separately named blocked reduction; strict fold stays the default and the oracle | Sum ~0.12–0.2 ns/element, J-comparable | New documented surface; two summation answers exist |
| C. Make blocked accumulation the default | J-comparable, simplest surface | Changes Mojj's documented contract and existing expectations; must be a breaking change with migration notes |

Recommendation: **B**. It keeps the existing semantics and tests intact, makes
the faster rounding trade explicit in the API, and lets the blocked path be
cross-checked against the strict fold on cancellation-sensitive fixtures. Do not
adopt C without an explicit compatibility decision.

## Implementation order

Each slice is independently reviewable and gated on measurement. Stop after any
slice whose effect does not exceed the observed repeat variability.

1. **Harness v2 (no library change).** Add the matched controls used above
   (bare `List` loop, `unsafe_ptr` loop, SIMD loop, `at()` loop, direct boxed
   verb call) as a `pixi run perf-probes` task, keep the J comparison separate,
   and add scalar/empty/short-vector cases to catch fixed-cost regressions.
   Record host, load, compiler flags, samples and source revisions; inspect one
   hot kernel with `mojo build --emit asm`. Commit the probes and a short
   bottleneck report beside the implementation. *Gate:* reproduce the numbers
   above within repeat variability.
2. **Unboxed Float64 map path.** Give the arithmetic verbs an internal
   `Float64` monad kernel (`Squared`, `Doubled`, `Root`, plus the existing
   composition nodes) and make `Atop`/per-cell mapping fill a typed result list
   directly when the inner noun is Float64 and the verb has a kernel. Keep the
   generic `Noun` path as the oracle. *Projected:* double 7.65 → ~0.6–0.9
   ns/element, RMS 22.8 → ~1.0–1.5. *Gate:* identical values, dtype, rank,
   errors and descriptions on all existing and new cases.
3. **Unboxed Float64 right fold in `Insert`.** Read typed storage directly and
   call the verb's kernel, preserving the current fold order, initial element,
   singleton/scalar behavior and empty identity. *Projected:* sum 16.1 → ~1.0
   ns/element. *Gate:* bit-identical results to the generic path on
   cancellation-sensitive fixtures, not just within reference tolerance.
4. **Ownership and copies.** Add an internal move-taking noun constructor for
   freshly built result lists, stop copying in `as_floats()` consumers, and
   audit whole-vector copies in identity verbs. *Projected:* 17 µs per 100k
   call, plus allocation pressure. *Gate:* caller-owned input stays independent
   after the call; public copying constructors unchanged.
5. **Vectorized elementwise kernels.** Move the typed kernels to `unsafe_ptr`
   loops and 4-wide `SIMD` with scalar tails, where the assembly check shows it
   pays. *Projected:* 0.59 → 0.47 ns/element at 100k, 2× at cache-resident
   sizes. *Gate:* elementwise results stay bit-identical.
6. **Fast reduction (only if the reduction-order decision is B or C).** Blocked
   or multiple-accumulator summation behind the chosen surface, with fixtures
   showing exactly where it diverges from the strict fold. *Projected:*
   J-comparable at 100k.
7. **Re-measure and update `tests/reference/RESULTS.md`.** Report the ratio
   change, remaining gaps, and anything that did not reproduce. Do not remove
   the earlier baseline; keep it as history.

## Correctness gates for each library slice

- Run `pixi run test`, `pixi run demo`, `pixi run package-smoke`, and the
  documented [live J comparison](https://github.com/davidmashburn/mojj/blob/09cf8d4df865581b60727b11ecddb512de3dcc13/tests/reference/README.md).
  Preserve all 33 current expectations and all nine benchmark value, shape and
  dtype checks; add focused cases for whichever path changes.
- Cover atoms versus singleton vectors, empty identities and dtype, scalar
  extension versus unequal vector lengths, Boolean promotion, exact integers
  above 2**53, overflow and unsupported valences. Keep Mojj's documented
  differences from J; performance work must not silently alter compatibility.
- Keep the checked integer/Boolean paths out of the fast path. `Plus`, `Minus`
  and `Times` use `Int128` overflow checks per element; they are slower by
  design and must not inherit the Float64 kernel.
- Check subtraction's right fold, cancellation-sensitive floating sums, signed
  zero, NaN/infinity and domain failures against the existing implementation.
  Reference tolerance alone cannot establish unchanged rounding; compare the
  fast path bit-for-bit against the generic path.
- Reuse the same input across repeated calls and sizes; verify inputs remain
  unchanged, returned values remain independent, and descriptions preserve
  expression structure.

## Boundaries and handoff

No additional vocabulary, general array ranks, public mutation/buffer API,
toolchain upgrade, threads, GPU backend, approximate arithmetic, or broad
cleanup belongs in this effort. Benchmark diagnostics and focused tests belong
beside implementation; update this plan against actual commits as slices land.
The orchestrator reviews each slice, checks outgoing content and handles any
separately authorized implementation commit/push.

Planning validation on 2026-11-15: ran the pinned J comparison on this host
(33/33 expectations, nine benchmark comparisons), ran the probe programs and the
reduction-order check recorded in [the baseline evidence](evidence/performance-baseline.md),
and reran the existing test suite. No library source was changed, no profiler or
assembly audit was performed, and no Linux or CI result exists. Projections in
the implementation order are derived from measured raw-loop floors and are not
performance claims.

## Rectangular dot experiment

Compare the public `+/ . *` call on 128×32 and 32×128 Float64 matrices in
both operand orders. Fix each case at 4,096 matrix elements, include constructing
the shaped result, and verify the complete output against a strict scalar
oracle. First test collecting a row into a typed product vector while keeping
the opposite orientation as a control. Separately test building a typed
product matrix when the right operand is shaped. Keep each candidate only if
both target shapes win at least seven of eight paired blocks with a median
candidate/baseline time of at most 0.90. Inspect the reverse orientation for
regressions and repeat on native Linux before generalizing the timing claim.

### Result

The [retained implementation](https://github.com/davidmashburn/mojj/commit/c06d309) collects Float64 products directly for matrix × vector and preserves ordinary reduction. The opposite orientation retains generic product assembly. Initial prototypes passed both M4 and Linux gates. Review uncovered an observable bounds error when callers shorten a matrix's public storage. The guarded candidates received a final isolated comparison. Matrix × vector won 8/8 pairs on both M4 shapes. Vector × matrix won 8/8 tall and 6/8 wide, below the seven-win requirement. The retained row change also won 8/8 on each shape in both Linux repeats. Its tall reverse-orientation control was 5.4–5.7% slower there. Measure an application’s mix of directions and shapes before assuming an overall benefit. Keep the column candidate for a quieter-host study if a representative workload needs it. [Final results and raw samples](https://github.com/davidmashburn/mojj/blob/94df95e/tests/perf/dot/rectangular.md).

The [regressions](https://github.com/davidmashburn/mojj/blob/7f41bee/tests/test_dot_float64.mojo) cover shape and dtype for a custom reduction, strict cancellation, signed zero, empty axes and the order of competing cell errors. Three new pinned-J cases exercise the public expression.

Higher ranks and matrix-by-matrix products need their own representative shapes before selecting an optimization.

The [dense linear algebra experiments](numpy-scipy.md#open-questions-for-dense-linear-algebra) extend this work to diagonal-only products, batches of small fixed shapes, and large GEMM controls. Measure eliminated work, call overhead, and kernel throughput separately so each result can guide the appropriate compiler or library change.

### Follow-up trial for row extraction

Profile vector × matrix on the same two shapes. Test whether directly copying a contiguous Float64 row into the noun supplied to the reducer improves the public call. Limit the candidate to rank two and keep the operator invocation and strict right-fold sequence. Retain this change only if the profile implicates row extraction or first-axis reduction, both target shapes meet the same paired gate, and a Linux repeat confirms the improvement. Check zero-width rows, singleton rows and caller-owned inputs.

### Row extraction decision

The M4 profile of the typed product-matrix candidate implicated first-axis reduction. Direct product construction took about 20–35 µs per call, while reduction of a preconstructed product matrix took about 615–773 µs. A prototype copied Float64 rows directly, leaving the dyadic reducer intact. With bounds handling restored, it won 7/8 tall pairs and 5/8 wide on M4. Both Linux repeats qualified, but the wide M4 result fell short. The [revert](https://github.com/davidmashburn/mojj/commit/150197d) keeps the new semantic tests. Reconsider the experiment with a representative application shape and a quiet M4 host. A fused reduction would additionally need an explicit contract for custom verbs that process an entire row.

### Mixed operand orders

Compare the retained matrix × vector path at `c06d309` with `15a1b77` in
the same binary workload for each revision. Estimate crossover shares from
the isolated paired samples, then time 100-call batches with 0, 5, 10 and 50
matrix × vector calls, interleaved with vector × matrix calls. Keep the two
matrix shapes separate. Report all eight paired ratios through their median
and win count, with two Linux runs. These mixes test sensitivity to operand
order. An application-level prediction still requires its actual call mix.

The [mixed benchmark and samples](https://github.com/davidmashburn/mojj/blob/db73eba/tests/perf/dot/mixed.md) are complete. Five matrix × vector calls per 100 was the smallest tested share that won seven of eight pairs on both shapes in both Linux runs. At an even split, median elapsed time fell by 37–38%. The loaded M4 produced no seven-win result. Keep the retained implementation. Resume tuning when an application supplies representative shapes and call counts or when a quiet M4 is available to repeat this comparison.

On 2026-11-20 the M4 repeat was postponed. Across three consecutive five-second samples, the ten-core host had 0.1–1.9% idle CPU and a one-minute load average of 207–215. No new benchmark timings were collected. A search of local Mojo project sources found no direct Mojj importer outside the library and planning checkouts from which to obtain an application call mix.

A subsequent GitHub code search for `mojj extension:mojo` returned 27 files, all in the Mojj repository. Searches for direct imports likewise returned only Mojj files. A search for the repository URL in `pixi.toml` returned no matches. These searches identified no external workload to measure. Private or unindexed callers could still supply one.

The [second Linux comparison](https://github.com/davidmashburn/mojj/blob/7bd4b69/tests/perf/dot/mixed.md#linux-replication) reproduced the seven-pair result across both shapes at ten and fifty matrix × vector calls per hundred. At five calls the wide matrix won six of eight in one sample. Use ten as the smallest tested share meeting the criterion in all four Linux samples. An application workload is still needed for a deployment estimate.

The [2026-11-23 M4 repeat](https://github.com/davidmashburn/mojj/blob/39eb055/tests/perf/dot/mixed.md#apple-m4-repeat) ran at substantially lower host load. At ten matrix × vector calls per hundred the retained implementation won six of eight tall pairs and eight of eight wide pairs. At fifty it won all eight on both shapes. Further tuning depends on representative application shapes and operand-order counts.
