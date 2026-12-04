# Two programs made of words

```mojj
neighbors =: behead plus curtail
area =: sum of halve of neighbors

steps =: behead minus curtail
journey =: sum of abs of steps
```

Both programs use existing words. The author supplies four definitions in Mojj and no Mojo code. On samples `1 4 9`, the neighboring sums are 5 and 13. Halving each and adding gives an area of 9 at unit spacing.

A fresh AI reader received the two lines defining `journey` and the samples `1 4 2 6`. It inferred that `behead` and `curtail` act on the same input, read the steps as 3, −2 and 4, and predicted a total distance of 9. To get net change it wrote `journey =: sum of steps` and predicted 5. The Mojj REPL evaluated the original and edited definitions and returned 9 and 5. This tests one agent’s reading. Readability for people unfamiliar with J remains an open question. [Runnable examples](examples.mojj)

## What compiling the phrase buys

The two expanded phrases now share one rule. It walks the owned Float64 vector backward, reads each pair in the order *next, current*, applies the existing scalar verb and adds the term to the running sum. Starting with the last term preserves Mojj’s right fold, including the sign of a lone zero. A NaN result triggers the ordinary evaluation so its choice of payload survives. Vectors with fewer than two samples and other ranks or dtypes take the ordinary path.

These are elapsed-time ratios for the compiled expression divided by a hand-written Mojo loop doing the same arithmetic. A ratio of 1 means equal time. The baseline column uses the default floating-point mode at commit `80358c0`. The final column spans two runs in each of the default and `contract=off` modes on one Apple M4 with Mojo 1.1.0.

| Program | Values | Baseline ratio | Final median ratio range |
| --- | ---: | ---: | ---: |
| Area | 32 | 151.39 | 0.516–0.527 |
| Area | 8,192 | 71.93 | 0.929–0.933 |
| Total variation | 32 | 4.80 | 0.582–0.586 |
| Total variation | 8,192 | 2.41 | 1.033–1.070 |

We set the large-vector threshold before measuring. The upper bound of each paired 95% bootstrap interval had to fall below 1.10. Both phrases passed in all four runs. The largest upper bound for total variation was 1.079. Taking the median for each method separately in the first default-mode run, area took 5.25 µs versus 5.61 µs for the loop, and total variation took 5.82 µs versus 5.59 µs. The neighboring control, `sum of abs`, took 5.63 µs versus 5.59 µs. The reference loop uses indexed Mojo lists. A differently tuned loop or another host could change these ratios. [Raw measurements](results/)

At 65,536 values, the original area phrase requested 5,242,904 bytes across 63 Mojo allocations. Total variation requested 524,280 bytes in one allocation. The optimized phrases requested zero bytes through the intercepted allocator in three warmed repetitions at lengths 16 and 65,536 in each mode. The input was already built. These counts cover the calculation itself.

## Reproduce the comparison

From the repository root, run the named definitions in the prompt, build the timing binary and check its outputs before timing. An invocation with no arguments compares 1,888 Float64 vectors per phrase against both the materializing evaluator and the direct loop, including exact result bits for signed zeros, infinities and distinct NaN payloads.

```sh
trial=tests/perf/phrase-extensibility
out=build/phrase-extensibility
mkdir -p "$out"
pixi run --locked mojj < "$trial/examples.mojj"
pixi run --locked mojo build -I src "$trial/trial.mojo" -o "$out/default"
"$out/default"
python3 "$trial/measure.py" "$out/default" "$out/default.csv" --seed 493772
```

Repeat with seed 773294 and a different output file. To check both modes, build again with `--fp-mode contract=off`. For the package replay, run `pixi run --locked package` and use `-I build` in place of `-I src`. Source and package replays passed in both modes. Timings use the expanded, compiled `Expr` with one repeating finite data pattern. Prompt startup, name expansion and compilation are outside the timed loop. The separate 11-line prompt session took 46.83 seconds end to end on its first run.

Each of the 12 paired blocks runs in a fresh process. The driver shuffles all six orders of the three methods twice, calibrates each method separately, varies the first input and checks the three accumulated results agree. It computes the median of the within-block ratios and a percentile interval from 10,000 bootstrap resamples. To recompute a saved summary, run `python3 "$trial/measure.py" "$out/default" "$trial/results/final-default-1.csv" --summarize`.

The allocation counter interposes the Mojo runtime on macOS. Its CSV uses phrase 0 for area, 1 for total variation, method 0 for the expression and 2 for the hand loop.

```sh
runtime="$PWD/.pixi/envs/default/lib"
cc -O2 -dynamiclib tests/perf/fusion-research/prepared-borrow/count_mojo_allocs.c \
  -L "$runtime" -lKGENCompilerRTShared -Wl,-rpath,"$runtime" -o "$out/count.dylib"
pixi run --locked mojo build -I src -Xlinker "$PWD/$out/count.dylib" \
  "$trial/allocations.mojo" -o "$out/allocations"
DYLD_INSERT_LIBRARIES="$PWD/$out/count.dylib" "$out/allocations"
```

The [seeded watershed study](../watershed/README.md) tries a program that must choose which pixel to visit next and remember which neighbors it has already claimed.
