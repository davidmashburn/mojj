# Next scientific burninate

The December run has ended. Use the December 11 reconciliation for shipped commits, completed experiments and remaining verification. [December 11 implementation and remaining work](december-11-implementation.md).


Proposed December 2, 2026, against [main at 5043369](https://github.com/davidmashburn/mojj/tree/50433693590f5101e653906567758e1f9bbbac25). The aim is to make more scientific operations usable from Mojj and Python and to find reusable ways to execute their compositions faster. Report usable entry points and measured wins separately. The [restart queue](work-packages.md#december-2-cleanup-and-next-verification) holds the preceding results.

December 10 reconciliation at main `81c103d`: the heads of draft implementation PRs 2–6 and 9–10 are already ancestors of main. Before restarting those items, check main for the shipped behavior. [Planning PR 8](https://github.com/davidmashburn/mojj/pull/8) requires a separate comparison with this branch for unique findings. The numbered experiments below record the original run proposal.

## Budget and stop procedure

Use the active Codex account’s **weekly** window and the default Cursor account’s **monthly Cursor Models** window used by Composer. For each, remaining percentage is 100 minus the provider’s reported used percentage. Test each independently, at the precision the provider supplies. Other sessions using either account draw from the same allowance.

1. At launch, refresh both meters through T3 and verify the account, window, reset time and provider check timestamp. Exercise the stop path against synthetic readings before delegating. Cases include Codex alone below 60%, Cursor alone below 60%, exactly 60%, both healthy, a missing window and a stale reading.
2. Set up a check every minute throughout active work, including while a worker is running, plus checks before dispatch and after results. A reading older than five minutes, a failed refresh or a missing window suspends dispatch. Cancel active model work if current balances cannot be established. Resume from a telemetry pause only after both meters are fresh and sufficient. If continuous checks and worker cancellation cannot be exercised, leave the run parked.
3. **End the whole run as soon as either observed balance is below 60%.** Stop dispatch and retries and cancel outstanding model work on both providers. Checkpoint evidence and incomplete work locally as units finish so stopping needs no final model review. A quota stop closes this run even if the account later resets.
4. Reserve room for delayed accounting. At or below 65% on either meter, stop starting trials and wind down active work. Above that line, admit a batch only when recent consumption, all active workers and final verification fit above the 60% floor. Start with one small worker to measure burn. The five-point margin is an initial operating choice. Provider reporting lag and unrelated account activity can still carry a balance past the floor between observations.
5. Proposed timebox is five hours from launch, as in the previous cycle. End at the earliest of that deadline, either meter’s reset, a quota stop, user stop, or exhaustion of worthwhile trials that fit. Record timestamped readings, worker handles, evidence and stop reason in the local run log. Keep account telemetry outside version control.

## First experiments

| Order | Assignment | Evidence that decides the next step |
| --- | --- | --- |
| 1 | Give Composer 2.5 a bounded baseline task. Check hosted Linux CI for the cleanup revision. Reproduce the pinned scientific inventory on Linux if available and compare qualified names, especially the BLAS and LAPACK sentinels. | Record platform, versions, exact set differences and any CI failure. Diagnose a relevant failing correctness check before building on that path. Emulated Linux is enough for the census. |
| 2 | Add one useful vertical slice. Start with Float64 `scipy.special.exprel`, already classified as a scalar-map fit in the [inventory](https://github.com/davidmashburn/mojj/blob/5043369/docs/inventory/scientific.csv). Composer can build the pinned SciPy fixtures. Test a stable scalar implementation through the existing unary registry. | Compare tiny positive and negative values, signed zeros, large values on both sides of overflow, infinities, NaNs and empty shapes. Establish tolerances before judging the implementation. Verify the typed call, phrase and installed Python call, including dtype and shape. Record any narrower contract. |
| 3 | Independently test one reusable fusion. Try whole-array sum or mean over an existing unary such as `scipy_special_log_expit`. Compare eager evaluation and the existing mapped-reduction reader before changing dispatch. | Use paired M4 runs for small and large arrays, cancellation, NaN order and the fallback paths implicated by the [entropy trial](https://github.com/davidmashburn/mojj/blob/5043369/tests/perf/fusion-research/entr/RESULT.md). Check output bits against eager order and measure allocations and latency. Keep the lowering only if the benefit reproduces and fallback costs are acceptable for the cases enabled. |
| 4 | If a native x86-64 host is available, repeat the predicate, broadcasting and dense cases from the restart queue on the same revision. | Record CPU, toolchain, backend and paired timings. Without hardware, keep the native performance question open and proceed with an independent unit. |

After each result, re-rank the queue. A successful unary slice makes another inventory-backed scalar operation cheap to test. A successful fusion suggests testing a second map with the same reduction contract before generalizing the compiler. If prepared operations instead spend most of their time converting inputs, investigate one existing typed operation such as indexed gather with Int64 indices. Require a representative caller and a boundary-cost measurement before widening the Python ABI.

## Integration and handoff

The execution run begins on explicit launch. Use isolated worker trials. Give Composer finite tasks with a fixture or mechanical check, and reserve Codex for numerical contracts, compiler decisions and independent review. After the first baseline, allow up to two independent trials if the measured budget supports both. Serialize changes to shared registries. Run M4 timings without competing benchmark or build jobs.

Base implementation on current main, reconciling any changes since the revision above. The orchestrator verifies retained changes on a feature branch. Check each advertised entry point, run source and package replays and installed-wheel comparisons for Python changes, and run the project's core test, demo and package-smoke gates for core changes. Record rejected trials alongside the reason to revisit them. End with verified commits, open questions, final meter timestamps and the stop reason. Publishing or merging follows the launch authorization.
