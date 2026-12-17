# Evaluate Mojo language changes against Mojj phrases

Proposed on December 17, 2026. Inspected `main` at `ea4474a` with Mojo pinned to 1.1.0. Keep developing the vocabulary, primitive basis, numerical contracts and optimizer on the supported toolchain. Treat each language feature as an independent experiment. No release or performance claim follows from the roadmap.

## First experiment — one expression, two representations

Use `mean of square` as a running example. Confirm the accepted spelling in the current parser first and retain the exact source, description and result as fixtures. Include a primitive, a composition, a fork, an insertion and a malformed phrase. Record operand order, positions, errors and depth limits.

In `src/mojj/_syntax.mojo`, a node carries a kind, position, depth and three integer operands. When union matching works, prototype distinct payloads for a small family of nodes. Keep the indexed arena, positions and depth. Adapt one recognizer in `_optimizer.mojo` while preserving the original description tree. Keep the baseline selectable throughout the trial.

- Compare parsing, displayed descriptions, error positions and evaluation with the current compiled path and the typed equivalent where available. An optimizer rewrite must preserve the first observable error.
- Test empty, singleton, reversed and ordinary inputs, cancellation-sensitive sums, signed zero, NaNs and infinities. Follow the operation’s existing rounding and NaN rules. Use bitwise comparison where required and document any allowed tolerance.
- Measure node size, parsing and preparation time, repeated execution and allocations. Keep the compact node if the candidate adds cost without enough safety or clarity to justify it.

## Independent follow-ups

1. **Metatypes and specialization.** For one composition in `core.mojo`, propagate element type and rank, then try a known shape or layout. Reject a provably invalid combination with a useful diagnostic. Preserve the generic fallback for dynamic shapes. Compare the same reduction with the [operator fusion plan](operator-fusion.md). Verify intermediate rounding, traversal order and exceptions before selecting a fused kernel. Consider derivative rules only after the forward expression agrees. Avoid building a second type system in anticipation of unspecified language features.
2. **Noun storage and access control.** In `nouns.mojo`, compare the separate integer, Float64 and boolean buffers with a single active payload. Keep rank, shape, scalar values and empty dimensions explicit. Preserve validation in `_noun_storage.mojo` at untrusted boundaries. Test malformed shapes, mixed buffers, scalar and empty arrays, dtype promotion and Python conversion. Check existing callers of public fields before restricting access. Measure storage and dispatch independently from the syntax change.
3. **Borrowed input.** Extend the [streaming reduction work](streaming-reductions.md) and [Python API trials](python-api.md). Preserve `views.mojo` semantics for positive, negative and zero strides, live owner edits, reallocation and shrinkage. Reject escaping locals and use after move. Try one transpose or sliding window without materialization, then test overlapping input and output separately. Keep a copying fallback where aliasing or Python owner lifetime is unresolved. Require measured allocation evidence before claiming zero-copy behavior.
4. **Runtime and tooling.** Evaluate dynamic traits or reflection for registries and inspection outside hot loops. Use extensions to organize the vocabulary if imports and phrase resolution remain stable. Profile parsing, preparation, kernel execution and Python overhead separately. Treat async and distributed evaluation as optional callers of the synchronous evaluator. Require a real workload and an explicit reduction order before testing parallel evaluation.

## Evidence and adoption

For each candidate run `pixi run test`, `pixi run demo` and `pixi run package-smoke` on baseline and candidate. Include the relevant primitive-basis and installed Python consumer tests for changed surfaces. Separate compiler upgrades from representation changes by running the unchanged implementation on the candidate compiler too.

Use the same hardware, inputs, optimization settings and warmup policy. Record compiler build, clean and incremental build time, binary size, repeated timings with spread, and allocation counts. Compare stable results across representative small and large shapes. Retain the baseline on semantic divergence or an unexplained regression. Report untested platforms explicitly.

## Collaborative formula trial

First run the [incremental expression trial](incremental-expressions.md) on generated values with a fixed expression. This isolates change tracking and numerical behavior before the formula itself becomes editable.

Following the [integrated roadmap](integrated-roadmap.md), evaluate a converged ymo formula against a versioned dataset from Moxi. Return a result or diagnostic tagged with the document revision, dataset version, evaluator version and numerical settings. Keep prepared objects and arrays local. Delay one result until a newer revision finishes. Moxi must discard the stale result. Check identical inputs under the same numerical contract before claiming reproducibility across machines.

## Compiler checks shared with the other projects

The [Mojo roadmap](https://mojolang.org/project/roadmap/#phase-2) has no delivery dates. The [reference](https://mojolang.org/docs/reference/enum-union-declarations/) documents syntax ahead of the installations checked here. On December 17, 2026, Mojo 1.1.0 and 1.2.0 rejected separate `enum` and `union` declarations. Both accepted an unused async function. Version 1.2.0 warned that async was experimental. The probes never reached matching or exercised a running task.

Use the same small examples across Moxi, ymo and Mojj. Run each separately on the locked compiler and an isolated nightly. Record compiler build, target, flags, exit status, diagnostics and observed output. Distinguish unsupported syntax, accepted syntax, correct execution and expected compile failures. Start with a payload round trip and an omitted match case. Add an owned dynamic callback with a destructor, collection borrows across growth and removal, disjoint versus overlapping mutations, and cancellation during suspension as specifications appear. Keep nightly results advisory. Require the relevant project checks on a supported compiler before changing defaults.

No nightly, application suite or benchmark ran for this plan. Start by recording baseline fixtures and costs on the pinned toolchain.
