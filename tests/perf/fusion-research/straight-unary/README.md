# Straight Float64 vector maps

The public expression `numpy_cos of (numpy_absolute of numpy_sin)` previously took longer than its three eager maps on 32,768 atoms. This trial isolated two possible costs by changing the indexing and splitting the loop independently. The clearest gain came from removing checks that the loop bounds already establish. The production evaluator applies that change to straight vector regions. It reads one input, applies the existing scalar stages in order, and writes one result at the same index. Source and destination each have exactly the loop length. Bound arithmetic keeps its existing Float64 rounding fence.

## Generated code

On Apple M4, Mojo 1.1.0 generated two unsigned bounds branches and eight stores setting up bounds diagnostics inside the old pull loop. The eager unary maps already used pointers. Both schedules called scalar libm for sine and cosine. The pointer control emitted this loop for the original phrase.

```asm
LBB9_5:
ldr    d0, [x23], #8
bl     _sin
bl     _cos
str    d0, [x25], #8
subs   x24, x24, #1
b.ne   LBB9_5
```

Registers and label names vary with compilation. LLVM omitted the absolute value before cosine in both single-pass implementations. The eager and split schedules store the intermediate and retain its absolute value. The cheaper absolute–square-root–absolute chain exposes the indexing cost more directly because its scalar loop uses floating-point instructions without external calls.

## Measurements

Each paired block runs six schedules. Schedule 0 calls the three native public word implementations separately. Schedule 1 calls the public parsed expression. Schedule 2 runs the original checked pull loop. Schedules 3 and 4 use one output buffer for two genuine passes, first over the entire vector or in tiles of 64 respectively. Both apply the first two kernels before revisiting the buffer for the third. Schedule 5 uses pointers in one pass. The public expression and checked pull share the original loop during discovery. The public expression uses the pointer lowering during the subsequent holdout. The final driver freezes the checked implementation for reproduction. [Trial](trial.mojo)

The trial tests lengths 129, 4,096, 32,768 and 65,539. Each 12-block cycle puts every schedule twice in every position and reverses alternate orders. Every measurement warms its path, mutates an input, consumes an output and records wall time and process CPU ticks. All six checksums match in every block. Outside the timer the driver compares shape, dtype and every output bit with eager evaluation, including signed zeros, distinct quiet NaN signs and payloads, a signaling NaN, infinities, subnormals and invalid operation domains. The production tests additionally cover scalar-bound arithmetic, an FMA counterexample, malformed data and fallback evaluation under both compiler modes.

Discovery used six seed/domain pairs, totaling 1,200 paired blocks. Domains 0 and 1 cover moderate and small finite inputs. Domain 2 exercises large trigonometric arguments and skips the exponential chain. Domain 3 replays the scientific trial's input distribution and adds the cheap square-root chain. The whole-vector split beat checked pull in 21/24 seed-by-length CPU medians for sin–absolute–cos, 24/24 for cos–absolute–sin and 20/20 for expm1–absolute–log1p. It won only 8/24 for sin–absolute–sqrt. The discovery result supports keeping split schedules experimental. [Discovery samples](discovery.csv.gz)

The integrated holdout used fresh seeds 23 and 71 on the original distribution and seed 37 on small inputs, totaling 672 paired blocks. Each table entry is the median of seed-by-length median CPU-time ratios with its minimum and maximum in parentheses. Ratios above one favor the integrated public expression. [Holdout samples](holdout.csv.gz)

| Kernels in execution order | Checked pull / public | Eager / public |
| --- | ---: | ---: |
| absolute, sqrt, absolute | 2.87 (2.35–3.33) | 2.24 (2.05–2.94) |
| sin, absolute, cos | 1.03 (0.98–1.14) | 1.06 (0.90–1.32) |
| cos, absolute, sin | 1.05 (0.98–1.14) | 1.05 (0.91–1.24) |
| expm1, absolute, log1p | 1.03 (0.93–1.20) | 1.04 (0.90–1.33) |
| sin, absolute, sqrt | 1.12 (0.96–1.40) | 1.33 (1.10–1.75) |

The original sin–absolute–cos case at 32,768 atoms measured 1.03× and 1.04× eager/public CPU time on the two original-distribution holdout seeds. Checked/public in the same blocks was 1.03× and 1.05×. These comparisons put both paths near eager parity in this binary. They cannot attribute the earlier 0.82× result entirely to the bounds checks. The cheap chain gained at every tested length under both clocks, with 2.34–3.34× checked/public wall time. This is the strongest evidence for the lowering.

Measurements used Mojo 1.1.0 (8189361e), contraction disabled, Apple M4 and macOS 27.2.1. Concurrent builds and VMs competed for CPU. Integrated timing used a source snapshot with temporary empty constructors in a concurrently edited reduction module. None of the timed paths calls that module. The semantic suite also ran against the shared checkout. Different compilers, libm implementations, machines and workloads can change these ratios.

## Reproduction

Run these commands from the repository root.

```sh
pixi run test-scientific-fusion
trial=tests/perf/fusion-research/straight-unary
pixi run mojo build --fp-mode contract=off -I src "$trial/trial.mojo" -o /tmp/mojj-straight
/tmp/mojj-straight
/tmp/mojj-straight 23 3 > /tmp/mojj-straight-23.csv
pixi run mojo build --fp-mode contract=off --emit asm -I src "$trial/trial.mojo" -o /tmp/mojj-straight.s
python3 "$trial/summarize.py" "$trial/holdout.csv.gz"
python3 "$trial/summarize.py" "$trial/holdout.csv.gz" --wall
```
