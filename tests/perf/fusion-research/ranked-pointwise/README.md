# Whole-result pointwise expressions on owned arrays

A straight region contains shape-preserving unary words and arithmetic bound to a scalar literal. Every output atom depends on the input atom at the same offset. The existing stage list and scalar lowering can therefore serve a scalar directly or traverse the flat storage of any validated Float64 array. A ranked result copies its dimensions once. Differences still use the vector eligibility check. Malformed inputs return to the normal evaluator so the first eager word determines their behavior.

## Verification

The replay compares each public expression with the independently materialized leaf words from the same parsed stage list. It checks dtype, dimensions, atom count, every Float64 bit and exact error text. It covers scalars, ranks 1 through 65, empty axes, huge empty shapes, malformed storage, infinities, signed zeros, signed quiet and signaling NaNs, overflow and a multiply/subtract contraction counterexample. It also checks explicit eager answers for ranked differences and an unsupported sum of sine. The full ranked replay passed on macOS arm64 and Linux x86_64 in default and contraction-disabled modes. A separate regression exercises signs and payloads through both operand positions for scalar-bound arithmetic identities. [Ranked replay](replay.mojo) · [Bound identity replay](bound_identities.mojo)

## M4 measurements

On Apple M4, macOS 27.2.1, Mojo 1.1.0, the experiment timed public Expr, separately materialized words, and an independently written scalar loop returning the same noun shape. Each of the 1,008 paired blocks checked identical outputs. Six counterbalanced orders covered every phrase, shape, seed and compiler mode. Input construction, compilation and the full-output comparisons ran outside the timer. The timed loop updated one input atom and consumed output bits. Other integration checks could use the machine during measurement. [Trial](trial.mojo) · [Raw samples](holdout.csv.gz)

The ranges below span the six seed-by-mode median wall-time ratios at each shape, pooled across the shapes listed. A ratio above one means the public expression used less time. The 595-atom input had rank 3. Inputs between 32,640 and 64,923 atoms had ranks 2, 4 and 64.

| Kernels in execution order | Eager/public, scalar | Eager/public, 595–64,923 atoms |
| --- | ---: | ---: |
| Multiply by 10, subtract 1 | 3.81–4.31 | 7.65–10.83 |
| Absolute, square root, absolute | 3.63–3.75 | 2.06–2.76 |
| Sine, absolute, cosine | 2.41–2.49 | 1.12–1.42 |
| Add 0.25, logistic sigmoid | 2.44–2.52 | 1.09–1.98 |

All 168 seed-by-mode-by-shape medians favored the public expression over eager evaluation. The smallest speedup was 1.09× for the logistic sigmoid chain on a rank-64 array. For the three large shapes, public/direct-loop time was 0.99–1.01× for the affine and square-root chains. The direct loop assumes a valid Float64 receiver. The public scalar path cost 1.33–1.68× direct-loop time across all four phrases.

At shape (128, 256), public evaluation requested two aligned allocations for 262,160 bytes, the result storage and dimensions. At a 64-axis shape with the same atom count it requested two for 262,656 bytes. Every tested direct loop requested the same counts and bytes. At those two shapes the eager expressions requested 8–20 allocations depending on the phrase and rank. Scalars requested zero allocations across the three schedules. These counts cover the evaluating thread's Mojo runtime allocator. [Allocation driver](allocations.mojo) · [Allocation results](allocations.csv)

## Reproduction

Run from the repository root.

```sh
bench=tests/perf/fusion-research/ranked-pointwise
work=$(mktemp -d)
pixi run mojo run -I src "$bench/bound_identities.mojo"
pixi run mojo run --fp-mode contract=off -I src "$bench/bound_identities.mojo"
pixi run mojo run -I src "$bench/replay.mojo"
pixi run mojo run --fp-mode contract=off -I src "$bench/replay.mojo"
pixi run mojo build -I src "$bench/trial.mojo" -o "$work/default"
pixi run mojo build --fp-mode contract=off -I src "$bench/trial.mojo" -o "$work/strict"
python3 "$bench/holdout.py" "$bench/holdout.csv.gz"
python3 "$bench/holdout.py" "$work/rerun.csv.gz" "$work/default" "$work/strict"
```

On macOS, the allocation experiment uses the existing aligned-allocation interposer.

```sh
runtime="$PWD/.pixi/envs/default/lib"
cc -O2 -dynamiclib "$bench/../prepared-borrow/count_mojo_allocs.c" \
    -L "$runtime" -lKGENCompilerRTShared -Wl,-rpath,"$runtime" -o "$work/count.dylib"
pixi run mojo build -I src -Xlinker "$work/count.dylib" "$bench/allocations.mojo" -o "$work/allocations"
DYLD_INSERT_LIBRARIES="$work/count.dylib" "$work/allocations"
```
