# Sharing an Arrow array with Mojj and Moxi

Run from the Mojj root with an activated Mojo 1.1.0 environment, a C11 compiler
and a sibling Moxi checkout. Set `MOXI_SRC` to an absolute path to Moxi's
`src` directory for a different checkout layout.

```sh
pixi run experiments/arrow/run.sh
```

The script builds the Mojo readers as a temporary shared library and runs a
C executable against it. The default test needs no Arrow package.
This is a standalone experiment and adds no dependency to either library.

## Synthetic producer

The [Arrow C Data Interface](https://arrow.apache.org/docs/format/CDataInterface.html)
producer in `fixture.c` owns a single heap allocation for `[-4, -1, 0, 2, 5]`.
Only nonempty, contiguous, aligned, unsliced Float64 data with zero nulls and
no validity bitmap is accepted. The producer supplies the allocation base and
byte capacity separately. Arrow metadata alone cannot establish pointer safety.
The fixture trusts the producer's descriptor memory and release callbacks.

The C owner invokes two fixed, synchronous readers in `readers.mojo`. Each
constructs a local immutable span, checks its first element's address against
the expected allocation and returns only a scalar result and success flag.
Neither retains the pointer. The single-threaded fixture has no concurrent
writer. C keeps both handles live through the reads and calls each release
callback once, including on rejection or reader failure. For the owned control,
C allocates and copies the values and releases both original handles **before**
calling the same readers.

* Mojj's `MeanFold[Square]` visits values right to left and computes 46 / 5.
* Moxi's `PlotScale` maps each value from [−8, 8] to [0, 160] in Float32.
  Weighting each pixel coordinate by its one-based position gives 1470.
  This exercises the plot transform, without creating a plot or window.

### Observed run

On Darwin arm64 with Apple Clang 21.0.0, Mojo 1.1.0 (8189361e), Mojj
`ea4474a` and Moxi `722bc0a7`, running `experiments/arrow/run.sh` produced

```text
mean=9.2 weighted_pixels=1470 extra_value_allocations=0/1 (borrow/copy)
rejected=23 second_reader_failure=1 releases_per_handle=1
```

The tests also check the input bytes after successful reads. Rejections cover
type, metadata, nested layouts, lengths outside the allocation, offsets, nulls,
buffer count, absent or misaligned storage, mismatched ownership and previously
released handles. A NaN reaches Mojj and makes the second reader fail.

Allocation counts cover explicit C value buffers only, excluding the common
producer allocation and any runtime allocations. The fixture does not measure
speed or validate arbitrary foreign pointers.

## Optional PyArrow producer

Set `ARROW_PYTHON` to a CPython interpreter with PyArrow and CFFI installed.
The same command runs the synthetic test first, then `pyarrow_trial.py` against
the same compiled readers.

```sh
ARROW_PYTHON=/path/to/python pixi run experiments/arrow/run.sh
```

The optional trial uses PyArrow's low-level `Array._export_to_c` and its CFFI
descriptor definitions. It captures the allocation address and byte capacity as
integers, drops the source array and verifies that its Python wrapper has been
collected before reading. Only the exported handles retain the data for the
trial. In a `finally` block it invokes both real release callbacks and checks
that both function pointers have been cleared, including on rejection.

A full array and a five-element slice starting at offset 2 must give the same
result. The slice has a validity bitmap with nulls outside its logical bounds.
This path trusts PyArrow's exact logical null count and accepts only zero. It
checks the slice against the backing buffer size before applying the offset.
Both Mojo readers verify the address against the base plus the byte offset.
A second slice containing a null is rejected before either reader runs.

With CPython 3.13 and PyArrow 24.0.0 the additional output was

```text
PyArrow 24.0.0 offsets=0,2 mean=9.2 weighted_pixels=1470 null_slice=rejected releases=3/3
```

## Optional sliced files and paired measurements

Use the same Python environment with PyArrow IPC support. Parquet runs when
the PyArrow build includes Parquet and Snappy. All files are generated in the
runner's temporary directory and removed on exit.

```sh
ARROW_FILES=1 ARROW_PYTHON=/path/to/python pixi run --locked experiments/arrow/run.sh
```

`file_trial.py` generates three 131,072-row Float64 chunks with different
patterns. Slicing away the first two and last three rows leaves 393,211 values
across three chunks. Both readers process each chunk separately. The test
checks every mean and position-weighted pixel sum against Python calculations
on the corresponding input slice. Positions restart at one in each chunk.
The trial does not concatenate chunks or compute a cross-chunk mean.

* Uncompressed IPC uses a read-only memory map. The test checks that every
  values buffer lies within the mapped address range.
* Snappy Parquet uses three row groups with dictionary encoding disabled.
  PyArrow reads each group with threads disabled and materializes its values
  before sharing them.
* A second file of each kind contains one null in the middle chunk. Both
  paths validate all three exports and reject the entire slice before any
  reader runs. Each format released 336 array/schema pairs, including six
  on rejection. Every release callback had to clear its function pointer.

### What the measurements include

Each iteration opens and loads the file once, closes the reader, and slices
the column. The two timed consumers use that same column in alternating
order. Both export and validate the chunks, run both Mojo readers, and
release the exports. The copy path also allocates one values buffer per
chunk and copies its visible bytes once for both readers. This adds three
allocations and 3,145,688 bytes copied per pass. The borrow path adds zero
values buffers. Counts exclude reader and decoder internals, CFFI descriptors,
Python objects, allocator reuse and memory mappings.

The column stays alive for both passes, and each consumer holds the Arrow
handles until both readers finish. No pointer escapes. These synchronous,
trusted reads assume no concurrent mutation or file truncation. A slice
can keep a larger allocation or file mapping alive. The experiment does
not establish the safety of asynchronous use or arbitrary foreign pointers.

### Observed timings

One Darwin arm64 run used Mojo 1.1.0, CPython 3.13.11 and PyArrow 24.0.0.
After five warmups, 50 pairs per format gave the following microseconds,
reported as median [p10, p90]. The difference is calculated within each pair.

| Format | Load and slice | Borrow and compute | Copy and compute | Copy minus borrow | Borrow faster |
| --- | ---: | ---: | ---: | ---: | ---: |
| IPC | 212.8 [144.7, 334.6] | 1151.6 [1065.8, 1520.9] | 1235.1 [1141.4, 1632.5] | 79.1 [−83.8, 179.7] | 44/50 |
| Parquet | 816.9 [738.1, 1106.8] | 1162.8 [1135.8, 1422.1] | 1261.9 [1214.2, 1545.4] | 85.9 [−53.7, 248.8] | 41/50 |

The generated IPC file was 3,146,506 bytes and the highly repetitive
Parquet file was 150,885 bytes. File generation is excluded. Repeated reads
favor the filesystem cache, and mapped pages can fault during computation.
Borrowing saved a copy, but some paired times favored copying. These figures
describe one warm-cache workload and cannot predict cold-file performance.

## Reading the whole sliced column

The `ARROW_FILES=1` run also executes [column_trial.py](column_trial.py)
before measuring the individual chunks. In this check the consumer sees
one vector, regardless of how the producer split it. The host skips empty
chunks, validates every nonempty export, and keeps every handle live for
one synchronous call. The call checks addresses and lengths against the
logical row count before accessing any values. It still requires the
trusted backing allocations and exclusion of concurrent writes described
above. A column with no values is outside this trial.

A single `MeanFold[Square]` traverses chunks and rows in reverse, dividing
once. Even for nonnegative squares, changing the traversal can change the
answer. For `[134217728., 1., 1., 1.]` the three ones add up before the
large square. Adding each one after the large square would lose all three.
The pixel calculation traverses forward and keeps one-based positions
across chunk boundaries. The contiguous control concatenates the visible
values into one buffer, releases the exports and calls the original readers.
An independent Python calculation supplies both expected answers.

On macOS arm64 with Mojo 1.1.0, Moxi `0cf725bd`, Python 3.13, PyArrow
24.0.0 and CFFI 2.1.1, default and contraction-disabled builds each passed
all 43 partitions of seven small vectors. Every nonempty chunk starts at
offset one with null padding outside the slice. Controls reject a null
in any chunk, a nonfinite pixel, a wrong address, invalid lengths or count,
an empty column and a wrong dtype. A failed second reader publishes neither
answer. Export release counts are checked on success and failure.

IPC and Parquet each returned 9.45554676751159 and 5,746,535,345,580
for 393,211 values. The borrowed consumer allocated no extra values buffer.
Concatenation allocated one and copied 3,145,688 bytes. Both paths still
use chunk descriptors, and the independent reference materializes Python
values. These are checks of results and explicit copies. The earlier paired
timings describe only the separate per-chunk calculations.
