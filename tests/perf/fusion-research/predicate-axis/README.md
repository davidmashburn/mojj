# Signed-axis reductions of NumPy classifiers

`numpy_any axis _1 of numpy_isnan` scans each contiguous lane directly and stops at its first NaN. The same evaluator handles the other three total classifiers and the `numpy_all` and `numpy_count_nonzero` consumers. A lane is contiguous when every trailing extent is one, including when the selected axis is last. Float64 classifiers and Int64 sign tests use the existing scalar truth-reduction loop. Each Bool classification and each remaining Int64 classification is constant for its dtype. These cases fill the output from the selected extent, on any axis.

A strided, data-dependent classifier uses the two original verbs. An invalid shape, storage or dtype still raises the producer's error before an axis error. The compiler recognizes only the four named total predicates in a direct monadic composition. For example, `numpy_any axis _1 of square` still reports a late integer overflow.

## Results

On an Apple M4, a compiled signed-axis expression and the two separately evaluated public words produced 6,480 identical results and errors per compiler mode against NumPy 2.5.5. The oracle reads IEEE bit fields independently, computes answers for individual lanes, and checks the complete result dtype, shape and values. Across all axes, 12,132 cases also compared materialization, direct reduction, 64-column tiles, full-stride streaming, constant fills and the guarded candidate. The cases include rank zero through rank 64, positive and negative axes, empty lanes and exceptional bit patterns.

Each compiler mode also passed 256 exact producer-first or result-width diagnostics and 14,112 floating-point status checks. Signaling NaNs, followed by ordinary or empty inputs, preserved a preexisting clear or raised `FE_INVALID`. A separate fixture covers dyadic valence and fallible producers.

| Public M4 comparison | Range of median separate/composed time ratios |
| --- | ---: |
| Contiguous full scan or count across six geometries | 1.25–2.18 |
| First decision in each contiguous lane | 1.58–4,213 |
| Constant classifications across all ten geometries | 1.87–16,438 |
| Strided, data-dependent fallback | 0.81–1.10 |

The public measurements cover two seeds, both default and contraction-off builds, and six rotating blocks per case. Trials varied one source atom while preserving its classification, checked full outputs outside the timed loop and consumed a rotating result position inside it. The inputs contained 7 to 4,193,280 atoms, using a separate calibration for each alternative. On 4,689-element inputs, five guarded compositions saved three aligned allocations totaling 4,737 bytes. All three strided fallback cases matched the control's allocations exactly. [Measurements](samples.csv.gz) and [allocation counts](allocations.csv).

Unconditional strided access regressed on a `1 × 4096 × 1024` input. Across full-scan cases it took 2.56–2.86 times the eager time because it repeatedly stepped across the large Float64 or Int64 source. Access to a materialized Bool mask steps across smaller elements. First-row matches on that same input were much faster with direct access. Neither a 64-column tile nor a complete row traversal with per-output accumulators won consistently. On seven strided geometries the full-stride accumulator reached 0.45–0.79 of the eager rate on mixed match positions. These variants remain available in the research driver. The production guard uses layout and dtype, with no cache-size or hardware threshold.

## Reproduction

From the repository root, set `NUMPY_PYTHON` to the Python interpreter with NumPy 2.5.5. The shell snippets use Bash or Zsh.

```bash
d=tests/perf/fusion-research/predicate-axis
work="$(mktemp -d)"
for mode in default strict; do
    flags=()
    if [[ $mode == strict ]]; then flags=(--fp-mode contract=off); fi
    for program in replay errors timing; do
        pixi run mojo build "${flags[@]}" -I src "$d/$program.mojo" -o "$work/$program-$mode"
    done
    "$work/errors-$mode"
done
"$NUMPY_PYTHON" "$d/oracle.py" "$work/replay-default" "$work/replay-strict"
python3 "$d/samples.py" "$d/samples.csv.gz"
for mode in default strict; do
    for seed in 47 691; do
        "$work/timing-$mode" "$seed" public > "$work/public-$mode-$seed.csv"
    done
done
python3 "$d/samples.py" "$work/public.csv.gz" "$work"/public-*.csv
```

The driver also accepts `small`, `large`, `holdout` and `stream`. The first studies compared typed candidates before public integration. The `public` suite measures the final expression evaluator.

The macOS allocation and floating-point probes use the existing shared interposers.

```bash
base="$d/../predicate-reduce"
runtime="$PWD/.pixi/envs/default/lib"
cc -O2 -dynamiclib "$d/../prepared-borrow/count_mojo_allocs.c" \
    -L "$runtime" -lKGENCompilerRTShared -Wl,-rpath,"$runtime" -o "$work/count.dylib"
pixi run mojo build -I src -Xlinker "$work/count.dylib" "$d/allocations.mojo" -o "$work/allocations"
DYLD_INSERT_LIBRARIES="$work/count.dylib" "$work/allocations"
cc -O2 -dynamiclib "$base/fenv_probe.c" -o "$work/fenv.dylib"
for mode in default strict; do
    flags=()
    if [[ $mode == strict ]]; then flags=(--fp-mode contract=off); fi
    pixi run mojo build "${flags[@]}" -I src -Xlinker "$work/fenv.dylib" "$d/fenv.mojo" -o "$work/fenv-$mode"
    "$work/fenv-$mode"
done
```
