# Retained-axis caller trial

A2 at `project-planning@9d6b4c2:plans/work-packages.md` leaves phrase
keepdims undecided. This experiment uses existing authored words only, on
Float64 recording matrices whose rows are recordings and columns are samples.
All trial code and evidence live in this directory.

```text
rowTotals is stitch of numpy.sum axis _1
columnTotals is laminate of numpy.sum axis 0
rowMean is stitch of (numpy.sum axis _1 divide (tail of shape))
centerRows is right numpy.subtract rowMean
```

Read `rowMean` as “sum each row, divide by the sample count, make a column.”
`centerRows` subtracts that column from the original recordings using NumPy
broadcasting. If totals are not needed separately, the shipped mean word is
shorter:

```text
centerMean is right numpy.subtract (stitch of numpy.mean axis _1)
```

For rows `[1, 2, 3]` and `[10, 14, 18]`, the kept means are `[[2], [14]]`
and both consumers produce `[[-1, 0, 1], [-4, 0, 4]]` with shape `[2, 3]`.

The reusable definitions are in [phrases.mojj](phrases.mojj). Their equivalent
native expressions and typed `jj.numpy_sum(..., keepdims=True)` controls are
in [trial.mojo](trial.mojo). Native names such as `jj.numpy_sum` and
`jj.numpy_mean` are unchanged. Scientific phrases use their dotted spellings.

## Findings and measured authoring cost

For this rank-2 caller, existing composition provides the required shape and
numerical behavior. `stitch` turns last-axis totals `[R]` into `[R, 1]`;
`laminate` turns first-axis totals `[C]` into `[1, C]`. These are matrix
idioms, not rank-independent keepdims words.

Row centering itself already works without keeping the axis:

```text
centerPrefix is minus (numpy.sum axis _1 divide (tail of shape))
```

Ordinary `minus` agrees on matching **leading** axes, so `[R, C] minus [R]`
subtracts each recording's mean from its samples. `numpy.subtract` agrees
on **trailing** axes. Its row consumer requires `[R, 1]` for the tested
non-square matrices: an unkept `[R]` errors on a 2-by-3 matrix, silently
subtracts along the wrong axis on a 2-by-2 matrix, and expands a 3-by-1
matrix to 3-by-3. A single recording happens to work without retention.
For the axis-0 column consumer, `[C]` already broadcasts correctly; `[1, C]`
is needed only when the result's shape is part of the caller's contract.
Conversely, giving a kept `[R, 1]` to ordinary `minus` fails unless the
column extent is already one. Empty cases can conceal these differences
because their results contain no values.

Across the 14 matrix cases, the unkept NumPy row consumer gives nine shape
errors, two silent wrong results, and three correct results (one recording,
one cell, and empty 0-by-0). In the square trap it returns
`[[-1, -9], [8, 2]]` instead of `[[-1, 1], [-2, 2]]`, despite keeping shape
`[2, 2]`. The singleton-sample trap returns a 3-by-3 difference matrix instead
of a 3-by-1 zero column.

The fixed interior-axis rank-3 control also works with existing words:

```text
(0 1 0 plus (1 0 1 times shape)) reshape (ravel of numpy.sum axis 1)
```

It builds the retained shape `[D0, 1, D2]` and reconstructs the sum noun.
`ravel` matters: Mojj's dyadic reshape retains the trailing item axes of
its right argument; omitting `ravel` would produce `[D0, 1, D2, D2]` here.
Neither `stitch` nor `laminate` is a general replacement: the scalar/vector
boundary checks and rank-3 controls expose the difference. This control
hardcodes rank and axis; no arbitrary-rank authored abstraction was tested.

| Authored source | ASCII bytes | Whitespace chunks | Added over unkept sum |
| --- | ---: | ---: | --- |
| `numpy.sum axis _1` | 17 | 3 | — |
| `stitch of numpy.sum axis _1` | 27 | 5 | 10 bytes, 2 chunks |
| `numpy.sum axis 0` | 16 | 3 | — |
| `laminate of numpy.sum axis 0` | 28 | 5 | 12 bytes, 2 chunks |
| Rank-3 interior phrase above | 68 | 15 | 52 bytes, 12 chunks |

These counts measure spelling, not parser/LLM tokens or reader comprehension.
The reduction-derived row-mean expression is 52 bytes; the complete existing
mean-based centering expression is 51 bytes. The prefix sum/divide consumer
is 48 bytes. Bindings let consumers use the short names shown above.

The observed gap is small for these two matrix reductions, larger for the
fixed interior-axis reconstruction, and partly diagnostic: shape errors do
not explain prefix versus trailing agreement or suggest adding a singleton
axis. Square/singleton misalignment can produce a valid result with no error.
Unsupported `keepdims` phrase text gets a parse diagnostic, not a retained-axis
explanation. Exact diagnostics are retained in `result.json`.

This bounded caller does not justify a new syntax proposal. Confidence is
high for the tested rank-2 phrases and fixed rank-3 control; repeated callers
requiring other ranks or dynamic axes, or a different supported distribution's
behavior, could change the conclusion about the remaining authoring gap.
A2's general phrase-syntax decision remains open.

## Scope and independent expectations

[check.py](check.py) generates input bit patterns and drives native Mojo plus
the actual `bin/mojj` CLI, including importing the authored module. It checks:

- 14 matrix cases: non-square orientations, square alignment trap, singleton
  row/column/both, zero rows/columns/both, signed zero, cancellation at widths
  8 and 257, a 257-row strided sum, and near-unit rounding.
- Four rank-3 interior-axis cases, including singleton and empty axes, to
  distinguish a matrix idiom from a general keepdims operation.
- Scalar/vector boundaries, positive and negative axis equivalents, invalid
  axes, input immutability, and actual CLI diagnostics.
- Native dtype, rank, extents, and every finite output bit against NumPy **2.5.5**.
  Native phrases also compare with typed kept reductions and consumers.
  Empty means compare NaN classification; NaN payload/sign are not promised.
- An independent `Fraction.from_float` row oracle: exact real sums, means,
  and centered values from the binary64 inputs. For rounding cases it checks
  a conservative `gamma_n * sum(abs(x))` addition error envelope, plus one
  division/subtraction rounding allowance. This is an accuracy bound, not
  an assertion that a floating reduction equals the exact real sum.

The native tests use `--fp-mode contract=off`. The CLI uses its normal REPL
execution mode. No timings, speedups, allocation, or optimization claims are
part of this trial.

Reduction grouping is observable. For the width-257 cancellation fixture,
direct row totals are `[130, 118]`; summing an owned transpose gives
`[148, 144]`. The independent exact totals are `[117.5, 111.625]`. The direct
kept phrases preserve the typed reducer and NumPy's bits, including their
rounding error; transposing to reuse another reduction axis changes that
behavior. Exact-oracle errors and the conservative bounds are checked for
every matrix row, not just this witness.

CLI scope is three representative matrix inputs: non-square, zero samples,
and width-8 cancellation. Compound
checks require both the expected shape and value, rather than comparing bits.
All authored module words
are exercised on the non-square input; retained totals and their consumer
are exercised on the other two. The full 18-case sweep is native. An initial
85-check CLI batch exceeded a 300-second execution limit; this scoped batch
avoids duplicating the full native sweep. The timeout does not establish a
semantic or performance defect.

The final runner **passed** at revision
`4180c49f61a86eafe3a6173257f25fdcbbca7bb6`, using Mojo 1.1.0
`8189361e`, Python 3.13.11, and NumPy 2.5.5. Its 18 shaped cases plus
scalar/vector boundaries produced 124 native result records and 32 expected
shape errors. All 11 CLI assertions and four expected diagnostics passed.
The native run exited 0; the CLI deliberately exited 1; the runner exited 0.
Source hashes, case identities, output counts, retained links, and scratch
removal were reconciled after the run.

This is scoped verification: `pixi run test`, `pixi run demo`, and
`pixi run package-smoke` were skipped because the trial changes no core code.
Other dtypes/platforms, arbitrary-rank or dynamic-axis authored words,
nonempty NaN/infinity inputs, installed-release parity, timing, and reader
comprehension were not verified. The six retained files are this README,
`phrases.mojj`, `trial.mojo`, `check.py`, `result.json`, and `verification.log`.
Generated callers, the dispatcher, abandoned probes, and duplicate logs were
removed. No dependency or environment was installed; no existing file,
remote, commit, or push was changed.

## Reproduce without installing dependencies

Use an existing Python with NumPy 2.5.5 and the pinned Mojo 1.1.0:

```sh
PYTHONDONTWRITEBYTECODE=1 /path/to/existing/numpy-2.5.5/bin/python \
  tests/trials/keepdims-phrase/check.py \
  --mojo /path/to/existing/pixi/envs/default/bin/mojo
```

The runner sets process-local `MODULAR_HOME` and `PATH` for that existing
conda toolchain. It creates no Pixi environment and installs nothing.
For `bin/mojj`, a scratch `pixi` dispatcher accepts only `run mojo repl` and
executes that same real Mojo binary. The unmodified CLI keeps its working
directory at this checkout's `src`, imports this checkout's Mojj, and runs
the generated caller normally. This dispatch avoids implicit environment
installation in a fresh worktree; it does not substitute evaluation results.

Generated Mojo fixtures, the CLI caller, and the dispatcher use a
`TemporaryDirectory` below this directory and are removed on success or
failure. [verification.log](verification.log) retains subprocess commands,
output, and exit codes; [result.json](result.json) records versions, source
revision, hashes of the trial sources, counts, diagnostics, and numerical
witnesses. The CLI deliberately exits 1 for four expected diagnostics after
its successful value/shape checks; the runner itself exits 0 on success.

## Shipped material consulted

- [Syntax: prefix agreement, qualified pilot, axes, and reduction grouping](../../../docs/SYNTAX.md),
  especially lines 192–194, 213–241 and 330–336.
- [Python array-sentence API and trailing broadcasting](../../../python/README.md),
  especially the array preparation and reduction sections.
- [Reducer fixture generator](../../numpy/reductions/generate.py),
  [offline replay](../../numpy/reductions/replay.mojo), and
  [shape/bit checks](../../numpy/reductions/check_reduction.mojo): scalar,
  empty-interior, signed-axis, invalid-axis, singleton, and rounding fixtures.
- [Axis registry tests](../../test_axis_registry.mojo),
  [primitive-basis authored axis composition](../primitive-basis/moveaxis-single.mojj),
  [native sum grouping](../../../src/mojj/_pairwise_sum.mojo), and
  [reshape's retained item axes](../../../src/mojj/arrays.mojo).

The retained run used the two-name pilot at the revision in `result.json`.
Its hashes describe the original sources. The examples and replay now use
the full dotted vocabulary. Paths in the retained log are checkout-relative.
