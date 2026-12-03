# Reproduce native build/check on Linux x86_64

This path is **build/check only**; see `BUILD_ONLY.md`. It does not authorize the `leaf-timing` measurement protocol.

Pinned sources are recorded in `PROVENANCE.json` and sealed in `INPUTS.json` (regenerate with `python3 seal_inputs.py --seal` after any harness edit).

```sh
scratch="$(mktemp -d)/inputs"
python3 tests/perf/pairwise-leaves/leaf-codegen/seal_inputs.py --stage "$scratch"
mkdir "$scratch/stop"
python3 "$scratch/run_native_build.py" \
  --mojo /absolute/path/to/mojo \
  --stop-root "$scratch/stop" \
  --deadline 2026-12-03T14:58:39+00:00 \
  --scratch "$scratch" \
  --out native-build
```

Inspect `native-build/REVIEW-BUNDLE.json`, `codegen/`, throughput assembly/objdump, correctness stdout, and `INCOMPLETE.txt` on failure. Do not run `--measure` or claim throughput from CI output.
