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

## Run against an installed wheel

Use an interpreter with NumPy and the local Mojj wheel already installed, with
its matching Mojo runtime still available. Run in Python's isolated mode to
exclude checkout imports and `PYTHONPATH`; the script additionally rejects the
checkout's `python/src/mojj` package. The output directory must not exist.

```sh
"$NUMPY_PYTHON" -I tests/trials/npy-interop/check.py \
  --output-dir tests/trials/npy-interop/results-new
```

The script writes `samples.npy`, `channel-mean.npy`, and `result.json`, including
versions, wheel metadata and hashes of installed package files. A
failure raises an exception and writes no success report. See [verification.md](verification.md)
for the actual installed run and provenance limits; [results/result.json](results/result.json)
records the measured output. No build, subprocess, new file API or library change
is part of the trial. NumPy owns serialization, dtype descriptors and mapping
lifetime; Mojj receives only the numeric ndarray and returns an ndarray.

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
