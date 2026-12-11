# Installed S6 verification

First checked at **2026-12-11 04:41:13 UTC**. A second run at **04:45:04 UTC** regenerated the JSON record and reproduced both array files byte for byte.

## Environment and provenance

- Checkout: `feat/planning-burn-down` at
  `4101239b9ab9f19e0e9955c87aab38311f8e72a1`. The locally recorded
  `origin/feat/planning-burn-down` points to that revision; no fetch was performed.
  Unrelated uncommitted work was present and was not part of this change.
- CPython **3.13.11**, NumPy **2.5.5**, Mojj **0.1.0**, macOS **27.2.1**, arm64.
- Reused an existing local wheel installation.
  Wheel tag: `cp311-abi3-macosx_27_0_arm64`; generator: setuptools 84.2.1.
  All **13** hashed installation files matched the wheel's installed `RECORD`.
  The installed `__init__.py`, `_arrays.py` and `_native.py` matched the feature
  revision above byte for byte.
- The original temporary wheel archive was unavailable. Two other local archives
  contained different native binaries. Installed file hashes are recorded in
  [result.json](results/result.json).
- **Native source revision and original wheel-archive SHA-256 are unknown.**
  Matching Python files and `RECORD` establish installed artifact identity, not
  which source tree compiled its native library. Installed native SHA-256:
  `3285f59279cf1642ec40ef5bdcffdb6d61948fee191fe66bac5b4bc3575ee18f`;
  CPython extension SHA-256:
  `67154d00bf186286352889359805cbe0884aab9a169681a414875afbb32ac02b`.
- The available pinned Pixi toolchain reports **Mojo 1.1.0 (8189361e)**. This
  reports the available toolchain, not independently verified build provenance.
  The installed library depends on `@rpath/libKGENCompilerRTShared.dylib`.
  No build or installation was started.

## Checks run

From the checkout root, with the installed environment active:

```sh
python -I \
  tests/trials/npy-interop/check.py \
  --output-dir /tmp/mojj-npy-example
```

**PASS, exit 0.** The script rejects a pre-existing output directory; use a new
directory to repeat it. Retained artifacts:

| Artifact | Observed result |
| --- | --- |
| [samples.npy](results/samples.npy) | `(8, 3)`, Float64 (`<f8`), 320 bytes; mapped with `mmap_mode="r"`, not writeable; reopened shape, dtype, all bits and file SHA-256 unchanged. |
| [channel-mean.npy](results/channel-mean.npy) | `(3,)`, Float64 (`<f8`), 152 bytes; independently owned Mojj result; ordinary NumPy reload equals Python `math.fsum` reference exactly: `[2.0, -1.0, 1000.0]`. |
| [result.json](results/result.json) | Success assertions, both source digests, output digest, versions and installation identity. |

A second CPython process ran with `-I -B` in a NumPy-only environment.
It asserted `importlib.util.find_spec("mojj") is None`, loaded both files with
ordinary `np.load(..., allow_pickle=False)`, compared the summary to the literal
Float64 reference `[2.0, -1.0, 1000.0]`, checked both shapes and dtypes, and checked
the source's negative-zero bit and original file hash. **PASS, exit 0** with
CPython 3.13.11 and NumPy 2.5.5. This consumer needed no Mojj installation to read
the files. The two environments were reused, not created by this task.

## Limits

Confidence is high for this fixture on the identified installed artifacts: both
processes performed the stated assertions. A failed rerun on these same artifacts
would change that assessment. This is not a verification of the current native
source checkout; that would require a wheel tied to a known source revision.

Only the bounded trial, separate NumPy consumer and installed artifact checks were
run. Full Mojo/Python suites, demo and package-smoke were deliberately skipped;
no core code changed. No performance, memory, portability, structured/masked,
object/protocol, optional-provider or other-format claims were tested. Their
separate obligations are in [README.md](README.md). No commit or push was made.
