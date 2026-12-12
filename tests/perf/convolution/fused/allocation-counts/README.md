# Scoped convolution allocation events

This isolated C1 follow-up measures **successful calls to the Mojo runtime's
`KGEN_CompilerRT_AlignedAlloc` on the evaluating thread**, during one complete
eager or public-expression evaluation. It uses the real `run[EAGER]` and
`run[PUBLIC]` from [the existing benchmark](../trial.mojo), imported without edits.
It does not infer allocation events from RSS, bytes, live-block deltas, or
source-level buffer counts.

## Observed result

On Apple M4 arm64, macOS 27.2.1, Mojo 1.1.0 (8189361e), with FP contraction
disabled and the compiler's default optimization level 3:

| Signal × width | Eager events per evaluation | Public `Expr` events per evaluation | Eager requested bytes | Public requested bytes |
| --- | ---: | ---: | ---: | ---: |
| 32 × 3 | 254 | 1 | 24,024 | 240 |
| 8,192 × 15 | 73,682 | 1 | 10,937,784 | 65,424 |

Each warmed cell has 15 scopes: three consecutive evaluations in each of five
fresh processes. The median, minimum, and maximum event counts were identical.
The first evaluation without an unmeasured warm-up also produced the same
counts in each of five fresh processes for each path and shape. Every measured
output passed the elementwise check, including in the controls without counting.
These are observations for the finite fixture and tested source snapshot, not
guaranteed counts for arbitrary calls.

The byte columns are the sum of the successful requests' `bytes` arguments,
including repeated allocations. They are neither live memory nor physical
allocator consumption. The public byte totals equal the Float64 output payload
sizes for these shapes. No allocation sites were traced or attributed.

## Boundary and controls

[counter.c](counter.c) uses the repository's existing macOS interposition
technique, restricted to the runtime aligned allocator. Its callback forwards
to the original function and increments thread-local counters only after a
non-null return and only while the gate is enabled. It performs no allocation,
logging, stack collection, or privileged operation. Both generated executables
import this runtime allocation symbol, as recorded in
[metadata.json](results/metadata.json).

The measured scope in [measure.mojo](measure.mojo) is:

```text
prepare owned inputs, prime the gate calls, optionally warm the selected path
for each replicate:
    change the first signal element (outside the scope)
    begin(enabled)
    value = existing run[selected implementation](signal, kernel)
    end()
    check every output, compute checksum, keep output observable, print
    destroy the returned output (outside the scope)
```

The scope includes temporary and returned-output allocation requests during
evaluation. It excludes compilation, loading, process/runtime startup before
the scope, argument parsing, fixture creation, unmeasured warm-up, correctness
checks, printing, and destruction of the returned output. Temporary storage
destroyed inside the evaluation still contributes its allocation events.

Controls retained in [controls.csv](results/controls.csv):

| Control | Events | Requested bytes | Purpose |
| --- | ---: | ---: | --- |
| Empty begin/end scope | 0 | 0 | Gate/TLS bookkeeping does not itself request a Mojo aligned allocation |
| One `List[Float64]`, length 64 | 1 | 512 | Deliberate known allocation |
| Four separate lists, length 16 each | 4 | 512 | Equal bytes distinguish event counts from byte totals |

The list helper is not inlined, keeps each pointer observable, and destroys
its list before returning to the caller, before the scope closes. The positive
controls therefore count transient events, not only allocations still live
at scope end. Each control has three repetitions in a fresh process. All
allocator failures were zero.

The same controls and full evaluation checks also run with (a) the interposer
loaded but the gate disabled, and (b) a separately linked library built from
the same C source with the interposition section omitted. Both record zero
events/bytes and pass correctness. This establishes counter activation and
matching output behavior; it does not measure instrumentation's time or RSS
overhead.

For each path and shape, each of five fresh processes per configuration runs
three scoped evaluations with:

1. Counting enabled, one unmeasured warm-up.
2. Counting enabled, no unmeasured warm-up. Only replicate 1 is the first path
   evaluation; replicates 2 and 3 have already evaluated the path.
3. Gate disabled, one unmeasured warm-up.
4. No interposition, one unmeasured warm-up.

The driver rotates configuration order between process rounds. There are
80 evaluation processes (240 scopes) and three control processes (27 scopes).
Allocator/dyld debugging variables inherited by the runner are removed only
from its child environments; the counter library is injected only into the
counted/disabled children. The runner inherited `MallocNanoZone` in this run.
No parent environment or machine-wide settings change.

## Correctness and reproduction

Inputs use the existing benchmark's finite, exactly representable fractions:
`signal[i] = (((i*7+3)%31)-15)/8` and
`kernel[j] = (((j*5+2)%17)-7)/4`. Replicates add 0, 1, and 2 to the first
signal element. After every scope, Mojo checks Float64 vector type, length,
and every output against a separate integer convolution oracle divided by
32. These small integer products and sums are exactly representable. Python
independently computes and checks every full-output checksum. No NumPy or
additional dependencies are needed.

From the checkout root with the pinned Pixi environment and Xcode tools:

```sh
pixi run --locked python3 tests/perf/convolution/fused/allocation-counts/run.py --processes 5
```

That replaces the retained `results` files. To keep those observations and
make an independent reproduction:

```sh
pixi run --locked python3 tests/perf/convolution/fused/allocation-counts/run.py --processes 5 --output tests/perf/convolution/fused/allocation-counts/results-repeat
```

[run.py](run.py) builds two temporary libraries/executables and removes them
on success or failure. It checks the original allocation symbol, positive
controls, output values, row counts, and unchanged source fingerprint. A
failure writes a sanitized `blocker.txt` and blocked metadata instead of
claiming counts. Read `status` in metadata before using a dataset. Only
results directories inside this experiment are accepted. The build commands
and compiler diagnostics are in [build.log](results/build.log); checkout,
environment, and scratch paths are replaced by placeholders. The imported
core currently emits two unreachable-code warnings in each build.

The retained evidence is small CSV/JSON/text, not traces:

- [samples.csv](results/samples.csv): all 240 evaluation scopes, including
  process round, order, gate/interposition mode, warm-ups, counts, requested
  bytes, checked element count, and checksum.
- [controls.csv](results/controls.csv): all 27 control scopes.
- [metadata.json](results/metadata.json): UTC timestamps, revision, source
  fingerprint, runtime digest, toolchain/host versions, imports, and cleanup.
- [verification.txt](results/verification.txt): checks and count summary.

## Limits

Confidence is high for these **scoped runtime-boundary event counts**, given
the equal-byte positive controls, empty/disabled controls, actual symbol
imports, unchanged source fingerprint, output checks, and repeated exact
counts. A changed toolchain, failed positive control, or allocations bypassing
this symbol would change the coverage conclusion.

This is not a count of OS/VM allocations, unique addresses, allocator backing
blocks, stack allocations, frees, peak/live storage, or all process `malloc`
calls. Runtime-internal allocations below this boundary, other allocation
entry points, and other threads are not counted. Allocator reuse still counts
as a successful runtime allocation event. No total-process allocation claim
is made. The SDK's `malloc_zone_statistics` exposes live blocks and size
statistics, not the needed scoped event counter; it is not used here.

A replay forced SDK discovery to fail in a directory containing a previous
successful capture. The runner recorded the blocker and cleared the stale
samples. A subsequent successful replay reproduced all 267 records.

The measured scope covers two finite input shapes on macOS. Throughput,
peak RSS, exceptional inputs, and fallback execution remain open.
