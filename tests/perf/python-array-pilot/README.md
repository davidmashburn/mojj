# Prepared Float64 array pipeline on Apple M4

These baseline measurements precede automatic row fusion. The [follow-up comparison](../fusion-research/prepared/README.md) times the current implementation against eager execution.

The installed wheel evaluates `numpy_sum axis 1 numpy_diff axis 1 A numpy_add offset` on a C-contiguous matrix and a row offset. All three scientific operations run in Mojj. The table gives median microseconds per repeated call over seven blocks. The first three columns of times are complete computations with owned outputs. The final two are separate measurements of boundary components.

| Matrix | Python prepared call | Mojo kernels on prepared nouns | NumPy expression | Python input/output adapters | Mojo input copies |
| --- | ---: | ---: | ---: | ---: | ---: |
| 2 × 3 | 6.35 | 0.71 | 2.55 | 3.21 | 0.33 |
| 128 × 64 | 53.96 | 44.00 | 13.59 | 3.64 | 2.58 |
| 1,024 × 256 | 1,539.67 | 1,359.38 | 281.91 | 9.98 | 68.63 |

Preparing the phrase took 6.51 µs once per callable. For tiny inputs the Python adapters alone cost more than the three native operations. On the largest input the native operations take about 1.36 ms on already-owned nouns. Improving the boundary helps tiny calls. For larger matrices, first profile broadcasting, first differences, reductions and their intermediates. Whether fusion or a faster individual kernel will help most is open. Each column has its own timing loop, so adding or subtracting medians cannot attribute exact costs.

## Reproduce

From the repository root, run `python tests/perf/python-array-pilot/run.py` with NumPy installed in that Python, Pixi on PATH and the project's Mojo environment available. The script builds a fresh wheel, installs it into a temporary directory, compiles the native comparison with FP contraction disabled, validates the values and timing sinks, and writes [measurements.csv](measurements.csv). The recorded host was Apple M4, macOS 27.2.1, CPython 3.13.11, NumPy 2.5.5 and Mojo 1.1.0, using the local implementation on base `b4eac7b`.

Matrices and offsets use deterministic binary fractions. Each result agrees exactly with NumPy on these inputs. At the start of each block a separate warmed native executable measures the same three kernels and the actual conversion of both C descriptors into owned nouns. Its source is [kernels.mojo](kernels.mojo). The Python process rotates the order of the prepared, NumPy and adapter-only calls. The adapter control validates and describes real inputs, and allocates/copies an ndarray from a retained reference output. It excludes the native evaluator and the Python-to-Mojo call. End-to-end calls include dispatch, allocations and a result-element read. The smallest block has eight calls, making short component timings at the largest shape especially sensitive to noise. Setup and process launches are outside timing. The experiment covers one machine, one layout and three shapes. Strided inputs have correctness coverage in the installed tests.
