# Installed prepared row reduction

The timed call reuses `mojj.prepare("numpy.sum axis 1 numpy.diff axis 1 A numpy.add offset")` on native C-contiguous Float64 arrays. The region shares the eager reduction's floating-point grouping. Each operand still enters an owned native noun and each call returns a fresh ndarray. The row producer removes the full addition and difference arrays. It also avoids the eager broadcast and difference index calculations. Their individual contributions were not timed.

| Rows × columns | Prepared region, µs | Same wheel forced eager, µs | Frozen eager wheel, µs |
| --- | ---: | ---: | ---: |
| 2 × 3 | 5.670 | 6.432 | 6.204 |
| 128 × 64 | 10.746 | 52.934 | 59.881 |
| 53 × 137 | 10.910 | 49.593 | 50.096 |
| 257 × 513 | 75.719 | 775.734 | 785.545 |
| 1024 × 256 | 133.764 | 1553.271 | 1519.910 |

Medians across seven process blocks on Apple M4, macOS 27.2.1, Mojo 1.1.0, CPython 3.13.11 and NumPy 2.5.5. The 53 × 137 and 257 × 513 shapes were held out from the prior installed pilot. The driver rotates method order, explicitly imports the installed wheel, and compares every output bit with NumPy before timing. Each timed iteration consumes a rotating result element and the driver verifies the accumulated checksum. Input creation, imports, preparation and reference evaluation run outside the timed section. Same-wheel forced eager suppresses the private prepare-time instruction rewrite and leaves the runtime, reduction, inputs, and public invocation identical. The frozen eager control uses the installed checkout built before the prepared changes. [Raw samples](samples.csv)

The independent installed [oracle](oracle.py) ran five expressions over eleven shapes and four layouts, including reversed operands and a column-sum fallback. All 220 outputs agreed bitwise with NumPy 2.5.5 applied to the logical C-contiguous inputs. The frozen and candidate wheels also produced the same combined digest over output bytes and shape/axis error messages.

The installed Mojo shared library grew from 215,656 to 217,000 bytes between these builds. The CPython extension was 51,792 bytes in both. These are file sizes for the complete macOS artifacts, so they include the shared reduction refactor and toolchain metadata.

Preparing the phrase after import took a median 109.8 µs in the candidate and 89.8 µs in the frozen eager wheel. Repeated preparation in the same process averaged 7.92 and 7.15 µs per construction respectively (median of seven process averages, 2,000 constructions each). The two wheels alternated order. These observations cover this phrase and exclude imports and evaluation. [Preparation samples](prepare.csv)

## Reproduce

Build and install the local wheel to its own target under the pinned Pixi environment. Run the driver with an interpreter that has NumPy. It writes `samples.csv` beside the script.

```sh
work=$(mktemp -d)
pixi run uv build --wheel --out-dir "$work" python
pixi run uv pip install --python .pixi/envs/default/bin/python --target "$work/installed" "$work"/*.whl
python3 tests/perf/fusion-research/prepared/run.py "$work/installed"
uv run --python 3.13 --with numpy==2.5.5 python tests/perf/fusion-research/prepared/oracle.py "$work/installed"
```

An optional `--frozen-eager /path/to/prior/installed` adds the third control. The two recorded wheel SHA-256 hashes were `ecfd61380225c86e044eea8b373259224133e88a6739fd228312cd5ac4d706d0` (eager) and `9847e6e240b25d45e703142d8fa4b2cd1a2df73cc4e42570da3ec30b0f0d508a` (region).

To repeat the preparation comparison, run `python3 tests/perf/fusion-research/prepared/prepare.py /path/to/prior/installed "$work/installed"` using a Python interpreter compatible with both wheels.
