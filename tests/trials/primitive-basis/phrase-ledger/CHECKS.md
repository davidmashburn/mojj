# Observed checks and artifact manifest

Checked on 2026-12-13 using pinned Mojo 1.1.0 (8189361e) on arm64 macOS.
The [reproduction commands](README.md#reproduction) use the generated
manifest to identify the exact sources.

| Deliverable | Files |
| --- | --- |
| Counting rules, reproduction and limitations | [README.md](README.md) and this file |
| Runtime parser census and leaf accounting | `ledger.py`, `probe.mojo` |
| 21 recipes and 17 standalone expression controls | [recipes.json](recipes.json) |
| Census and native replay controls | `test_ledger.py`, `controls.mojo` |
| Complete target census and recipe bills | [ledger.json](outputs/ledger.json), [ledger.md](outputs/ledger.md) |
| 856 requests and raw parser responses | `outputs/parser-input.tsv`, `outputs/parser-output.tsv` |
| Compiled phrase replay generated from the billed recipes | `outputs/replay.mojo` |
| Reproduction manifest (67 source and five output hashes) | [manifest.json](outputs/manifest.json) |

| Check | Observed result | Evidence |
| --- | --- | --- |
| Generate, rerun the parser and compare outputs | All six generated files reproduced byte-for-byte | [Build](build.log), [reproduction](reproduction.log) |
| Independently recompute manifest hashes | All 67 source and five output hashes matched | [Manifest](outputs/manifest.json) |
| Python census, leaf and dependency checks | 16 tests passed, including negative controls for modifier withholding, typed transpose drift or missing proof, missing evidence and CRLF output changes | [Python controls](python-controls.log) |
| Native ledger replay | 12 added exact comparisons. The prior controls cover 24 exact arithmetic cases and four overflow rejections, 63 dense leading-count cases, and 48 cases each for rank-two gather and take transpose. | [Native controls](controls.log) |
| Historical short copy sweep | 1,089 count-vector cases and two invalid-count counterexamples | [Copy control log](copy-controls.log) |

Independent reviews reran the companion trials and traced their native
dispatch. These executions complement the ledger replay.

| Unit | Observed evidence | Scope |
| --- | --- | --- |
| Leading count and monadic mean | Native exact comparison, edge replays and 11 CLI blocks with 29 compared displays | Monadic numeric evaluation and rank on canonical dense nouns. The exceptional Float64 optimizer checks use this pinned build. |
| Copy and dyadic mean | 48,279 direct cell outcomes, native rank and rejection controls, and six matching dyadic mean outcomes plus five matching rejections | Staged copy and mean use a typed rank wrapper. Resource failures and diagnostics can differ. |
| Square and double | 2,106 exact square and 2,114 exact double monadic successes per expression; 1,040 exact successes and 1,076 matching errors for each Boolean dyad | Overflow rejections, rank, empty-frame prototypes, insertion diagnostics and reverse-mode witnesses bound the claims. The parser probe records nesting limits. |
| Packed and gather transpose | Native sweep of 9,904 signed controls with 188 accepted, plus focused comparator and admission checks. The CLI frontend batch run matched 14 displays across seven blocks. | Standard CLI REPL run was stopped before the first fixture returned. The batch replay used the CLI frontend with ahead-of-time Mojo compilation in place of REPL transport. |
| Fixed-axis flips | 2,046 paired native outcomes across 1,023 fixtures and 12 CLI displays across six blocks | Shared-kernel delegation assumes original public identities. Balanced inline expansion can exceed the parser node budget. |
| Float64 conjugation | Native bit, rank and composition controls and eight CLI displays across four blocks | One retained identity leaf. The witness also checks the unequal symbolic-derivative admission of `numpy.positive` and `numpy.real`. |

The historical [five-file CLI batch](trials.log) exited 1. Transpose and
copy passed their strict comparisons. Tally and arithmetic displayed
intentionally unequal pairs under the last-two-results fallback. The
take-versus-gather fixture displayed indices before its equal transpose
results. The current reproduction commands select comparable fixtures.

The census has 220 public targets and 205 baseline leaves. Withholding the
eight experimental arms leaves 197 before recipe literals, or 200 with the
recorded witness and adapter union. Two certified monadic values leave eight
scoped evaluation gaps. Ten whole-substitution gaps remain. Conditional
named delegation brings the expanded union to 198 with the two fixed-axis
verbs, and to 197 when it also includes conjugation. Each conditional count
assumes preserving the corresponding public identity and admission.

Confidence is high in the parser counts at the recorded hashes and reviewed
dispatch signatures. Changing the scanner, registry, signature
classification or an expansion can change the counts. The suite leaves
whole-language sufficiency and minimality open. Arbitrary modifier contexts,
allocation exhaustion and cross-platform optimizer outcomes remain outside
the demonstrated domains. The full core test, demo, package smoke, native
indexing and all-trials runs were skipped for this evidence-only change.
