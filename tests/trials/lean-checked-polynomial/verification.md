# Verification record

Scope: the authored extractor fixture `((x + 1) * (x + 1)) - (x * x)` and its
actual ascending coefficients `[1, 2]`. The recorded replay used an isolated checkout of
`9de33a0446630fe29bb02c286637ffdf4bf3225e` with the trial added. Installed tools: Lean 4.36.0 (core/Std only), Mojo 1.1.0, macOS arm64.
The exact capture time and 95 unchanged input hashes are in
[results.json](checked/results.json). All paths here are relative to this trial.

| Requested obligation | Delivered and verified | Evidence / limit |
| --- | --- | --- |
| Read planning, existing Lean/extractor/Horner/native semantics before building | Read `origin/project-planning:plans/lean-rewrite-checks.md`; existing pilot, polynomial acceptance fixtures, `_session._Read`, scalar verbs, checked Int128 helpers, and `evaluate_int` | Model preserves authored order and native descending Horner order; no claim of compiler verification |
| Exact checked Int64 authored success and value agreement | Universal `source_success_iff`, `horner_success_iff`, `successful_agreement_iff` | [Model](CheckedPolynomial.lean), [22 axiom audits](checked/lean-check.txt) |
| Proposed `-3037000499..3037000498` endpoints checked independently | Lean square-bound proof; Python `isqrt` plus recursive intermediate oracle; real native expression at endpoints and neighbors | [Math/bounds](checked/results.json), [oracle](checked/oracle.json), [native](checked/native-check.tsv) |
| Unconditional replacement can change success/failure | Source fails at `-3037000500` and `3037000499`, Horner/simplification succeed | Kernel-checked concrete theorem plus native results; [false equality rejected](checked/unrestricted-rejection.txt) |
| Both real native paths from the same phrase | `Session.evaluate[SOURCE]` with scalar Int noun and `CheckedPolynomial(SOURCE).evaluate_int(x)`; plus explicit simplified phrase | [Native source](native_checks.mojo), exact fixture in [phrases.mojo](phrases.mojo); public coefficients/source assertions |
| Source/export/model correspondence | Fresh unchanged exporter; strict decoder; independent ordered tree/vector fixture; generated checked tree and descending Horner correspondence theorems | [Actual artifact](checked/artifact.jsonl), [standalone proof](checked/Checked.lean); parser/exporter correctness is tested, not proved |
| Endpoints, adjacent failures, extrema, ordered intermediates | 39 distinct inputs; 7 paths/probes each; exact scalar dtype/shape on successes; first failure short-circuits | 273 comparisons. MIN left square and MAX first addition; separate left/right probes distinguish adjacent failures |
| Guard fallback failure preservation | Universal equality of modeled complete results and failure classes; native fallback result string equals source for all 39 cases | `guarded_eq_source`, `guard_preserves_failures`, `exported_guarded_equivalence`; full diagnostic equivalence is finite evidence only |
| False/unrestricted, axiom, unfinished-proof controls | False adjacent specialization rejected specifically as false by `decide`; unfinished proof, custom axiom and missing report rejected by audit | Four named controls in [results](checked/results.json); additional source scans reject unfinished/custom-axiom text |
| Keep native regression/diagnostics | Existing polynomial acceptance, checked-overflow and diagnostic checks passed | [polynomial-check.txt](checked/polynomial-check.txt); retains three known compiler warnings |
| Reproducibility and cleanup | One integrated command below; standalone commands and proof boundaries documented; exact inputs/fixture retained | Temp directories automatically removed; timeout kills subprocess group; no task-owned server/worktree/dependency installation |
| Bounded exclusive trial | All new files under `tests/trials/lean-checked-polynomial/`; no tracked edits outside it | No core changes, public features, dependency/config changes, optimizer changes, commits, pushes or delegation |

Replay from repository root:

```sh
pixi run python tests/trials/lean-checked-polynomial/check.py --record
```

The integrated run checks the exported pair, all proofs and audits, native paths,
independent oracle and existing polynomial regression before retaining evidence.
There is no timing/performance claim. See [README.md](README.md) for separate
proof/export/native commands and the precise diagnostic boundary.

Not verified: all Int64 inputs through native code, Linux execution, general
extractor/rewriter correctness, byte-for-byte diagnostic equality as a formal law,
allocation/OOM/exception identity, Float64 semantics or performance. Full core,
demo and package-smoke suites were skipped for this trial-only addition. The
existing polynomial native regression includes Float64 contract checks, which do
not extend the Lean integer result to floating point.

Exact new file inventory (18 files; no existing files edited):

```text
CheckedPolynomial.lean       checked model and 13 theorem audits
check.py                     integrated exporter/proof/native/oracle checker
correspondence.inc           checked interpretation and 3 bind-law audits
lean-toolchain               existing installed Lean pin
native_checks.mojo           real expression/Horner/guard/probe checks
phrases.mojo                 source, simplification and guard fixtures
README.md                    claims, commands, evidence and limitations
verification.md              this requirement ledger and file inventory
checked/Checked.lean         standalone generated model/exported-pair proof
checked/artifact.jsonl       real ordered tree and extracted coefficients
checked/fixture.tsv          replay input to the existing exporter
checked/inputs.txt           39 native Int64 inputs
checked/lean-check.txt       22 successful axiom reports
checked/native-check.tsv     native values and diagnostic strings
checked/oracle.json          expected results and ordered source traces
checked/polynomial-check.txt existing acceptance-trial output and warnings
checked/results.json         provenance, hashes, commands, control outcomes
checked/unrestricted-rejection.txt false specialization's checker rejection
```

Final reconciliation: independently rehashed all 95 recorded inputs and both
artifact/proof hashes; matched the 39 unique inputs to oracle/native rows; checked
all 18 file identities, local document links, whitespace and absence of generated
`.pyc`/`.olean`/`.ilean` scratch files. Both standalone Lean commands above returned
exit 0 in the initial capture at `99c4208`. The replay at `9de33a0` reproduced
the proofs, controls and native outputs. Its receipt records the new capture time,
base commit and checker digest. Compiler diagnostics use repository-relative paths.
