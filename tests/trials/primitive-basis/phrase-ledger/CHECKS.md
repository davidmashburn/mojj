# Observed checks and artifact manifest

Checked on 2026-12-12 in the isolated worktree at
`dfaf78e39e630286d4fe8e34b72ef220a701598c`, using pinned Mojo
`1.1.0 (8189361e)` on `osx-arm64`. Commands are in [README.md](README.md#reproduction).

| Deliverable | Files |
| --- | --- |
| Scope, counting rules, reproduction and limitations | `README.md`, this file |
| Parser census, leaf walker and generator | `ledger.py`, `probe.mojo` |
| Six bounded recipes and 17 syntax controls | `recipes.json` |
| Focused census and native replay controls | `test_ledger.py`, `controls.mojo` |
| Complete target ledger | `outputs/ledger.json`, `outputs/ledger.md` |
| All 753 parser requests and raw responses | `outputs/parser-input.tsv`, `outputs/parser-output.tsv` |
| Phrase replay generated from the billed recipes | `outputs/replay.mojo` |
| Reproduction manifest | `outputs/manifest.json`: 39 source hashes, five output hashes; excludes its own hash |
| Retained execution evidence | Six logs linked below |

There are 19 delivered files. All are new files under `phrase-ledger/`.

| Check | Observed result | Evidence |
| --- | --- | --- |
| Generate, then independently rerun the actual parser | 753 requests; all six generated files reproduce byte-for-byte | [build.log](build.log), [reproduction.log](reproduction.log) |
| Independently recompute manifest hashes | All 39 source and five output hashes match | `outputs/manifest.json`; also checked outside the generator |
| Python census and leaf controls | Seven tests pass; identities, valences, aliases, literal bits, unions, candidate gaps and inventory reconciliation | [python-controls.log](python-controls.log) |
| Native arithmetic controls | 24 successful exact comparisons; four overflow rejections; diagnostic difference asserted | [controls.log](controls.log) |
| Native leading-count controls | 63 scalar/vector/matrix inputs, Bool/Int64/Float64, including empty axes | [controls.log](controls.log) |
| Native gather/take transpose controls | 48 exact comparisons each: rank-two extents 0–3, three dtypes, 21 empty inputs; signed-zero and NaN payloads | [controls.log](controls.log) |
| Existing native copy sweep | 1,089 count-vector cases plus two invalid-count counterexamples | [copy-controls.log](copy-controls.log) |
| Comparator and registry examples | Dtype, shape, scalar, signed-zero and NaN sensitivity; dot/sum/mean, reshape M, curtail M, average D and literal dtypes | [controls.log](controls.log) |

The supplementary five-file CLI batch completed with **exit 1**:
[trials.log](trials.log). Transpose passes three source blocks/seven displays;
copy passes four blocks/eight displays. Tally and arithmetic fail the runner's
last-two-results fallback (`2` versus `0`, `5` versus `3.0`). Take-vs-gather
fails because its first display is the intermediate indices, followed by the
transposed values. These files intentionally display unequal results; this run
does not pass the strict comparison gate. All five reached their derived
checks, which requires successful CLI execution in `run_mojj.py`. Reproduction
separates the two comparable files from the three display witnesses.

Mojo emitted existing unreachable-code warnings at `strings.mojo:413`, `416`,
`424`, and `427`; the native checks exited successfully.

The census is **220 target rows**, with **205 baseline leaves** and **197
candidate leaves**. Ten full-domain targets remain unresolved. Confidence is
high for these syntactic counts at the recorded source hashes, conditional on
the explicitly reviewed dispatch signatures. A changed scanner/registry,
incorrect signature classification, or a counterexample to an expansion would
require revising that result. Finite replay is evidence for its fixtures only.

No whole-language sufficiency, necessity, inclusion-minimality or minimum size
is proven. Arbitrary-rank/control, all-input/dtype, modifier-context, resource
and backend equivalence remain unverified. Derivative/flood dependency analysis
is rejected by the walker; their native modifier schemas stay retained. The
full `pixi run test`, `demo`, `package-smoke`, indexing sweep and all-trials run
were skipped: there are no core changes, and the requested focused ledger
checks ran instead.
