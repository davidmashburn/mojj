# S3 focused verification

**PASS** at 2026-12-11T05:06:06.601709+00:00. The bounded representation and FFT trial
runs on the identified source and toolchain. No representation/toolchain blocker
was found. This is not general public complex/FFT support.

## Tested environment and source

- Checkout branch: `t3/prototype-mojjo-fft`; HEAD
  `0c83e3c10228d7ee711ea0facfa8eec9bf571ab6`.
- Planning reference inspected: `origin/project-planning` at
  `9d6b4c2195e03658f46d4a76bfb031f87573c15d`; S3 in `plans/work-packages.md` and the
  transform wave in `plans/numpy-scipy.md`. No fetch or planning-file edits.
- Mojo 1.1.0 (8189361e); `Apple M4`; `macOS-27.2.1-arm64-arm-64bit-Mach-O`.
- Python `3.15.2 | packaged by conda-forge | (main, Oct 26 2026, 11:33:32) [Clang 21.1.8 ]`; independent oracle uses only its stdlib.
- Built directly from this checkout with `-I src`, `-O3`, and
  `--fp-mode contract=off`; the runner records the exact argument list.
- Only the trial directory was untracked/changed. The JSON records seven SHA-256
  identities: the three executable trial sources, `pixi.toml`, `pixi.lock`,
  `src/mojj/nouns.mojo`, and `src/mojj/_noun_storage.mojo`. Those hashes were
  independently rechecked after the final run. README/verification edits do not
  alter executable sources. The build took 20.048 seconds in
  this run, including process startup and source compilation.

## Invocation and observed results

```sh
pixi run python tests/trials/fft/check.py
```

Exit **0**. The final run reported:

```text
PASS: 81 cases, 7764 independent DFT bins, 143092 round-trip complex values; policy/ownership checks passed
```

All 81 fixture identities and their error metrics are in [results.json](results.json).
There are 73 distinct positive lengths: all of 1..65 plus
97, 127, 257, 1009, 4093, 4096, 65521, and 65536. Prime 65521 is independently
checked for primality. Every output bin is required to be finite.

| Requested unit | Direct evidence and disposition |
| --- | --- |
| Inspect/reuse existing code | **Verified by inspection:** no existing FFT found; reuse of Float64 Noun ownership, validation, shaping, expression evaluation, and differential I/O is documented in README. |
| Concrete complex representation | **Verified:** `[n,2]` Float64 buffer order; exact pack/unpack component values and shapes; wrong dtype, wrong rank/shape, malformed dimensions/foreign storage, and nonfinite imaginary components rejected. |
| Ownership and conversion cost | **Verified:** transferred data address unchanged after shaping; component/input/result mutations remain isolated; input unchanged per fixture; signed zero preserved for singleton. Allocation-inclusive pack/unpack samples retained. |
| Genuine arbitrary-length Mojo forward/inverse FFT | **Verified for the listed lengths:** Bluestein plus three in-place radix-2 transforms, including prime 65521; no FFT library or Python numerical implementation on the execution path. Mathematical factorization coverage within the cap follows from inspection, not exhaustive testing of every length. |
| Inverse scaling | **Verified:** separate `1/m` convolution and `1/n` inverse scaling pass the direct DFT and analytical complex DC/origin-impulse controls. Forward is unscaled. |
| Numerical error and imaginary input | **Verified:** independent full-bin DFT through length 1009, nine bins per larger case, and all-bin round trips. Pure imaginary, mixed complex, shifted impulse, zeros, alternating, `1e-100` and `1e100` fixtures pass. |
| Empty and singleton policy | **Verified:** empty pack/unpack accepted; both empty FFT directions reject; both singleton directions return independent bit-preserving copies. |
| Workspace and realistic limits | **Verified accounting + execution:** sizing/boundary checks and successful transforms at 65536; 65537 rejected. Two `2*m`-Float64 scratch lists give 4 MiB scratch at the cap, at most 6 MiB input/output/scratch payload. Allocator overhead and peak RSS are **unverified**. |
| Local scope and reproducibility | **Verified:** six delivered files, all under this directory; focused runner builds source, checks it, measures it, hashes it, and cleans its temporary executable. No public dtype/core edits, commits, pushes, child agents, live external actions, or full core suites. |

## Error observed, not a universal bound

- Largest forward error divided by input L1 norm:
  **9.06572e-16**
  (`sweep-13`), against budget `5e-13`.
- Largest inverse error divided by `(input L1 norm / n)`:
  **8.86904e-16**
  (`shifted-impulse-31`), against budget `5e-13`.
- Largest round-trip error divided by input maximum magnitude:
  **2.8181e-15**
  (`random-65521`), against budget `5e-12`.
- At prime 65521, the nine oracle bins have maximum forward absolute complex error
  **7.62634e-13** and maximum inverse absolute error
  **1.07374e-17**. The all-bin round-trip maximum
  absolute complex error is **7.93479e-15**.

These norms deliberately avoid per-bin relative errors near spectral zeros.
Large-magnitude absolute errors must be interpreted against the corresponding
input norm in JSON. The independent oracle uses Float64/libm, not high precision.
Large cases do **not** have an all-bin independent oracle; a forward/inverse defect
that compensates outside the nine sampled bins remains possible.

## Conversion and transform cost on this host

Milliseconds per call: **median (min–max)** across seven batches after warm-up.
The runner retains all 35 timing rows and repetition counts. Validation,
allocation, destination zero-fill, result replacement, and scratch construction
are included; parsing, Python, compilation, and input preparation are excluded.
No concurrency or CPU-affinity isolation was applied. Runtime code is sequential.

| Complex length | Pack split vectors | Unpack pairs | Forward FFT | Inverse FFT |
| --- | --- | --- | --- | --- |
| 17 | 0.000554 (0.000504–0.000666) | 0.000362 (0.000337–0.00045) | 0.008783 (0.008079–0.010191) | 0.008433 (0.008129–0.010554) |
| 1024 | 0.01 (0.00875–0.0105) | 0.00825 (0.00725–0.009) | 0.448 (0.36325–0.46575) | 0.40275 (0.378–0.48725) |
| 4093 | 0.038 (0.034–0.042) | 0.034 (0.028–0.062) | 1.891 (1.775–2.21) | 1.967 (1.806–2.289) |
| 65521 | 0.532 (0.463–0.733) | 0.467 (0.432–0.667) | 56.631 (53.721–74.336) | 63.527 (51.944–66.867) |
| 65536 | 0.58 (0.48–5.821) | 0.47 (0.386–14.095) | 59.292 (53.098–83.121) | 65.701 (54.269–158.425) |

The ranges are noisy, with occasional large outliers. These observations
establish finite conversion and execution costs on this M4; they do not establish
performance superiority, portable throughput, or a backend crossover. Memory
figures are Float64 payload accounting from the actual two scratch lists and
sizing checks, not RSS measurements. Benchmarks retain additional caller buffers.

## Limits, skipped checks, and completion

Confidence is **high for this bounded trial on this host**, based on compiled Mojo
execution, independent numerical checks, policy/ownership assertions, matched
source hashes, and maximum-length execution. A failed rerun with matching hashes,
a failing independent bin outside the sampled large bins, or a different
platform/toolchain result would change that assessment.

Deliberately unverified: every large output against an independent oracle;
Linux/x86 and other toolchains; near-overflow or subnormal accuracy; measured peak
RSS and allocation-failure behavior; other axes, batches, plans, threading,
external FFT backends, a public phrase, or a Python FFT entry point. Finite inputs
can still overflow internally at extreme magnitudes. See README for the explicit
length cap, error budgets, ownership contract, and conversion costs.

`pixi run test`, `pixi run demo`, and `pixi run package-smoke` were intentionally
skipped: this task changes no core code and requested a reproducible focused
invocation. No portable performance or full NumPy/SciPy compatibility claim is made.
The requested trial deliverables reconcile; roadmap expansion remains separate.
