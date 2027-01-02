# Mojj planning

Implementation branch: `main`. This orphan `project-planning` branch contains
proposals and design reasoning only; never merge it into implementation history.

## Current plan

[Symbolic phrases](plans/symbolic-phrases.md) proposes a math view and
polynomial integration with explicit constants. [Try your own phrases](research/try-math/README.md)
in the standalone prototype or [see Moxi draw a family](research/math-layout/bridge/README.md).
[Multivariate calculus](plans/multivariate-calculus.md) follows a verb
through partial derivatives, vector fields and integrals with an unknown
function of the remaining coordinates.
[Game physics, constraints and statistics](plans/dynamics-and-statistics.md)
records the verified 2D engine, geometric solver and statistics work on
`feat/rigid-body-impulses`, including the settling and replay results.
The implementation is still separate from `main`.
[Poem assembly](research/poem-assembly.md)
asks where a list of verbs would help and what existing forks can express.

[Python and Mojo word parity](plans/python-word-parity.md) defines how to compare prepared and compiled phrases on shared inputs.

[Predictable arguments](plans/predictable-arguments.md) records the English vocabulary decision, how defaults and repeated inputs work, and the implementation checks.

The [incremental expression trial](plans/incremental-expressions.md) compares one maintained reduction against batch evaluation and proposes a separate Arrow buffer experiment.

The [Mojo roadmap experiments](plans/mojo-roadmap.md) cover typed expressions, noun storage, borrowing and specialization. Each experiment keeps the current implementation as a comparison.

The [array reference-core research plan](plans/array-reference-cores.md) compares a BQN-style core with construction by coordinates.

The [December 12 feature-branch reconciliation](plans/december-12-implementation.md) tracks the work through `b476752` and the decisions still open. The [December 11 reconciliation](plans/december-11-implementation.md) records the earlier main baseline and all 26 work packages.

The [next burninate plan](plans/next-scientific-burninate.md) sets the provider reserves, first experiments and criteria for keeping a change.

The [December 2 restart queue](plans/work-packages.md#december-2-cleanup-and-next-verification) records the feature snapshot, pending trials, dependencies and acceptance checks.

[One Mojj across phrases, Python and tabular data](plans/integrated-roadmap.md)
records the IEEE mean, installed Python binding with scalar and vector prepared results, and host-assisted CSV sales workflow.

The [work package roadmap](plans/work-packages.md) records the verified local Python array pilot and short-convolution experiment. The array-lowering package now has verified native and installed Python paths on M4. Window-product fusion now covers native convolution and correlation. A valence reader trial, inventory checks and named table columns remain independent starts. Later packages cover deferred J operations, scientific options, portability and table work.

The [operator fusion plan](plans/operator-fusion.md) evaluates a shared lowering for scientific array phrases and convolution, with M4 experiments and separate gates for correctness, reuse and Python dispatch.

[Full NumPy and SciPy support in Mojj](plans/numpy-scipy.md) starts with a
reconciled public API inventory and a three-operation array program. It defines
separate conformance and performance gates and identifies the decisions that
govern the later numerical, stateful, and interoperability work.

[Polynomial phrases and derivatives](plans/polynomial-phrases.md) records the shipped scalar derivative modifier and array gradients used to train XOR. Checked coefficient extraction, Horner evaluation and scoped array pullbacks have landed.

[A two-file trial for phrase modules](plans/phrase-modules.md) records the CLI file import rules, default visibility for locally defined words, and the reusable XOR layer.

[Checking Mojj transformations with Lean](plans/lean-rewrite-checks.md) records the polynomial, checked-integer and transpose correspondence experiments.

[Dotted library words](plans/qualified-library-words.md) records the exact-lookup pilot and the completed conversion of 121 scientific phrase words.

All 28 vocabulary families marked Include through P3 have shipped within their
documented scope. The [vocabulary roadmap](plans/j-vocabulary.md) records the
deferred families. [Bounded verb repetition](plans/j-vocabulary.md#post-p3-milestone-bounded-repetition)
shipped after P3 in [`d303a52`](https://github.com/davidmashburn/mojj/commit/d303a52).
The original [expression grammar](plans/expression-strings.md) was superseded by J train semantics.

- [Foundation](plans/foundation.md) and [streaming reductions](plans/streaming-reductions.md).
  Borrowed strided input, one-pass population moments and explicit paired folds
  are available. General recognition of shared work in arbitrary J forks would
  require a concrete caller and a design for evaluation and error order.
- [Expression performance](plans/expression-performance.md). Direct identity
  can return a transferred Float64 list. Double uses four-wide SIMD. Square
  stays scalar after the M4 repeat and the native Linux comparison. [Float64 vector
  dot](https://github.com/davidmashburn/mojj/blob/cafdc9c/tests/perf/dot/README.md)
  now collects typed cells. It won 79/80 matched M4 timings and 80/80 on native x86-64.
  [Rectangular Float64 dot](https://github.com/davidmashburn/mojj/blob/94df95e/tests/perf/dot/rectangular.md)
  uses typed product storage for matrix × vector. The vector × matrix and
  reduction-row candidates missed the wide-matrix M4 selection gate.
  Across [four Linux mixed-batch samples](https://github.com/davidmashburn/mojj/blob/7bd4b69/tests/perf/dot/mixed.md#linux-replication),
  ten matrix × vector calls per hundred was the smallest tested share that won at
  least seven of eight pairs on both shapes every time. On the M4 repeat, only the even split met that criterion on both shapes.
  Application call counts remain open.
  A separately named blocked sum needs a workload with an explicit rounding tolerance.
- [Portability and compatibility](plans/streaming-reductions.md#implementation-evidence).
  Native Ubuntu CI runs the full suite, demo, package smoke and the pinned J
  corpus. Empty-frame rank now uses an available real cell. The [reference harness](https://github.com/davidmashburn/mojj/commit/e74c034)
  preserves explicit matrix shapes and declared input types.

## Remaining work

There is no outstanding implementation milestone for the approved vocabulary
through P3. The M4 repeat used the two planned revisions, both shapes and
eight alternating pairs. The [paired timings](https://github.com/davidmashburn/mojj/blob/39eb055/tests/perf/dot/mixed-m4-repeat.csv)
complete the outstanding benchmark comparison.

Further implementation depends on what a caller needs:

- For rectangular dot, collect the matrix shapes and call counts in each
  operand order from a representative application before choosing another optimization.
- For a blocked sum, identify a caller and its acceptable rounding error.
  For automatic sharing in forks, identify a repeated computation and specify
  the observable evaluation and error order. See the [performance candidates](plans/expression-performance.md#candidates-requiring-new-evidence)
  and [streaming reductions plan](plans/streaming-reductions.md).
- Revisit square SIMD if profiling identifies large square maps or RMS as a bottleneck.
  The separate pipeline syntax remains an optional language-design idea.

The [Linux checks for bounded repetition](https://github.com/davidmashburn/mojj/actions/runs/44835665390)
passed the full suite, demo, package smoke and pinned J comparison on `d303a52`.
On macOS arm64 the pinned J comparison also passed all 142 expectations,
including the 14 repetition fixtures.

## Research notes

- [Language improvement rubric](research/language-improvements.md) sets criteria for proposals and applies them to naming sliding windows.
- [Valence reader trial](research/valence-reader-trial.md) includes the compatibility audit and reader cards for the proposed times/sign and square/NAND split.
- [Verb valence](research/verb-valence.md) examines when one spelling should accept one or two arguments, using existing Mojj programs and parser behavior.
- [Glyph inventory and confusion tests](research/unicode-inventory.md) screens candidate symbols and emoji. The [initial notation sketch](research/unicode-notation.md) records the original motivation.

## Ideas

- [Symbolic computing in point-free Poem](ideas/symbolic-phrases.md) explores
  mathematical output, array index maps and why an indefinite integral needs
  a family of answers.

- [Scientific fusion and z-score policy](ideas/scientific-fusion.md) collects open decisions and the evidence that would settle them.

- [Modules for Mojj vocabularies](ideas/modules.md) explores local names for scientific verbs and when user-defined modules would help.
- [One expression, two textual forms](ideas/expression-frontends.md) — shared
  word/symbol model and branching shipped; separate pipeline DSL remains an idea.
- [Inspect a Mojj expression](ideas/expression-inspection.md) explores what a reader
  might learn about verbs, operand shapes, and intermediate results.

Implementation starts from `main`. Usage documentation, implemented contracts,
and behavioral tests belong with the code. Update this index and each proposal
against actual commits as slices land.

Publication policy: make the first implementation commit locally, then obtain
explicit approval for the initial public repository push. Subsequent development
stays local until a later publication instruction. This planning branch is also
local unless explicitly included in that approval.

## Historical reconciliation — 2026-11-06

Observed 2026-11-06: local and remote `main` agree at
[`09cf8d4`](https://github.com/davidmashburn/mojj/commit/09cf8d4df865581b60727b11ecddb512de3dcc13);
the implementation checkout is clean. `f6b05c8` shipped the J semantic migration,
and `09cf8d4` shipped reference fixtures and results. Plans retain their original
reasoning under historical headings; those earlier publication/validation states
are not current status.

This reconciliation inspected implementation and focused tests, checked recorded
results and planning links, and changed no source. Tests, benchmarks, external
reference URLs, Linux execution and remote CI were not rerun. No new acceptance
or performance claim follows from updating a plan.
