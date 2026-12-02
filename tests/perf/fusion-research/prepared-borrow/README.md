# Borrowed inputs for prepared axis reductions

A complete named matrix pipeline can read aligned, C-contiguous Float64 inputs directly while reducing them. The measured cases were a trailing-vector addition followed by sum, a first difference followed by mean, and an addition and first difference followed by product. All three returned owned arrays. Strided inputs still required the Python binding to create a contiguous array.

The table gives the range of median wall-time speedups across those three expressions. A ratio of 1.50 means the same-wheel owned-input path took 1.50 times as long as the borrowed path. The prepared callables ran the same axis kernel and differed in where preparation placed its marker. Each invocation included validation, any layout conversion, native evaluation, the returned ndarray copy and reading one result element. Whole-result bit comparisons and preparation ran outside the timer. Each of nine blocks timed both paths twice in alternating order with a randomized starting path. Both wall time and calling-thread CPU time are recorded. [Paired samples](samples.csv)

| Input | Axis 0, down columns | Axis 1, across rows |
| --- | ---: | ---: |
| 2 × 3 | 1.07–1.19× | 1.05–1.10× |
| 53 × 137 | 1.36–1.39× | 1.30–1.49× |
| 257 × 513 | 1.40–1.54× | 1.31–2.52× |
| 257 × 513, reversed rows and every second column | 1.24–1.33× | 1.25–1.59× |
| 1024 × 32 | 1.23–1.35× | 1.48–1.84× |

On a second input seed, a separately installed wheel from immediately before the borrowing change took 1.44–1.52× as long on the 257 × 513 column cases and 1.34–2.56× as long on the row cases. Its 2 × 3 ratios were 1.03–1.08×. Tiny-call differences varied across runs. Both experiments used one Apple M4 running macOS 27.2.1, CPython 3.13.11, NumPy 2.5.5 and Mojo 1.1.0 (8189361e) with FP contraction disabled. The timed wheel had SHA-256 `be1bc4630ada09a1806e9cd5560f953c93a12a22797a2eb6e65accfd69e4ca91`. The separate baseline wheel had SHA-256 `a6267347c1b89f8b6f749955b26c42edbeff584592320a579cf9200eda372735`. [Installed-wheel control](installed-control.csv)

For sum after addition and difference on a 257 × 513 matrix, the owned path requested 1,063,536 bytes in 11 native allocations down columns and 1,061,488 bytes in 11 allocations across rows. The borrowed path requested 4,280 and 2,232 bytes respectively, in six allocations each. An output NaN triggered eager replay, adding 32 bytes across three allocations relative to the owned path. A broadcast requiring fallback added 48 bytes across four allocations. The counter intercepts Mojo's aligned-allocation function on the calling thread. NumPy layout conversions, Python allocations and peak resident memory are outside that measure. [Allocation counts](allocations.csv)

## Reproduce

Run from the repository root with a Python interpreter that has NumPy. Build a wheel and install into a new directory. The default control leaves the region marker after its input names so both operands materialize exactly as they did before direct borrowing. A separate baseline installation may also be supplied. Choose a wheel that already supports fused sum, mean and product on both axes, including the eager NaN replay guard.

```sh
work=$(mktemp -d)
bench=tests/perf/fusion-research/prepared-borrow
pixi run uv build --wheel --python "$(command -v python)" --out-dir "$work/dist" python
pixi run uv pip install --python "$(command -v python)" --target "$work/site" "$work"/dist/*.whl
python -I "$bench/timing.py" "$work/site" --seed 53759 > "$work/paired.csv"
python -I "$bench/timing.py" "$work/site" --baseline-site /path/to/older/site --seed 2777 > "$work/installed.csv"
```

To count allocations on macOS, build the interposer against the pinned runtime and load it into the measurement process. The script checks that interposition counted native calls.

```sh
runtime="$PWD/.pixi/envs/default/lib"
cc -O2 -dynamiclib "$bench/count_mojo_allocs.c" -L "$runtime" -lKGENCompilerRTShared \
    -Wl,-rpath,"$runtime" -o "$work/count.dylib"
DYLD_INSERT_LIBRARIES="$work/count.dylib" python "$bench/allocations.py" "$work/site" "$work/count.dylib"
```
