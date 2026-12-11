# Polynomial trial verification

The trial implements the first scalar slice of
`origin/project-planning:plans/polynomial-phrases.md`. Its source is
[polynomial.mojo](../../../src/mojj/polynomial.mojo); commands and contracts are
in the [trial README](README.md).

## Environment and scope

Verified December 10–11, 2026 on macOS arm64 with the pinned Mojo 1.1.0
(`8189361e`) Pixi environment. Work began at revision
`4d1137b6510ee2aace3e5848d75bd80883a04195`; concurrent work advanced HEAD during
verification. The final benchmark records revision
`4101239b9ab9f19e0e9955c87aab38311f8e72a1` plus the working-tree trial files.
Its [metadata](results/benchmark.txt) records its UTC capture time, compiler flags,
host, and SHA-256 hashes of the final polynomial implementation and timed sources.

The checkout also contained concurrent edits outside this trial. Repository-wide
checks therefore exercise the combined working tree. This implementation owns
only `src/mojj/polynomial.mojo` and `tests/trials/polynomial/`; it changes no parser,
optimizer, public import registry, Python interface, or shared Pixi task.

Raw command logs are retained locally in ignored
`build/polynomial-verification/` for the orchestrator's integration review. They
can be removed after that review; portable numerical/timing evidence remains in
this trial's `results/` directory.

## Focused checks

All commands below ran from the repository root.

| Command | Observed result |
| --- | --- |
| `pixi run mojo run --fp-mode contract=off -I src tests/trials/polynomial/test_polynomial.mojo` | Pass; canonical coefficients, checked boundaries, preservation, and the numerical fixtures. |
| `pixi run mojo run -I src tests/trials/polynomial/test_polynomial.mojo` | Pass under the toolchain's default floating-point mode as well. |
| `pixi run python tests/trials/polynomial/oracle.py` | Pass; 506 phrase cases, including 354 distinct source strings. |
| `pixi run mojo run --fp-mode contract=off -I build tests/trials/polynomial/test_polynomial.mojo` | Pass importing the built package. |
| `pixi run python tests/trials/polynomial/benchmark.py --output tests/trials/polynomial/results/benchmark.csv` | Pass; executable removed by the driver's temporary-directory scope. |
| `pixi run package-strings-smoke` | Pass after rebuilding the stale package; scalar derivative, strings/qualified names, P2 and P3 fixtures. |

The handwritten [fixtures](test_polynomial.mojo) establish these outcomes:

| Scenario | Expected and observed result |
| --- | --- |
| Both acceptance polynomials, zero, constants, cancellation, custom variable | Exact canonical ascending vectors; constants differentiate to `[0]`. |
| Reuse at signed inputs and accessor mutation | Exact evaluations; modifying a returned coefficient copy leaves the polynomial unchanged. |
| Composition, bonds, hooks, forks, reflex, shared modifier nodes | Expected vectors; a modifier fixture also verifies that its authored AST actually shares nodes. |
| Extraction addition, subtraction, product, convolution accumulation, negation overflow | Rejection with the offending source byte and arithmetic reason, including an intermediate later cancellation would remove. |
| Derivative overflow and Int64 boundaries | Positive and negative overflowing derivatives reject; adjacent representable cases succeed. |
| Integer Horner overflow | Rejects an overflowing intermediate multiplication. |
| Degree and coefficient-slot allocation bounds | Default degree 32 and hard degree 64 pass at their boundaries; degree and cumulative allocation excess reject. A constant succeeds with degree zero and one slot. |
| Unsupported words/roles, floats, vectors, second variable, free names in derived-verb operands, invalid configuration | Explicit rejection; extraction errors identify the original token and byte. Parser errors retain the parser diagnostic. |
| Original evaluation and description | Unchanged before/after successful extraction and rejected `sin`/second-variable extraction. |

A separate-rounding regression evaluates `(9007199254740991 * x) - 9007199254740992`
at the next Float64 above one. Horner returned zero in both default mode and
`--fp-mode contract=off`. A fused multiply-add would return `1 - 2^-52`.
The default-mode fixture also passed with the polynomial module overlaid on an
archive of the published sources at `0c83e3c`.

The independent [oracle](oracle.py) uses seed `20261210`, 250 generated trees,
and three baseline trees, each serialized as both a sentence and a monadic verb.
Repeated cases remain in the 506-case count. Exact rational interpolation
recovers coefficients from source evaluations; exact dual arithmetic supplies
derivative samples for a separate interpolation. Every case compares both
vectors and their integer and Float64 Horner results at six inputs:
`-3, -1, 0, 1, 2, 4`. Generated cases reach canonical degree four; handwritten
fixtures additionally cover degrees 20, 32, and 64. Temporary TSV fixtures are
removed on exit.

## Numerical and timing observations

The separate-rounding fixture gives source `0` and Float64 Horner `2^54` for
the difference of squares at `2^53`; integer Horner returns the exact
`18014398509481985`. At `1 + 2^-10`, the factored twentieth power returns the
exact `2^-200`, while expanded Horner returns about `-1.2973844221164654e-11`.
The 21 near-root coefficients are checked against an explicit binomial fixture
before comparing evaluations.
These verify distinct evaluation contracts; coefficient extraction does not
improve accuracy in general.

The [raw CSV](results/benchmark.csv) contains 242 observations with unique
`(case, arm, sample, count)` keys. Its checksums reconcile source and hand-written
results for every batch, and source/Horner results for the difference example.
The [summary](results/benchmark.txt) matches the CSV and source hashes.

On this host, the first sampled batch paying for extraction was 256 evaluations
for the difference example and 4,096 for the near-root control. At batch 65,536,
median source/Horner/hand times were 112.50/3.88/1.45 ns per evaluation for the
difference example and 411.79/45.65/2.01 ns for the near-root control. Preparation
and derivative construction are timed separately; derivative construction is
not needed for ordinary reuse. The near-root benchmark records a maximum
source/Horner absolute discrepancy of `1.8727686e-11` over its varying inputs.

Confidence in these host-specific sampled thresholds is limited: this is one
local run with concurrent compilation, seven samples, coarse short-batch timers,
and one first-use observation per case, without resetting allocator or CPU caches
between cases. A repeated isolated run on the intended host
could change the thresholds. The source arm includes its normal scalar `Noun`
conversion while the other arms take Float64 directly. Horner remains slower
than the hand-written control here; the measurements support explicit reuse for
these samples, not an automatic optimization or general performance claim.

## Repository checks and remaining limits

`pixi run demo` passed.

`pixi run test` was started and deliberately stopped after about 25 minutes
because another full test run was already active in the shared checkout. The
retained `test-suite-partial.log` covers passing scalar derivative, array-gradient,
XOR, and table checks and progressing NumPy replays; it is not a full-suite pass.
A later integrated run passed the first seven test groups, then the Mojo driver
reported `No such file or directory` in the optimizer group. A separate
checkout then passed the optimizer group and each of the 16 remaining groups.
Together the runs covered all 24 dependencies of `pixi run test` on macOS
arm64. The primitive-basis runner executed all 22 phrase files present at
`a06744d` and its Boolean check.

The two captured manifests matched 901 of 912 and 928 of 933 files,
respectively, against `a06744d`. The differences were confined to the VS Code
completion provider and its test, Markdown, and recorded Lean trial evidence.
These results establish group-by-group coverage. The original aggregate
command exited with an error, and later trial additions have separate checks.

`pixi run package-smoke` exited 1 in the concurrent qualified-name fixtures at
`tests/test_qualified_names.mojo:48`: the package reported the old modifier-name
collision diagnostic instead of the new qualified-definition diagnostic.
`build/mojj.mojoc` was built at 23:04 local time, before the parser and fixture
were updated at 23:14. The failure is retained in `package-smoke-failed.log`.
Rebuilding and rerunning `pixi run package-strings-smoke` passed all four affected
groups, giving high confidence in the stale-artifact diagnosis. The final
polynomial fixtures also passed against a package rebuilt after the polynomial
boundary fix.

A fresh integrated build subsequently passed the complete `pixi run package-smoke`
on macOS arm64. Its captured manifest matched 929 of 933 files against
`95622e2`, including every package source and replay input. The four differences
were the VS Code completion provider, its test, and two trial Markdown files.
The qualified-name smoke passed with the rebuilt package.

No Linux or second-host run, exhaustive generated-tree sweep, nonfinite-input
sweep, allocator-instrumented budget check, isolated source/hand first-call
timings were performed. An independent static review checked Int64 arithmetic,
allocation guards, extraction semantics and the exact oracle.
The finite scalar subset and hard resource limits are intentional trial bounds.
The checks establish high confidence in the documented acceptance fixtures;
an accepted authored tree disagreeing with the exact oracle or an unchecked
Int64 boundary would change that assessment. Public syntax, Python exposure,
automatic rewriting, and shared test-task registration remain outside this slice.
