# Observed checks and artifact manifest

The December 23 replay uses the English argument restrictions. The
[generated ledger](outputs/ledger.md) covers 221 targets and 206 baseline
leaves. The 35 Python tests reconcile all 132 monadic and 59 dyadic primitive
arms. The [selection audit](../phrase-selection/README.md) checks a separate
pin for each menu.

The [inline replay](inline_basis.py) checks 3,042 direct calls. Six
shorter substitutions attain 181 paid arms on that menu. Keeping both
identity pairs preserves derivative rejections and gives 183 paid arms.
The four remaining substitutions pass eight derivative rejections,
30 unary axis rejections and 80 trapezoid comparisons. The two retained
identity pairs contribute another 20 axis rejections as controls.

The [reproduction commands](README.md#reproduction) use the generated
manifest to identify the exact sources.

| Deliverable | Files |
| --- | --- |
| Counting rules, reproduction and limitations | [README.md](README.md) and this file |
| Runtime parser census and leaf accounting | `ledger.py`, `probe.mojo` |
| 34 recipes and 34 standalone expression controls | [recipes.json](recipes.json) |
| Census and native replay controls | `test_ledger.py`, `controls.mojo` |
| Complete target census and recipe bills | [ledger.json](outputs/ledger.json), [ledger.md](outputs/ledger.md) |
| 1,011 requests and raw parser responses | `outputs/parser-input.tsv`, `outputs/parser-output.tsv` |
| Replay source generated from the billed recipes | `outputs/replay.mojo` |
| Reproduction manifest (108 source and five output hashes) | [manifest.json](outputs/manifest.json) |

The current [native census](../primitive-obstructions.mojo) covers 132
monadic and 59 dyadic primitive arms. It includes integer overflow for
square and [individual rank obstructions](../square-double.md#why-the-two-boolean-dyads-cannot-both-be-removed)
for eight dyads. The [direct-call census](README.md#a-matching-direct-call-construction)
uses a rank-65 Float64 singleton to distinguish average and mean. Its
six proposed substitutions must preserve exact bits on the fixtures,
including negative zero and NaN payloads.

## Historical observations

The following checks and census refer to December 21, 2026 on the pinned
arm64 macOS toolchain or to the December 13 review. Use the manifest above
for the current artifact counts.

| Check | Observed result | Evidence |
| --- | --- | --- |
| Generate, rerun the parser and compare outputs | All six generated files reproduced byte-for-byte | [Manifest](outputs/manifest.json) |
| Independently recompute manifest hashes | All 95 source and five output hashes matched | [Manifest](outputs/manifest.json) |
| Python census, leaf and dependency checks | 25 tests passed, including primitive arm coverage, callable transpose spelling, certificate eligibility, counterexample coverage and cycle rejections | [Python checks](test_ledger.py) |
| Fixed inline substitution | Parser boundary, 131 monadic and 59 dyadic primitive arms, plus both orientations of the empty-frame contradiction for the Boolean dyads | [Native census](../primitive-obstructions.mojo) and [argument](README.md#fixed-inline-substitution) |
| Callable packed transpose | 1,065 exact direct comparisons across three dtypes through rank 4,096. Rank and `atop` matched on two frames. Descriptions and malformed-storage handling differed. | [Typed replay](../transpose-packed-callable.mojo) |
| Strict packed transpose CLI | All six displays matched across three source blocks, including a huge empty shape and negative zero. | [CLI trial](../transpose-packed-callable.mojj) |
| Square and double | 2,106 exact square and 2,114 exact double monadic successes per expression, with 16 and eight overflow inputs respectively. Each Boolean dyad had 1,040 exact successes and 1,076 matching errors. | [Typed replay](../square-double.mojo) and [rank argument](../square-double.md#why-the-two-boolean-dyads-cannot-both-be-removed) |
| Historical selection checker | Automatic Git pin and explicit pinned bytes gave the same profile counts, ties and witnesses | [Selection audit](../phrase-selection/README.md) |
| Earlier native ledger replay | 14 added exact comparisons. The prior controls cover 24 exact arithmetic cases and four overflow rejections, 63 dense leading-count cases, and 48 cases each for rank-two gather and take transpose. | [Native controls](controls.log) |
| Historical short copy sweep | 1,089 count-vector cases and two invalid-count counterexamples | [Copy control log](copy-controls.log) |

The following companion results are historical evidence. The December 21
change did not rerun this entire set. Generating replay source does not
execute every recipe. The [constructed-zero copy and mean drivers](../copy-literal.md#domain-and-reproduction)
exercise the typed rank wrappers. The [reflected comparison model](../comparison-reflect.md#reproduce)
checks the comparison recipes separately.

| Unit | Observed evidence | Scope |
| --- | --- | --- |
| Leading count and monadic mean | Native exact comparison, edge replays and 11 CLI blocks with 29 compared displays | Monadic numeric evaluation and rank on canonical dense nouns. The exceptional Float64 optimizer checks use this pinned build. |
| Checked copy and earlier dyadic mean | 48,279 direct cell outcomes, native rank and rejection controls, and six matching dyadic mean outcomes plus five matching rejections | Staged copy and mean use a typed rank wrapper. Resource failures and diagnostics can differ. |
| Mean-specific dyadic denominator | Replayed parser audit and native rank, bits and rejection ordering. Independent review compared 3,944 pairs plus 12 focused cases. | The physical capacity example is source arithmetic. The checked scope assumes successful allocations and the pinned arithmetic. |
| Constructed-zero copy and mean | Parser audit confirmed ranked bills of 26, 28 and 27. Native replay passed 48,279 direct copy outcomes plus rank and rejection controls, six matching checked-copy mean results and five matching rejections, and the guarded denominator checks. | The staged variants inherit the typed rank wrappers and resource bounds. |
| Reflected dyadic comparisons | Each direct and named witness bills its retained counterpart alone. The native fixture exercises 2,836 exact successes and 300 matching rejection cases per pair, plus context controls. | Empty insertion distinguishes inline reflection. The optional named witness assumes the original public atomic shell. |
| Uniform copy | 249 exact or shape-metadata cases, plus padding, prototype and extent counterexamples. | The logical allocation bound is uniform-only. Rank still allocates cell descriptors and assembles dense output. |
| NumPy average and mean | Two guards matched bare average on 396 successes and 69 rejections each in both floating-point modes. The CLI and compiled script matched 12 displays. | Two leaves suffice for bare monadic value and rank. Weighted and explicit-axis calls stay separate. |
| Bounded mean, uniform copy and NumPy average CLI fixtures | CLI frontend batch compilation matched 16 displays across eight blocks. | The standard runner was stopped before its first mean fixture returned. The batch harness supplied the known verb-declaration replies and checked that the compiled sessions returned them. |
| Packed and gather transpose | Native sweep of 9,904 signed controls with 188 accepted, plus focused comparator and admission checks. The CLI frontend batch run matched 14 displays across seven blocks. | Standard CLI REPL run was stopped before the first fixture returned. The batch replay used the CLI frontend with ahead-of-time Mojo compilation in place of REPL transport. |
| Fixed-axis flips | 2,046 paired native outcomes across 1,023 fixtures and 12 CLI displays across six blocks | Shared-kernel delegation assumes original public identities. Balanced inline expansion can exceed the parser node budget. |
| Float64 conjugation | Native bit, rank and composition controls and eight CLI displays across four blocks | One retained identity leaf. The witness also checks the unequal symbolic-derivative admission of `numpy.positive` and `numpy.real`. |

The historical [five-file CLI batch](trials.log) exited 1. Transpose and
copy passed their strict comparisons. Tally and arithmetic displayed
intentionally unequal pairs under the last-two-results fallback. The
take-versus-gather fixture displayed indices before its equal transpose
results. The current reproduction commands select comparable fixtures.

The December 21 census had 220 public targets and 205 baseline leaves. Withholding the
eight experimental arms leaves 197 before recipe literals, or 201 with the
recorded all-witness and adapter union. Five certified monadic values leave five
scoped evaluation gaps, all dyads. Ten whole-substitution gaps remain. Conditional
named delegation brings the expanded union to 199 with the two fixed-axis
verbs, 198 with those flips and conjugation, 199 with the reflected pair
alone, or 196 with all five delegations. Each conditional count
assumes preserving the corresponding public identity and admission.

Confidence is high in the parser counts at the recorded hashes and reviewed
dispatch signatures. Changing the scanner, registry, signature
classification or an expansion can change the counts. The suite leaves
whole-language sufficiency and minimality open. Arbitrary modifier contexts,
allocation exhaustion and cross-platform optimizer outcomes remain outside
the demonstrated domains. Full core tests, demo, package smoke, native
indexing and the complete trial corpus are outside this focused ledger replay.
