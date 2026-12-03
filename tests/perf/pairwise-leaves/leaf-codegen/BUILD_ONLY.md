# Native leaf codegen build/check (not timing)

This directory is a **build and correctness gate only**. It is separate from the frozen scratch harness in `leaf-timing` (`PREREGISTERED.md` / `run_linux.py measure`).

- **Product pin:** `50433693590f5101e653906567758e1f9bbbac25`
- **Experiment readers pin:** `5753bc73347a902858e65c6d250312f50698cbaf` (`tests/perf/pairwise-leaves/*` unchanged)
- **No timing**, no synthetic idle attestation, no claim that hosted CI satisfies same-boot manual review for throughput measurement.
- Fresh native Linux x86_64 compiles the throughput ELF, runs historical/matrix/count/`--check` gates, emits assembly and objdump artifacts, and produces `REVIEW-BUNDLE.json` with `measurement_authorized: false`.

The branch-gated workflow `experiment/linux-leaf-codegen-dec03` exists only to produce reviewer-ready native artifacts. Timing requires the separately authorized `leaf-timing` protocol.