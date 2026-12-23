# Whole-array sums of absolute values

The compiled phrases `numpy.sum of numpy.absolute` and `numpy.mean of numpy.absolute` reduce an owned Float64 array without building its absolute-value array. The producer supplies atoms to the existing pairwise reduction. Scalar receivers use the eager scalar implementation. Int and Bool inputs take the ordinary verb path. Their absolute values sum to an Int, while the mean still requires Float64.

A NaN result triggers a scan of the mapped NaN bit patterns. All finite mapped values are nonnegative, so they cannot introduce a NaN through cancellation of opposite infinities. When all NaNs agree after quieting, their operand order cannot change the result. A conflicting payload triggers eager evaluation to preserve the platform's chosen result bits. The empty mean uses the existing reduction's result.

## Measurements

Apple M4, macOS 27.2.1 arm64 and Mojo 1.1.0. The control evaluates the same compiled expression through its original eager implementation. Compilation and input construction are outside the timer. Evaluations share an owned input, update one element per repetition and check a result-bit checksum for every pair. Nine alternating-order blocks per seed, size, compiler mode and expression gave 1,620 pairs. Other integration tests were running on this host.

Each cell is the range of median paired eager/compiled elapsed-time ratios across the applicable seeds, expressions and default or contraction-off compiler modes. Ratios above one favor the fused path. Seeds generate centered residual arrays or near-one calibration factors, vectors or multidimensional arrays, with independent missing-value positions in each half.

| Input | 5 atoms | 1,024 atoms | 8,190 atoms | 65,536 atoms | 524,288 atoms |
| --- | --- | --- | --- | --- | --- |
| Finite | 11.79–23.78 | 8.38–9.69 | 7.94–8.17 | 7.68–7.75 | 7.50–7.63 |
| Single NaN | 7.40–17.50 | 2.65–3.02 | 2.50–2.57 | 2.42–2.45 | 2.35–2.39 |
| Repeated equal NaNs | 7.19–17.04 | 2.63–3.03 | 2.49–2.63 | 2.40–2.44 | 2.37–2.39 |
| Distinct NaN payloads | 0.95–1.01 | 0.75–0.82 | 0.73–0.79 | 0.74–0.78 | 0.72–0.77 |

The runtime allocator counted zero requests for finite and equal-payload inputs in both tested shapes. Eager evaluation requested 136 bytes for 17 atoms and 524,336 bytes for shape (8, 32, 256). The conflicting-payload fallback requested the same bytes as eager evaluation. These counts cover the evaluating thread's Mojo aligned allocations.

The numerical replay compares full scalar result bits and error messages, including malformed input, dtype rejection, rank zero through four, pairwise block boundaries, signed zeros, subnormals, infinities, quiet and signaling NaNs. Timing and allocation measurements cover this one host and toolchain.

## Reproduction

Run the correctness replay in both compiler modes, then read the retained samples or generate a new sample file.

```sh
bench=tests/perf/fusion-research/map-reduce
work="$(mktemp -d)"
pixi run mojo run -I src "$bench/replay.mojo"
pixi run mojo run --fp-mode contract=off -I src "$bench/replay.mojo"
python3 "$bench/holdout.py" "$bench/holdout.csv.gz"
pixi run mojo build -I src "$bench/trial.mojo" -o "$work/default"
pixi run mojo build --fp-mode contract=off -I src "$bench/trial.mojo" -o "$work/strict"
python3 "$bench/holdout.py" "$work/holdout.csv.gz" "$work/default" "$work/strict"
```

For the separate allocation check on macOS, build the shared research interposer against the same runtime.

```sh
runtime="$PWD/.pixi/envs/default/lib"
cc -O2 -dynamiclib "$bench/../prepared-borrow/count_mojo_allocs.c" \
    -L "$runtime" -lKGENCompilerRTShared -Wl,-rpath,"$runtime" -o "$work/count.dylib"
pixi run mojo build -I src -Xlinker "$work/count.dylib" "$bench/allocations.mojo" -o "$work/allocations"
DYLD_INSERT_LIBRARIES="$work/count.dylib" "$work/allocations"
```
