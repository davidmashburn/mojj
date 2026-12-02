# Prepared reductions along either matrix axis

The installed Python binding can fuse a trailing-vector addition, a first difference, or their composition into a matrix sum, mean, or product along the same axis. For example, `numpy_mean axis 0 numpy_diff axis _2 A numpy_add offset` returns the mean adjacent change down each column. The preparer places one marker in front of the original instructions. The interpreter checks the current operand ranks and broadcast shape on every call. If they fit, the shared native reducers read the produced values directly. If a fused output contains a NaN, the interpreter replays the original instructions so competing NaN payloads propagate exactly as in ordinary evaluation. When the shape guard fails, the interpreter also executes the original instructions with their original signed axes.

This schedule eliminates one full intermediate for addition or difference alone and both intermediates for their composition. It keeps the input snapshots and the fresh result required by the Python API. An interior addition may run twice when adjacent differences share a neighbor. Allocation counts follow from the code. Peak memory was not measured.

## Correctness

The installed oracle checked 792 outputs across three reducers, both axes, three producer forms, eleven shapes and four input layouts or value patterns. These include empty and singleton lanes, Fortran-contiguous and reversed inputs, pairwise boundaries, signed zeros, NaNs and infinities. An additional 108 mixed-payload outputs matched ordinary evaluation bit for bit. Every output matched the ordinary Mojo pipeline bitwise. Against NumPy 2.5.5, shapes, NaN classifications and every other output bit matched after normalizing inputs to C order. Reusing the same callables across ranks and broadcast shapes produced 59 matching outputs and 49 matching error messages. The previous 220-case prepared-row oracle also passed. [Oracle](oracle.py)

## Timing

Timing uses public installed `mojj.prepare` callables on one Apple M4 with macOS 27.2.1, Mojo 1.1.0 (8189361e), CPython 3.13.11 and NumPy 2.5.5. Each case checks the complete result against NumPy before timing and consumes and checks a rotating result element on every invocation. The timed section includes Python binding, input snapshots, native evaluation, result copying and consumption. Imports, preparation, data setup and reference evaluation run outside the timer.

Seven fresh processes rotate case order and alternate method order within each case. The eager control suppresses only the prepare-time marker in the same wheel. Each case compares the corrected fused and ordinary entry points in the same installed wheel. For the twelve cases previously supported by the row kernel, the sweep also included that frozen implementation in the order rotation.

Each table cell shows the minimum, median and maximum ratio of eager to fused time across the nine producer/consumer combinations. Each combination uses its seven-block median wall time. Higher ratios favor fusion. [Raw timings](samples.csv)

| Input | Down columns, axis 0 | Across rows, axis 1 |
| --- | ---: | ---: |
| 2 × 3 | 0.83 / 1.13 / 1.44 | 0.94 / 1.06 / 1.25 |
| 53 × 137 | 2.53 / 3.05 / 5.19 | 2.32 / 3.27 / 4.88 |
| 257 × 513 | 2.10 / 6.31 / 8.07 | 2.66 / 6.84 / 11.46 |
| 1024 × 32 | 2.58 / 3.64 / 7.53 | 3.88 / 6.04 / 8.62 |

The 54 larger cases consistently favored fusion over ordinary evaluation. The 2 × 3 cases varied in both directions. These measurements cover C-contiguous inputs and this machine. The results do not establish a size threshold for other hosts.

An earlier experiment, before the NaN replay guard was added, compared the two axis schedules. It timed each implementation in the same process, using 32 adjacent, alternating pairs per case. Median paired thread CPU time for the new schedule divided by the old ranged from 0.925 to 1.081 across the twelve cases. At 257 × 513, addition alone took 8.1% more CPU time, difference alone took 6.5% more, and their composition took 3.1% less. The common schedule therefore gives up some performance on particular previously optimized row sums while extending fusion to either axis and two additional consumers. Thread CPU time excludes time when this thread was descheduled. Cache, frequency and resource contention can still affect it. [Paired CPU and wall times](row-control.csv)

The wheel used for the seven-block sweep had SHA-256 `a6267347c1b89f8b6f749955b26c42edbeff584592320a579cf9200eda372735`. Its macOS shared Mojo library was 274,200 bytes.

## Reproduce

Build the wheel from the full checkout and install it to a fresh target. Use a Python environment with NumPy 2.5.5 and the pinned Pixi runtime available. The frozen target is optional for the broad sweep and required by the direct row comparison.

```sh
work=$(mktemp -d)
pixi run uv build --offline --wheel --out-dir "$work/dist" python
pixi run uv pip install --offline --python .pixi/envs/default/bin/python --target "$work/installed" "$work"/dist/*.whl
python -I tests/perf/fusion-research/prepared-axis/oracle.py "$work/installed"
python -I tests/perf/fusion-research/prepared-axis/timing.py "$work/installed" --frozen-row-wheel /path/to/frozen/installed
python -I tests/perf/fusion-research/prepared-axis/row_control.py "$work/installed" /path/to/frozen/installed "$work/row-control.csv"
```
