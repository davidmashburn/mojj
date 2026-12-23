# S6: NumPy file ownership, Mojj array computation

This bounded experiment uses a saved sample-by-channel measurement matrix.
NumPy writes an 8 × 3 native-endian Float64 `.npy` file and loads it as a
read-only memory map. The existing installed Python API prepares
`numpy.mean axis 0 samples` once and computes one mean per channel. NumPy saves
the resulting vector, then reopens it as an ordinary ndarray. Shape `(3,)`,
Float64 dtype and every value must match an independent Python `math.fsum`
reference exactly. The fixture uses small binary fractions with exact sums.

The trial also checks the mapped input before and after evaluation, and reopens
the source with ordinary NumPy. Source shape, dtype, every Float64 bit (including
negative zero), and the full `.npy` file SHA-256 must remain unchanged. The result
owns its storage and does not share memory with the source. Every NumPy save and
load explicitly uses `allow_pickle=False`.

## Reproduce from exact source

From the repository root, with Git, Pixi, `uv`, a C compiler/CPython headers and
an already available CPython 3.13 (or `--python /path/to/python`):

```sh
pixi run --frozen python3 tests/trials/npy-interop/reproduce.py \
  --output-dir tests/trials/npy-interop/results-new
```

The default preserves the historical trial. To evaluate another trusted commit,
append `--revision "$(git rev-parse HEAD)"` and choose a fresh output directory.
The runner requires a full lowercase commit ID and runs build code from it.
Run `python3 -B -m unittest discover -s tests/trials/npy-interop` to check the
provenance logic without building a wheel.

The output directory must not exist. The runner exports only the committed build
inputs (`src/`, `python/`, `pixi.toml`, `pixi.lock`, and notices) by default from revision
`22c231d3c2a1fde5a262fed953dd633132e798cb`; working-copy changes cannot enter the
build. It checks each exported file against its Git blob and records SHA-256s
before and after building. It reuses `python/setup.py` and the `uv build` flow
from `python/test_installed.py`, with an empty uv cache and no prebuilt Mojj
artifacts. The package helper verifies the pinned Mojo version and compiles the
native library. Build dependencies and `numpy==2.5.5` may require index downloads;
the runner disables automatic Python downloads.

Two new virtual environments use the same CPython: one installs that wheel and
NumPy, the other installs only NumPy. The producer runs `check.py` with `-I -B`
from a disposable directory under the trial and checks that Mojj was imported
from the producer venv. The consumer runs
`consume.py` separately with `-I -B`, verifies Mojj cannot be imported, and checks
both files against its own literal fixtures, including all bits and independent
file hashes. Neither evaluation process launches a build or subprocess.

`arrays/` contains the two `.npy` files and their producer/consumer JSON reports.
`provenance.json` records the source revision/tree, source hashes, compiler
identity, wheel-archive and member hashes, and installed payload hashes. It checks
the wheel's `RECORD`, compares every installed wheel payload byte (except the
installer-rewritten `RECORD`), and independently checks installed `RECORD` hashes
before and after evaluation. The installed Python modules must match the Git
export. For macOS builds that generate `_deployment.py`, the runner also
reconstructs that file from both installed images’ load commands and SHA-256
hashes of the three toolchain runtime libraries. The generated file is checked
separately from the committed modules.

On December 23 the historical revision and `74163e5` both passed on Apple
arm64. The two runs wrote byte-identical input and result files. Both images in
the newer wheel specified macOS 27.2 on this host. This exercises a local
build and install only.

`run.log` retains commands and output with local
paths replaced by `$CHECKOUT`, `$WORK`, `$OUTPUT`, and `$HOME`. A failure leaves
diagnostics but no overall success report. Disposable exports, wheel, environments
and uv cache are removed automatically, including on a failed run. The existing
Pixi toolchain and its caches remain in place.

See [verification-22c231d.md](verification-22c231d.md) for the fresh run and
[provenance.json](results-22c231d/provenance.json) for its hashes. The original
[verification.md](verification.md) and [results/](results/) remain historical
evidence of the earlier `numpy_mean` spelling on a reused installation with
unknown native-source provenance. They do not verify the current dotted phrase.

To rerun just the producer in an existing dedicated wheel/NumPy venv:

```sh
"$NUMPY_PYTHON" -I -B tests/trials/npy-interop/check.py \
  --output-dir tests/trials/npy-interop/arrays-new
```

This alone does not establish the wheel's source provenance or run the separate
consumer. NumPy owns serialization, dtype descriptors and mapping lifetime;
Mojj receives only the numeric ndarray and returns an ndarray. No new file API
or library change is part of the trial.

## Measured behavior and deferred boundaries

The successful run establishes this one native-endian, C-order, finite Float64
rank-two input and its rank-one output on the recorded local installation. It
does not establish general format support, portable wheels, streaming or
out-of-core execution, a zero-copy pipeline, speed or peak-memory improvements.

| Boundary | Required before extending this experiment; not tested here |
| --- | --- |
| Structured arrays and metadata | NumPy can own a structured `.npy` dtype, but the Mojj binding needs explicit selection/conversion to native Float64 columns. Preserve field names, order, units and schema separately; this numeric result carries none of them. |
| Masked data | Preserve a separate mask and define missing-value and reduction rules. Passing only values or silently filling a mask does not preserve masked semantics. |
| Object arrays and protocols | Object arrays need a separate, explicitly authorized serialization policy; this trial forbids pickle. `__array__`, `__array_function__`, Array API or DLPack interoperability needs explicit conversion/dispatch, dtype, device, ownership and lifetime contracts; a NumPy ndarray test establishes none of those protocols. |
| Optional providers | NumPy is required for this consumer. SciPy, pandas, GPU and other providers need their own optional import/dependency, conversion and installed compatibility tests; no provider adapter or dependency was added. |
| Other formats | `.npz` needs archive/key and handle-lifetime rules; HDF5/Zarr need dataset, chunking and resource rules; CSV/Arrow/Parquet need schema, null and metadata rules. Let their owning Python libraries decode into supported arrays and encode results. None was exercised. |
| Other numeric/layout cases | Foreign byte order needs explicit normalization at the ndarray boundary. Higher ranks, other dtypes, empty/nonfinite values and non-C layouts need separate cases; `.npy` accepting them does not establish Mojj support. |

The source and summary are plain arrays. No labels, masks, schemas or Python
objects are implicitly reconstructed from them.
