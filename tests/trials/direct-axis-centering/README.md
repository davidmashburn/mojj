# Direct reduction with a caller-supplied axis

A2 in `project-planning:plans/work-packages.md` leaves phrase `keepdims`
undecided. The retained [dynamic-axis caller](../dynamic-axis-centering/README.md)
needs arbitrary-rank Float64 centering and the direct reducer's bits. Its
transpose-based authored word has the right shape but changes reduction order
on cancellation. This trial tests the smaller missing capability: let a mean
word consume a runtime axis without permuting the input.

This is a **prototype**, not a shipped public valence. The checker applies
[mean-dyad.patch](mean-dyad.patch) to a disposable copy of `src`, and runs the
unchanged parser, module loader, CLI, and numerical kernels against that copy.
The production `src` and `bin` stay unchanged and their hashes are checked.
No grammar, dependency, toolchain pin, numerical kernel, or task entry changes.

## Candidate and scope

The candidate gives bare `numpy.mean` a dyad:

```text
recordingAxis numpy.mean source
```

The left noun supplies exactly one signed axis. Its domain is scalar Int64,
or scalar Bool for the existing authored literals `0` and `1`. Integral
Float64 axes, other Float64 values, vectors (including singletons and empty
vectors), and rank-2 axis nouns are rejected. Invalid signed axes delegate to
`numpy_mean` and do not wrap. Explicit axes on scalars remain errors. Data
still belongs to the existing owned Float64 domain; Int64 and Bool data do
not acquire an implicit cast.

The dyad returns the **unkept** mean, exactly as
`jj.numpy_mean(source, recording_axis)` does. It passes the original tensor
to that function. Only this missing bridge is prototyped; sum/product and
other scientific words do not gain dyads. Existing mean monads, literal-axis
monads, and their descriptions retain their behavior. A dyad with an explicit
`axis k` still raises `requires one argument`, so two axis sources cannot
silently override one another. `axis recordingAxis` and a `keepdims` suffix
remain unsupported.

The retained caller then uses existing syntax and operations:

```text
axes is iota of tally of shape of right
selected is left plus ((left less 0:) times (tally of shape of right))
keptShape is 1: plus ((selected unequal axes) times ((shape of right) minus 1:))
keptMean is keptShape reshape (ravel of numpy.mean)
center is right numpy.subtract keptMean
```

```text
import phrases
source is 2 3 reshape 1.0 2.0 3.0 10.0 14.0 18.0
recordingAxis is _1
recordingAxis phrases.keptMean source
recordingAxis phrases.center source
```

Read this as: replace the selected extent with one; average the original
lanes; flatten only the result; restore its retained shape; subtract using
trailing-axis broadcasting. `ravel` runs **after** reduction and prevents
reshape from duplicating the mean's trailing item axes. The shape formula
preserves zero extents on unselected axes. The one-time rank addition
normalizes a negative axis for shape construction; the reducer validates the
original signed axis.

The five helpers remain module-local. Caller nouns named `axes`, `selected`,
`keptShape`, and `keptMean`, and a caller verb named `center`, must not capture
the imported definitions. The same imported word must accept a re-bound axis
without redefinition. The checker exercises both through the real CLI.
The native expression description must retain reshape, subtraction, and mean
structure without a transpose. Spelling counts in `result.json` are bytes,
not model tokens, comprehension scores, or a proof of minimality.

## Evidence contract

[direct.mojo](direct.mojo) compares candidate mean and centered output with
`jj.numpy_mean(y, axis, keepdims=True)` and its `jj.numpy_subtract` consumer.
It checks exact dtype, rank, dimensions, length, finite bits, signed zero,
input immutability, and equality of equivalent positive/negative axes.
NaNs from empty reduction lanes are compared by classification; their payloads
and signs are unspecified. Empty centered outputs still require exact shape.

The checker reuses the retained trial's 19 fixtures, exact-rational coordinate
oracle, and bit-output helpers, rather than inventing a second scientific
contract. A length-129 cancellation fixture additionally exercises the
contiguous pairwise split/tail and a strided axis. Small fixtures check
independently rounded means and binary64 subtraction bits. Cancellation
fixtures retain the original conservative rational absolute-error envelope;
direct-API equivalence is still bitwise, not tolerant. Three deliberate
corruptions (one mean bit, one center bit, retained shape) must fail the
independent oracle. Both default FP mode and `--fp-mode contract=off` run.

The `[8, 2]`, axis-0 witness pins the original direct means to
`[0.265625, 0.53125]` and all 16 centered values to explicit binary fractions.
The transposed control yields `[0.140625, 0.28125]`. The difference must stay
observable; neither path is substituted for the other. Exact rational means
are `[0.390625, 0.78125]`, so preserving the direct contract does not claim
correct rounding of the exact real mean.

Boundary checks cover both invalid signs at ranks 0–3, Int64 endpoints,
unsupported axis dtypes/ranks, malformed scalar-axis storage, rejected
Int64/Bool/empty-Int64 data, unchanged monads, explicit-axis conflicts,
unsupported syntax, and unaffected sum/product dyads. Composite expressions
evaluate their shape arm first, so invalid non-scalar/type inputs may report
a shape error before reaching the axis-domain error. Successful inputs and
out-of-range scalar Int axes have the stable direct contract above.

## Public choice left open

The trial demonstrates a sufficient mechanism and a concrete caller. It
does not decide the public API:

| Alternative | Consequence |
| --- | --- |
| Keep the existing typed binding | Already preserves direct bits and `keepdims=True`; authored runtime-axis reduction remains unavailable. No public change. |
| Adopt this mean dyad | Reuses syntax and composes retention. It assigns a new left-argument role to one NumPy-named word and requires the Bool `0`/`1` boundary rule. The five shape helpers remain caller code. |
| Add a separately named axis-mean word | Same direct dispatch and composed retention without assigning a new valence to `numpy.mean`; adds a public vocabulary item. Naming is not resolved here. |
| Add a retained-axis reducer or modifier | Could remove the shape helpers and use the existing typed `keepdims` path. It couples runtime-axis transport with retention and needs a separate choice of spelling, binding, result rules, and affected reducers. No general grammar is prototyped. |

Recommendation: retain the typed binding until the left-argument role is
chosen. If that role is accepted, the mean-only dyad plus authored retention
is sufficient for this caller; there is no numerical reason to introduce a
transpose, a new centering primitive, or a general options grammar. Confidence
is high in the bounded mechanism after the recorded checks. A second caller
needing the left argument for weights or another operand, or reader evidence
against the role, could change the public recommendation.

## Reproduce and hand off

The recorded 2026-12-12 run passed on Darwin with Mojo 1.1.0 (8189361e):
20 fixtures / 47 signed-axis cases in each of two FP modes, 10 invalid-axis
cases per mode, the dtype/storage/valence boundaries, three rejected oracle
mutations per mode, and three real CLI scope/rebinding calls plus six expected
diagnostics. The two native output digests match. The shipped mean-dyad
rejection also passed against the unchanged production source. Exact commands
and results are in [verification.log](verification.log); checked cases, bits,
descriptions, and source hashes are in [result.json](result.json).

From this repository root with the already-installed pinned compiler:

```sh
evidence=$(mktemp -d)
python3 tests/trials/direct-axis-centering/check.py \
  --mojo .pixi/envs/default/bin/mojo \
  --evidence-dir "$evidence/direct" --cli-timeout 3600
```

The stdlib-only runner also requires `patch`. It uses the retained trial's
bounded subprocess helper, captures native-output digests, removes scratch
and child processes on completion or handled timeout. The optional
evidence directory must be new. Without it, a run replaces the log and
removes the old result in this trial directory before starting. The CLI
defaults to 600 seconds. The example allows an hour for a busy machine.
The other subprocess limits are unchanged. A process-local
`pixi` shim permits only `run mojo repl` and dispatches to the supplied
compiler. No environment is installed in this worktree. Results record the
source revision, planning revision, compiler, source hashes, and FP modes.

Manifest:

- `README.md`: contract, rationale, public alternatives, limits, reproduction.
- `mean-dyad.patch`: the sole trial-only source change.
- `phrases.mojj`: the five imported authored helpers.
- `direct.mojo`: bitwise native comparisons, error/scope controls, pinned witness.
- `check.py`: overlay, retained-oracle sweep, mutation controls, and actual CLI.
- `result.json`: checked outcomes, descriptions, hashes, counterexample bits.
- `verification.log`: commands, exit codes, native digests, CLI diagnostics.

The parent owns public adoption and broad gates. Not verified here: other
compilers/platforms, installed packages/Python bindings, general NaN/Inf
inputs, overflow/subnormal behavior, performance, or global phrase minimality.
Core/demo/package gates and unrelated scientific replays are deliberately
skipped. No commits, pushes, remote actions, or delegation belong to this trial.
