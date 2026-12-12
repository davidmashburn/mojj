# Dynamic-axis sensor centering

Bounded follow-up to [keepdims-phrase](../keepdims-phrase/README.md) for A2 in
`origin/project-planning:plans/work-packages.md`. Each recording supplies an
owned Float64 tensor and a signed integer axis. The caller needs the mean with
that axis retained at length one, followed by **trailing-axis** subtraction.
This experiment adds no syntax, primitive, runtime, dependency, or task entry.

The recommended binding when the existing typed reducer's bits matter is:

```mojo
var means = jj.numpy_mean(y, recording_axis, keepdims=True)
var centered = jj.numpy_subtract(y, means)
```

This takes the runtime axis directly, preserves the original reduction layout,
and delegates axis validation to the public API. `calibrate` in
[trial.mojo](trial.mojo) is the runnable binding.

## Existing authored words

[phrases.mojj](phrases.mojj) defines a reusable dyad: the left argument is the
recording's axis, and the right argument is its tensor.

```text
axes is iota of tally of shape of right
selected is left plus ((left less 0:) times (tally of shape of right))
keptShape is 1: plus ((selected unequal axes) times ((shape of right) minus 1:))
keptMean is keptShape reshape (ravel of numpy.mean axis _1 of transpose)
center is right numpy.subtract keptMean
```

```text
import phrases
source is 2 3 reshape 1.0 2.0 3.0 10.0 14.0 18.0
recordingAxis is _1
recordingAxis phrases.keptMean source
recordingAxis phrases.center source
```

Read this as: number the axes; normalize a negative selection once; replace
its extent with one; move that axis last and average; reshape the flattened
mean back to the retained shape; subtract it from the original tensor.
Dyadic ordinary `transpose` with a single axis moves that axis **last** while
preserving the other axes' order. It accepts a negative axis and rejects an
invalid axis; normalization uses one conditional rank addition, not modulo
that would silently wrap invalid positive or overly negative inputs.

The shape formula is `1 + notSelected * (dimensions - 1)`. It preserves zero
extents on every unselected axis. `maximum 1` would destroy those zeros.
Flattening the mean is necessary because Mojj's dyadic `reshape` otherwise
retains the trailing item axes of its right operand. The rank-3 control without
`ravel` produces `[2, 1, 4, 4]` instead of `[2, 1, 4]`.

This is the shortest readable reusable candidate found in this bounded search,
not a proof of minimality. The first shape construction explicitly added
`selected equal axes` to the masked original shape. Its centering expansion
was 313 ASCII bytes; the arithmetic rewrite above reduces it to **224**, with
five aliases. The compiled parser limit is 512 bytes. The result file records
each right-hand side's bytes, whitespace chunks, and expanded bytes; these
are spelling counts, not model tokens or comprehension measurements.
Once defined, the call is `recordingAxis phrases.center source`.

There are two different contracts here. The authored phrase expresses
arbitrary recording-axis centering with retained shape using existing words,
but its permutation can change the reduction order. It does **not** reproduce
the typed reducer's bits for all inputs. A direct scientific phrase still
requires a literal after `axis`: a bound axis noun is rejected, `numpy.mean`
has no dyadic form, and a `keepdims` suffix is unsupported. The actual CLI
diagnostics are captured. This establishes a limit of those entry points,
not an impossibility theorem for all compositions of public words.

## Numerical contract and independent checks

All inputs are binary64. For each finite lane, [check.py](check.py) constructs
the exact rational mean from `Fraction.from_float` values and exact integer
addition/division. It enumerates tensor coordinates independently; no Mojj or
NumPy result supplies that oracle.

- Small integer/signed-zero fixtures: retained mean shape, original centered
  shape, Float64 dtype, every mean bit, and every centered bit are checked.
  Exact sums make `float(exact_mean)` an independent rounded-mean oracle.
  Centering is IEEE subtraction of the input and that rounded mean, which can
  differ from rounding the exact real centered value just once.
- Cancellation/near-unit fixtures: both reduction paths must satisfy an
  explicit absolute error envelope about the exact real mean and center.
  With `u = 2^-53`, lane length `n`, and `gamma = n*u/(1-n*u)`, the mean bound is
  `B = gamma*sum(abs(x))/n + u*(abs(exact_mean) + gamma*sum(abs(x))/n)`.
  The center bound is `B + u*(abs(x - exact_mean) + B)`. All these checks use
  rational arithmetic. They assume finite intermediates and no underflow;
  the fixtures meet those conditions. This is not a universal relative
  tolerance or a promise for overflow/subnormal inputs.
- Every subtraction is also checked bit for bit against independent Python
  binary64 subtraction using the observed mean. This checks the trailing
  broadcast coordinate mapping separately from reduction accuracy.
- An empty lane has a NaN mean with the retained shape; NaN sign/payload are
  unspecified. Empty output arrays retain their exact extents. Native checks
  never use an all-close comparison to hide shape, dtype, or NaNs.
- The host binding preserves the typed mean/subtract contract exactly. The
  transposed authored path has the same mathematical goal and the bounded
  approximate contract above. Neither promises bitwise zero residual means.

The adversarial `[8, 2]`, axis-0 recording has lanes
`[1e16, 1, -1e16, 1, 3, -2, 0.125, 0]` and twice those values. Their exact real
means are `25/64 = 0.390625` and `25/32 = 0.78125`.
The direct strided mean is `[0.265625, 0.53125]`; moving axis 0 last makes
the lanes contiguous and yields `[0.140625, 0.28125]` through pairwise
reduction. At the last, zero-valued row the centered values therefore differ
by `[0.125, 0.25]`. This is an observed counterexample to bit-exact substitution,
not a reason to label either result the exact real mean. Both satisfy the
stated conservative absolute bound. The exact finite bits and all 16
centered values for each path are retained in `result.json`.

## Coverage and evidence

The bounded native sweep has **19 fixtures / 43 signed-axis cases** across
ranks 1–4: vector, non-square orientations, square alignment traps, singleton
axes, all-singleton matrix, empty vectors/matrices/interior axes, rank-3
interior reduction, rank-4 reduction, signed zeros, cancellation, and near-unit
rounding. Positive/negative equivalents are compared directly where paired.
Every successful path checks input immutability. Eight invalid cases cover
positive and negative out-of-range axes at ranks 1–3 and explicit axes 0/-1
on a scalar, which `numpy_mean` rejects. An axis is required for this caller;
the scalar no-axis reduction is outside the trial.

The unkept typed control distinguishes correct broadcasting, shape errors,
shape expansion, and silent same-shape wrong values. In particular a square
matrix can subtract the wrong lane means without an error, a `[3, 1]` tensor
expands to `[3, 3]`, and a rank-3 `[2, 2, 3]` interior reduction can align a
mean to the wrong axis. Empty arrays can conceal a value misalignment; kept
mean shapes are checked independently of the empty centered values.
The rank-3 square trap uses distinct outer groups: repeated groups can make
the incorrect alignment produce the same values.
Three deliberate corruptions (mean shape, mean value, centered value) must be
rejected by the independent oracle before the CLI replay starts.

The actual `bin/mojj` CLI imports the authored module and checks eight
representative inputs: vector, both axes of the same non-square matrix,
negative interior rank-3 axis, rank 4, singleton shape trap, an empty axis,
and the adversarial cancellation. Each checks both mean shape and values
(NaN classification for empty lanes) and centered shape/values. Explicit
finiteness checks prevent public `match`'s unordered NaN behavior from hiding
failures. Its finite-value comparison is tolerant; bit-pattern checks belong
to the independent native oracle. Five negative
checks capture named-axis syntax, unsupported dyadic mean/keepdims, and both
invalid axis signs. Exit 1 is expected for that diagnostic batch.
CLI values are checked against the independently validated native phrase
outputs; CLI text printing is not a bit-pattern oracle. The native sweep uses
`--fp-mode contract=off`; the CLI uses its normal Mojo REPL mode.
The retained run used Darwin arm64 and Mojo 1.1.0 (8189361e) at `b3dd73b`.
A second run in the integration checkout, started at `1adc504`, reproduced
the 43 native axis cases, eight invalid axes, eight CLI cases and five expected
diagnostics. The three trial-source hashes matched the retained run. The
integration checkout also contained pending scalar-rule changes.
The CLI batch is bounded at 20 minutes. An initial, longer batch exceeded a
10-minute bound; the checker also corrected a scalar-versus-vector shape
expectation for the vector case before this recorded replay.

Run from the repository root with a complete, already-installed toolchain:

```sh
python3 tests/trials/dynamic-axis-centering/check.py \
  --mojo /path/to/existing/mojj/.pixi/envs/default/bin/mojo
```

Only Python's standard library is needed. The runner sets process-local
`PATH`/`MODULAR_HOME` for that installation. A scratch `pixi` dispatcher accepts
only `run mojo repl` and launches that compiler for the production CLI, whose
working directory remains this checkout's `src`. It avoids creating a Pixi
environment in the isolated checkout. The unpacked package cache alone is
not a complete activated installation. No dependency installation, generated
package build, broad test gates, remote actions, or benchmarks are performed.

Manifest (all owned files are in this directory):

- `README.md`: contracts, findings, reproduction, scope, and limits.
- `phrases.mojj`: five authored verb aliases; no fixed recording axis.
- `trial.mojo`: typed binding, native probes, immutable-input and error controls.
- `check.py`: fixtures, rational oracle, full native-output verification, CLI run.
- `result.json`: versions/revisions, source hashes, case outcomes, error bounds,
  phrase counts, exact counterexample bits, and CLI diagnostics.
- `verification.log`: commands, native stdout digest, shape/error controls,
  CLI outputs/diagnostics, and final verdict. Verbose native arrays are checked
  in memory, not retained as a second fixture dataset.

The runner removes task-owned scratch, generated replay/CLI files, dispatcher,
and child processes on completion or handled timeout; an unsuccessful rerun
removes the old result instead of leaving a stale pass. Captured revisions and
source digests tie evidence to the checked state. No other source is edited.

Confidence is high for the recorded shape/numerical outcomes and the
counterexample. This does not close A2's general language-design decision.
Different reduction implementations or another rounding regime could change
the witness bits; broader caller evidence could change the authoring choice.
Not verified: other compilers/platforms, installed packages/Python bindings,
NaN/Inf inputs, overflow/subnormal behavior, performance, or global phrase
minimality. Core/demo/package and primitive-basis gates are intentionally
skipped for this directory-only experiment.
