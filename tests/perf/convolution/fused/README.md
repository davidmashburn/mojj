# Ordered window products through public Expr

With a Float64 vector on each side and a positive kernel width, Mojj recognizes the ordinary convolution phrase from the parent directory. Removing kernel reversal produces the corresponding correlation phrase. Both compile to one window product with a compile-time kernel direction. Changed window and dot operands are near misses. Descriptions still come from the expression tree.

The evaluator rounds each product using the arithmetic fence already used for diagonal products. It seeds the reduction with the last product and adds preceding products from right to left. The eager path determines the result for empty kernels, other ranks and dtypes, unusual storage, and outputs containing NaN. A nonempty kernel longer than the signal gives an empty Float64 vector. Recomputing eagerly after a NaN can cost more than starting eagerly.

## Measurements

Median microseconds per complete call, seven fresh processes per path and shape. Eager is the explicit typed fork of window formation, dot and kernel reversal. Expr is the ordinary public dyad. Direct is a handwritten right fold over the same Float64 Nouns. The older direct comparison in the parent directory uses a different reduction order.

| Signal | Width | Eager µs | Expr µs | Direct µs | Eager / Expr | Window matrix elements avoided |
|---:|---:|---:|---:|---:|---:|---:|
| 32 | 3 | 19.536 | 0.178 | 0.156 | 109.8 | 90 |
| 32 | 7 | 22.269 | 0.300 | 0.288 | 74.2 | 182 |
| 32 | 15 | 21.246 | 0.411 | 0.396 | 51.6 | 270 |
| 1024 | 3 | 583.579 | 4.457 | 3.619 | 130.9 | 3066 |
| 1024 | 7 | 738.474 | 9.773 | 8.979 | 75.6 | 7126 |
| 1024 | 15 | 936.368 | 20.277 | 19.581 | 46.2 | 15150 |
| 8192 | 3 | 5417.500 | 40.735 | 34.643 | 133.0 | 24570 |
| 8192 | 7 | 8296.000 | 123.252 | 114.813 | 67.3 | 57302 |
| 8192 | 15 | 15964.000 | 324.385 | 287.877 | 49.2 | 122670 |

The final column counts logical Float64 elements from the eager matrix shape, output length times width. Eager also collects one window vector per placement, reverses the kernel and creates a width-element product vector for each output. The finite fused path accumulates in scalars and allocates its output list at final capacity. For 8192 × 15 the assembled matrix alone holds 981,360 bytes of Float64 elements. These are source-level storage counts. The timing run recorded no allocator trace or compiler temporary-buffer measurements.

Run `python tests/perf/convolution/fused/run.py` with NumPy and Pixi available. Use `--check-only` for the oracle without timing. The harness checks every output for binary-fraction inputs against NumPy where the operations agree and uses explicit empty outputs when the kernel is longer. Each process warms its own path, varies the first signal element, keeps each output buffer observable and verifies the accumulated first element. Execution order rotates and [raw samples](measurements.csv) include repetition counts. The optimizer tests cover zero width, both kernel directions, ranks, signed zero, cancellation, contraction and NaN payloads.

Measured on Apple M4 arm64, macOS 27.2.1, Mojo 1.1.0, NumPy 2.5.5, in the working tree based on b4eac7b, with `--fp-mode contract=off`. CPU frequency and background activity were uncontrolled. The largest observed public-Expr sample range was 1.65× at 8192 × 7. Absolute speed, relative overhead versus direct and allocation behavior on other systems remain unmeasured.

## Peak resident memory on macOS

The same benchmark executable ran on Apple M4, macOS 27.2.1, from
`363b0d3` with Mojo 1.1.0 and FP contraction disabled. For each path
and shape, three fresh processes each ran one warm-up and one measured
call. The path order rotated each round. BSD `time -l` reported the
maximum resident set size of each executable in bytes. The table shows
the median in MiB. [All 36 observations](peak-rss.csv) include the
checksum from the measured call.

| Signal length | Kernel width | Public phrase (MiB) | Eager fork (MiB) | Direct loop (MiB) |
| ---: | ---: | ---: | ---: | ---: |
| 32 | 3 | 11.34 | 11.58 | 11.38 |
| 8,192 | 15 | 11.41 | 16.42 | 11.48 |
| 32,768 | 15 | 11.83 | 31.28 | 11.81 |
| 32,768 | 63 | 11.83 | 70.58 | 11.81 |

At length 32,768 the eager fork's peak grew by about 39 MiB when the
kernel widened from 15 to 63. The public phrase and the direct loop
stayed within 0.1 MiB of their respective width-15 medians. These peaks
include the process image, runtime, inputs, outputs and allocator state.
The measurements cannot isolate an allocation count or assign the whole
difference to the window matrix. Each reported first-output checksum
matched the independent sum of exact binary fractions for the fixture.
This memory run covered finite signals and kernels on one host. A separate
[allocation experiment](allocation-counts/README.md) counts successful calls
to the Mojo runtime's aligned allocator during evaluation of two finite fixtures.

To reproduce a single observation on macOS, run from the checkout root
in the pinned Pixi environment. Use `eager`, `phrase` or `direct` as
the first executable argument. Keep the final repetition count at one.

```sh
(
  scratch=$(mktemp -d) || exit 1
  trap 'rm -rf "$scratch"' EXIT
  mojo build --fp-mode contract=off -I src tests/perf/convolution/fused/trial.mojo -o "$scratch/trial" &&
    /usr/bin/time -l "$scratch/trial" eager 32768 63 1
)
```

On the same two shapes, the [exceptional-input trial](exceptional/README.md) measured one extra allocation over eager evaluation when an output contained NaN. That allocation requested one output vector, 240 or 65,424 bytes. Infinities and overflow that produced no NaN kept the single-allocation path. The experiment measured allocation events and bytes only.
