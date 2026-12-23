# Memory while compiling and running complete expression tests

Six complete programs used less peak resident memory in both passes after
the truth-reduction recognizer changed. The paired reductions ranged from
62.6% to 81.5%. This measures the whole command on one shared machine.
It does not isolate compiler allocations or establish a time saving.

The caller still decides at compile time whether to fuse a classifier
and a reduction. In `e8495f5` it specializes the recognizer on the whole
syntax tree and the node index. In `4c67cbd` it passes both as ordinary
arguments and searches the reduction registry with a compile-time loop.
This comparison measures both edits together.

## Observations

Peak resident set in decimal GB, rounded to three decimals. The
[raw readings](m4.csv) include bytes and process times. Pass 1 ran the
old library and then the new one in the order below. Pass 2 reversed
both the library order and the program order.

| Program under tests | Old 1 | New 1 | Old 2 | New 2 |
| --- | ---: | ---: | ---: | ---: |
| test_array_grad | 4.056 | 1.280 | 3.855 | 1.265 |
| numpy/predicate_reductions/replay | 6.579 | 1.524 | 5.516 | 1.601 |
| test_strings | 7.375 | 2.398 | 6.884 | 2.357 |
| test_array_grad_rule | 7.083 | 2.197 | 7.105 | 2.657 |
| numpy/predicates/replay | 9.140 | 1.695 | 5.514 | 1.798 |
| numpy/reductions/replay | 9.800 | 2.305 | 5.883 | 2.160 |

All 24 invocations succeeded on an Apple M4 with 32 GiB RAM, macOS
27.2.1 and Mojo 1.1.0. Other builds were active. The first pass used
local precompiled packages with the indicated source trees. The second
used fresh Git archives. Neither pass includes package precompilation
in the timed command. Test sources match the baseline except for the
call syntax needed to use the new helper. The four additional negative
assertions in the final revision ran separately from the measurement.

## Repeat one observation

From a checkout with the pinned environment, set `revision` to either
short hash in the CSV. Set `program` to a CSV path. Use a new directory
per revision and reuse its precompiled package for all six programs.

```sh
dir=$(mktemp -d)
git archive "$revision" src tests | tar -xf - -C "$dir"
if [ "$revision" = 4c67cbd ]; then
  git show e8495f5:tests/test_axis_registry.mojo |
    sed 's/_composed_truth_kind\[ast, ast.root\]()/_composed_truth_kind(ast, ast.root)/' \
    > "$dir/tests/test_axis_registry.mojo"
fi
mkdir "$dir/build"
pixi run --locked mojo precompile "$dir/src/mojj" -o "$dir/build/mojj.mojoc"
/usr/bin/time -l pixi run --locked mojo run --fp-mode contract=off \
  -I "$dir/build" -I "$dir/tests/numpy" "$dir/$program"
```

Record the macOS `maximum resident set size` field. Linux uses different
reporting units. A hosted runner needs its own measurements.
