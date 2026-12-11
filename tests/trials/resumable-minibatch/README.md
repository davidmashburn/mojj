# S5: resume minibatch regression across a process exit

This is the save/restore RNG experiment from
`origin/project-planning:plans/work-packages.md`, S5. It changes only this
directory. NumPy owns sampling; the caller owns checkpoints and training state.
Mojj evaluates the arithmetic through shipped, installed `jj.prepare` phrases.

## Workload and ownership

Fit an intercept and slope to nine fixed, noisy samples with SGD on half the
mean squared error. Three epochs each draw one PCG64 permutation and use batches
of **4, 4, 1**. Every batch calls these prepared phrases, with Float64 ndarrays:

```text
residual: (X matmul weights) numpy_subtract target
gradient: ((numpy_transpose X) matmul residual) numpy_divide count
update:   weights numpy_subtract (rate numpy_multiply gradient)
```

`X` includes an intercept column; `count` is the actual batch length, including
the singleton tail. The learning rate is 1/8. Python gathers the sampled rows
and tracks progress; it performs no model arithmetic in the training loop.
The prepared callables are rebuilt in each process, never serialized.

The writer stops after four batches: the first batch of the **second epoch**.
Its cursor is 4 in permutation `[7, 4, 2, 8, 0, 3, 5, 1, 6]`. It saves JSON
and exits. Another interpreter reads the file, finishes the five already-drawn
samples `[0, 3, 5, 1, 6]`, and draws the third epoch's permutation. Four separate
pieces of caller state are necessary:

| State | What it determines |
| --- | --- |
| PCG64 state, including `has_uint32` and `uinteger` | Future draws: the next epoch's permutation. It is saved **after** drawing the current order. A seed restarts the stream; it does not restore its position. |
| Already-drawn permutation | The current epoch's remaining sample order. Restoring RNG state does not recover past draws. |
| Epoch and cursor | Which samples remain and when to draw another permutation. |
| Intercept and slope | The numerical starting point for the next update. |

The immutable dataset, batch size, learning rate, phrases and epoch count belong
to the fixture identified by `mean-square-regression-v1`. Its checkpoint schema
is version 1. Change that fixture ID when changing its contract. The loader
requires the exact NumPy version and an explicit PCG64 state, a valid permutation,
a batch-boundary cursor and finite weights. Unsupported versions fail rather
than silently restarting. JSON integers preserve the full PCG64 state;
`float.hex` preserves the model's Float64 values. No pickle or executable payload
is loaded. This is local serialization for this fixed trial, without a general
checkpoint format, atomic replacement or a corruption/authenticity guarantee.

## Checks

`trial.py` runs eight distinct worker processes: uninterrupted, checkpoint writer,
checkpoint reader, and five negative continuations. Every worker imports the same
installed wheel from outside the source tree. The good run checks:

- Every sample ID and every post-update model against an independent scalar
  `fractions.Fraction` oracle using literal expected permutations.
- The writer trace against the uninterrupted prefix and the reloaded trace
  against its entire suffix: fourteen remaining samples, including the next
  epoch's shuffle. The checkpoint is the actual file passed between processes;
  its SHA-256 is unchanged after reload.
- Exact Float64 model values (`float.hex`, no tolerance) after all nine updates,
  plus equal final RNG state. The reference verifies that its intermediate
  residuals, gradients and weights are exactly representable in Float64.

| Negative continuation | Required observation |
| --- | --- |
| Replace saved RNG state with the initial seed's state | Current five samples unchanged, next epoch order and final model differ. This also models a naive fallback for missing RNG state. |
| Advance the saved RNG by one unrecorded draw | Current five samples unchanged, next epoch order and final model differ. |
| Substitute the previous epoch's permutation | Current five samples differ, next epoch order unchanged, final model differs. |
| Reset model weights | Remaining sample order unchanged, final model differs. |
| Reset cursor to zero | Repeats consumed samples, remaining sequence and final model differ. |

Separately, missing RNG state, unsupported schema/NumPy versions, duplicate
permutation entries, a cursor inside a batch, and nonfinite weights must each
raise `ValueError`. There is no missing-state fallback in the loader.

## Reproduce with locally available tools

Reuse an existing Pixi environment with the repository's pinned Mojo **1.1.0**.
Activate it with `--as-is` so neither its installation nor lockfile is changed.
The following command assumes the primary checkout has that environment;
otherwise point `--manifest-path` to an existing installation. Run from this
checkout's root, in a subshell:

```sh
(
  mojj_primary="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"
  eval "$(pixi shell-hook --as-is --shell zsh --manifest-path "$mojj_primary/pixi.toml")"
  uv run --offline --no-project --python 3.13.11 \
    --with numpy==2.5.5 --with setuptools==84.2.1 --with wheel==0.48.0 \
    python -I -B tests/trials/resumable-minibatch/run.py \
    --output-dir /tmp/mojj-s5-evidence
)
```

The output directory must not exist; this avoids overwriting earlier evidence.
All Python/build requirements must already be cached locally. The driver fails
offline if they are missing. Mojo's directory alone on `PATH` is insufficient:
the activated `MODULAR_HOME` is needed to locate its standard library.

`run.py` reuses the disposable-source/installed-target pattern from
`../general-prepared/run.py`. It copies `python/`, `src/`, `pixi.toml` and the
notices into scratch, builds the ordinary wheel with `uv build --offline
--no-build-isolation`, installs it with `uv pip install --offline --no-deps
--target`, and invokes `trial.py` with `-I -B`. Packaging's existing build uses
`--fp-mode contract=off`. The driver checks exact Python and package-tool versions,
the pinned Mojo version, wheel/installed-file hashes and copied source identity.
It removes scratch source, build products, wheel, target installation, worker
files and logs on success or failure. The existing Pixi runtime and tool-managed
caches are retained. Only `checkpoint.json` and `result.json` remain in the
requested output directory.

To check an existing installed target without building:

```sh
python -I -B tests/trials/resumable-minibatch/trial.py \
  --installed /path/to/installed-target --output-dir /tmp/mojj-s5-existing
```

That interpreter must have Python 3.13.11 and NumPy 2.5.5. This path records
installed artifact identity but does not establish the wheel's build provenance.

## Evidence and decision

The retained run is in [results/result.json](results/result.json); the exact
intermediate checkpoint is [results/checkpoint.json](results/checkpoint.json).
The report records the source/planning revisions, trial/source/wheel hashes,
installed artifacts, versions, expected orders, all nine reference-matching
updates, each negative continuation and each rejected checkpoint.

**Recommendation:** keep RNG and training-state ownership in the caller. This
workload needs no Mojj RNG, model, prepared-state or checkpoint API. Existing
installed phrases suffice for the numerical portion of resumable SGD. A caller
needing Mojj-owned random draws would be a different experiment.

## Recorded verification

**PASS, exit 0**, on macOS 27.2.1 arm64, CPython 3.13.11, NumPy 2.5.5,
Mojj 0.1.0 and Mojo 1.1.0 (8189361e). The final capture was
**2026-12-11 07:23:13 UTC** at source revision
`218dd0389059605bdd8febf27f4295efafdd252b`, with no changes in `src/`, `python/`
or `pixi.toml`. The locally recorded planning revision was
`9d6b4c2195e03658f46d4a76bfb031f87573c15d`; no fetch was performed.

The final replay built and installed a fresh wheel offline from a clean checkout
of that source revision. It reproduced the earlier checkpoint byte for byte,
all nine model updates, the fourteen remaining sample IDs, five negative
continuations and six rejected checkpoints. All eight workers agreed on the
hashes of six installed package files, including both native binaries. An
additional control requested a missing installation while Mojj was importable.
The identity check rejected the ambient package. The retained record includes
the hashes of both scripts used for this replay.

The exact final model is:

```text
intercept = 17294309677 / 34359738368  = 0x1.01b48e4b40000p-1
slope     = 76372505643 / 68719476736 = 0x1.1c827f42b0000p+0
```

The independent oracle's MSE falls from 6.3125 to 0.02428721983480908. This is a
numerical correctness check, not a timing or optimization claim. A separate
static check parsed both Python files and checked every trial text file for a
final newline and trailing whitespace. The final inventory contains exactly
five files: this README, `run.py`, `trial.py`, and the two JSON artifacts.

The initial PATH-only build failed to find Mojo's standard library. It was
superseded by the fully activated runs; its disposable build was cleaned. An
offline probe also found wheel 0.45.1 unavailable locally; the runs pin the
already cached wheel 0.48.0. No package requirements or lockfiles were edited.

Confidence is **high for this fixture on the recorded artifacts and versions**,
based on fresh-process execution and exact independent references. A failed rerun
with those artifacts, or a mismatch between retained evidence and tested sources,
would change that assessment. This tests a deliberate batch-boundary save and
process exit, not a crash during file writing. The saved PCG64 state had no pending 32-bit draw, so restoration with a populated cache remains untested. Other RNGs, NumPy versions,
platforms and stochastic model operations remain unverified. The built wheel
uses the existing local Pixi runtime; relocating it without that runtime was
not tested.

Full Mojo/Python suites, `pixi run test`, `pixi run demo` and
`pixi run package-smoke` were skipped because this isolated trial changes no
core implementation. No UI checks apply.
