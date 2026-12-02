# CPU operator fusion experiments

These experiments ask whether several Mojj compositions can share an element producer, when fusion changes the answer, and when repeated work costs more than an intermediate array. The programs use native Mojo and the public Mojj verbs as oracles. Each candidate produces an owned output. The producer types and schedules were selected by hand.

Recorded on Apple M4, macOS 27.2.1, Mojo 1.1.0 (8189361e), on the local checkout of main at b4eac7b with the array pilot present. Floating-point contraction was disabled. All figures are median microseconds per call across seven timing blocks. Checks run outside the timed regions.

The follow-up implementation now selects eligible regions automatically through
native Expr and installed Python prepare. See the [held-out Expr benchmark](automatic/README.md),
[axis oracle](axis/README.md), and [installed row-reduction benchmark](prepared/README.md).
The [window product comparison](../convolution/fused/README.md) exercises the
public convolution and correlation expressions. A separate
[storage experiment](storage/README.md) compares recomputation, rolling storage
and a full buffer for adjacent differences. The [scientific word measurements](scientific/README.md)
exercise that choice through compiled expressions. [Broadcast arithmetic measurements](dyads/README.md)
cover scalar-bound arithmetic in a vector pipeline. [Borrowed-input measurements](prepared-borrow/README.md) compare direct matrix reads with owned input snapshots in the same prepared axis kernel.

## Reuse across compositions

| Length | Native diff(add) | Producer diff(add) | Generic convolution Expr | Producer convolution, width 5 |
| ---: | ---: | ---: | ---: | ---: |
| 32 | 0.38 | 0.10 | 21.30 | 0.25 |
| 1,024 | 2.85 | 0.96 | 659.20 | 6.35 |
| 8,192 | 20.57 | 6.96 | 5,238.60 | 49.30 |

The convolution pulls signal and reversed-weight elements by index and feeds their products to Mojj’s right fold, starting with the last product. First difference asks its child for elements at two adjacent indices. Both use the same output loop. The probe also checked add(diff) against eager native operations. An independent held-out double difference reused the same difference operation twice and matched the native result on eight fixtures, including shape, dtype and stored bits.

In a separate paired run at length 1,024 and width five, the same producer took **6.216 µs** and a handwritten Mojo loop with the same ownership, fold and seed took **6.202 µs**. Both were checked against the original expression before timing. This comparison is specific to one small direct convolution. The data do not establish parity with tuned SIMD or vendor libraries. [Producer and baselines](composition/probe.mojo) · [Composition samples](composition/samples.csv) · [Direct comparison](composition/direct.csv) · [Held-out test](composition/holdout.mojo)

## When an intermediate pays for itself

Each output window consumes values from either a square or a sine transformation. Inline evaluation recomputes the transformed value for each tap. The tiled schedule stores up to 64 output positions plus their halo. The full-storage schedule transforms the signal once. All use the same right fold. At signal length 8,192 the fastest choice changed with both the producer and its reuse.

| Producer | Window | Inline | Tiled | Full storage |
| --- | ---: | ---: | ---: | ---: |
| Square | 1 | 12.6 | 19.8 | 19.6 |
| Square | 7 | 76.0 | 83.9 | 82.8 |
| Square | 31 | 329.4 | 339.1 | 337.1 |
| Sine | 1 | 32.9 | 46.4 | 44.0 |
| Sine | 7 | 178.8 | 110.4 | 105.9 |
| Sine | 31 | 848.4 | 384.4 | 365.6 |

For width 31 the tiled buffer requests room for 94 Float64s (752 bytes), compared with 8,192 (64 KiB) for the full intermediate. These sizes exclude the result and allocator overhead. Peak memory and hardware counters were unmeasured. The oracle compares all output bits at length 137 for each producer, window and schedule. Timed runs vary the first input and check the accumulated sink for all three schedules in each block. The harness rotates timing order. [Schedule implementation](reuse/trial.mojo) · [Reuse samples](reuse/samples.csv)

## Semantic checks

The guard program runs the original verb and an unsafe rewrite on each fixture. Telescoping a sum of differences changed 2 to 1. Left-folding an eight-element NumPy-style sum changed 0 to 1. A zero-seeded one-tap convolution lost a negative zero. Interleaving checked integer square and right-fold addition reported the addition overflow ahead of the square overflow. A planner needs enough information to preserve each of these observations. [Counterexamples](semantic_guards.mojo)

## Reproduce from the repository root

The two Python drivers rebuild their Mojo executable and replace their respective samples.csv. Run the timing drivers one at a time.

```sh
python3 tests/perf/fusion-research/composition/run.py
pixi run mojo run --fp-mode contract=off -I src tests/perf/fusion-research/composition/holdout.mojo
pixi run mojo run --fp-mode contract=off -I src tests/perf/fusion-research/composition/direct.mojo
pixi run mojo run --fp-mode contract=off -I src tests/perf/fusion-research/semantic_guards.mojo
python3 tests/perf/fusion-research/reuse/run.py
```

The direct program prints CSV on stdout. The composition benchmark uses alternating order across fresh processes per timing block. The direct comparison alternates within one process. Small timings depend on clock resolution. These probes do not exercise automatic lowering, the installed Python entry point, multidimensional strides, or another CPU.

The compiled whole-array sum and mean of absolute values share the pairwise reduction kernel. Paired timings include finite inputs and three NaN-payload distributions. [Mapped reduction measurements](map-reduce/README.md)
