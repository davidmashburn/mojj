# S6 verification from committed source

**PASS.** A fresh wheel built from the clean committed build inputs at
`22c231d3c2a1fde5a262fed953dd633132e798cb` evaluated the current dotted phrase
`numpy.mean axis 0 samples`. Two new isolated virtual environments ran the Mojj
producer and a separate NumPy-only consumer, captured at **2026-12-12 03:25:07 UTC**.
Exact capture times and hashes are
in [provenance.json](results-22c231d/provenance.json) and the two array reports.

This is a new run. The earlier [verification.md](verification.md) and
[results/](results/) remain unchanged, including their `numpy_mean` spelling and
explicitly unknown native-source and original wheel-archive provenance.

## Reproduction and environment

From the repository root:

```sh
pixi run --frozen python3 tests/trials/npy-interop/reproduce.py \
  --output-dir tests/trials/npy-interop/results-new
```

The output directory must be new. An already available CPython 3.13 is selected
by default; pass `--python /path/to/python` to select another local interpreter.
Git, `uv`, a C compiler/CPython headers and the pinned Pixi Mojo environment are
required. Build dependencies and the pinned NumPy wheel may be downloaded.

The recorded replay used the repository-root command above with a private output directory. Pixi supplied the pinned compiler, standard library and runtime. The runner's [sanitized command log](results-22c231d/run.log) shows the build,
fresh installations and both `-I -B` invocations from the disposable directory.

Observed environment: CPython **3.13.11**, NumPy **2.5.5**, Mojj **0.1.0**,
Mojo **1.1.0 (8189361e)**, uv **0.12.19**, setuptools **84.2.1**,
macOS **27.2.1**, arm64. The compiler executable, `std.mojoc`, runtime library and
local toolchain configuration hashes are recorded without personal absolute paths.

An initial attempt supplied only the compiler's `PATH` and failed before any
wheel was produced: `unable to locate module 'std'`. Full Pixi activation resolved
that setup error. The runner now rejects a missing `MODULAR_HOME` before creating
outputs. An initial successful run was repeated after tightening the audit; only
the final run matching the delivered scripts is retained.

## Provenance and independent checks

| Check | Observed result and retained evidence |
| --- | --- |
| Clean source inputs | `git archive` exported exactly 99 files under `src/`, `python/`, `pixi.toml`, `pixi.lock` and notices from the full revision above. Every exported byte matched its committed Git blob; SHA-256s were unchanged after building. Tree: `0f3414f1b2843ada2f0f00a3c9bd92b9e78b4993`. [Source manifest](results-22c231d/provenance.json). |
| Fresh native build | The existing `python/setup.py` helper checked the Mojo pin and compiled `native.mojo` with `--emit shared-lib --fp-mode contract=off`; the C extension was also compiled. `uv build --wheel` used a fresh task cache and clean export. [Build log](results-22c231d/run.log). |
| Wheel → installed identity | The wheel has 10 members. Its complete `RECORD` was checked, all 9 payload members matched installed bytes, and all 13 hashed entries in the installer-rewritten `RECORD` verified. Only `RECORD` itself has no internal hash; its full-file SHA-256 is recorded separately. Both checks repeated unchanged after evaluation. The three Python modules and notices also matched committed source hashes directly. [Wheel and install hashes](results-22c231d/provenance.json). |
| Mojj producer | `check.py` ran in its fresh wheel/NumPy venv with `-I -B`, asserting isolation and installation within that venv. It prepared the dotted phrase once; mapped the `(8, 3)` native Float64 input read-only; compared the owned `(3,)` result exactly to a Python `math.fsum` oracle; and verified source shape, dtype, all bits (including negative zero) and full file hash before/after. [Producer report](results-22c231d/arrays/result.json). |
| Independent consumer | `consume.py` ran in a different fresh NumPy-only venv with `-I -B` and asserted `find_spec("mojj") is None`. Ordinary `np.load(..., allow_pickle=False)` reopened both files. Separate literal fixtures verified every bit, shape, dtype and independently serialized file hash, without reading the producer report or importing its fixture/oracle. [Consumer report](results-22c231d/arrays/consumer.json). |
| Persisted arrays | [samples.npy](results-22c231d/arrays/samples.npy): 320 bytes; [channel-mean.npy](results-22c231d/arrays/channel-mean.npy): 152 bytes, values `[2.0, -1.0, 1000.0]`. Both match the historical array files byte for byte, despite the different phrase spelling and known-source build. |

Additional local checks used temporary synthetic source/wheel/install fixtures:
the provenance helpers rejected modified source bytes, an installed payload
modified independently of `RECORD`, and invalid installed manifests, including an empty file, an omitted payload, a duplicate entry and an unhashed payload. A separate
stdlib audit reconstructed the source archive and read committed Git blobs to
verify the saved source hashes, checked the delivered trial-script hashes and
array digests, and reconciled wheel/installed hash maps. Historical files were
checked against Git and remain unchanged. Python syntax and `git diff --check`
were also checked. See the retained [audit results](results-22c231d/audit.txt).

## Limits and cleanup

Confidence is **high for this exact fixture and observed local build chain**.
A mismatch in committed-source, archive, wheel or installed hashes, or a failed
isolated rerun, would change that assessment. This is procedural build evidence,
not a signed attestation or a claim of deterministic binary reproduction.
The repository leaves setuptools/wheel build dependencies unpinned; a future
build can resolve different versions and have different binary/archive hashes.

The wheel tag is `cp311-abi3-macosx_27_0_arm64`; portability beyond the recorded
machine and runtime was not tested. The build logged existing compile-time
unreachable-code warnings, a missing `Modules/_hacl` search-path warning and a
macOS deployment-target warning. These did not prevent this local run. The
native library still needs the matching Pixi runtime at its build location.

Disposable source exports, wheel archives, virtual environments, uv caches and
synthetic-check fixtures were removed. The existing shared Pixi toolchain and
its caches were preserved. Consequently the saved wheel hash identifies the
archive checked during this run; no wheel binary is retained for later inspection.
Reproduction builds a new wheel and records its own hashes. Retained evidence is
limited to sanitized logs/manifests and the tiny `.npy` fixtures.

Only this trial changed. Full `pixi run test`, `pixi run demo`,
`pixi run package-smoke` and the broad installed-API suite were skipped; no core
or packaging code changed. No performance, memory, zero-copy, out-of-core,
other-dtype/layout/format or optional-provider claims were tested. The deferred
boundaries remain in [README.md](README.md). No commit, push, external write or
further delegation was performed.
