# S4 sparse graph pullback verification

The final checker ran at 2026-12-11T08:01:11.640301+00:00 on Darwin/arm64. Both native
builds used the published sources at `5a77274` with the five trial files added.
The candidate imports the shipped CSR matvec from `src` and
the preceding forward trial's transport helpers. No package, grammar, source,
dependency or existing test files changed.

| Component | Observed version |
| --- | --- |
| Mojo | `1.1.0 (8189361e)` |
| Pixi | `0.81.0` |
| Python | `3.13.11` |
| NumPy / SciPy | `2.5.5` / `1.18.0` |

Both native builds and the pinned offline Python checker passed. The initial
capture used base `8c0b03b`. The replay resolved the checker filename before
recording its repository-relative path, so a macOS temporary directory reached
through a symbolic link produces the same source inventory. Both builds
reproduced every fixture result and control from the initial capture.
[result.json](result.json) contains the final stdout and five source hashes.

## Observed outcomes

Counts below are **per build**, not distinct coverage added across builds.

| Build | Valid cases | Rejections | Exact forward values | Exact pullback values | Adjoint identities | Finite-difference coordinates |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Default | 20 | 26 | 271 | 286 | 20 | 57 |
| `--fp-mode contract=off` | 20 | 26 | 271 | 286 | 20 | 57 |

Both builds also passed exact updated-feature/updated-forward comparisons,
complete transpose layout checks, and native ownership checks for all 20 valid
cases. Fourteen training steps strictly lowered loss. Six zero-gradient cases
(zero channels, edgeless graph, zero sources, zero targets, two zero-node cases)
preserved features and loss exactly. The square fixture's loss was
`134 -> 121.0606689453125` at learning rate `1/64`.

| Scenario / steps | Expected result | Observed result |
| --- | --- | --- |
| Forward then pull back the literal square graph and signed three-channel seed | Previous hand forward table; new hand reverse table; match independent edges and SciPy | PASS, all Float64 bits match. Duplicate source 3 contributes twice; source 1 receives gradient despite its empty target row. |
| Apply both rectangular graphs, `(targets, sources) = (5, 7)` and `(7, 5)` | Forward `(targets, 3)`, pullback `(sources, 3)`; no axis swap | PASS, both shapes and every value match. |
| Compute `<native Y, G>` and `<X, native dX>` on each valid fixture | Exact adjoint identity | PASS, 20 identities; empty dimensions retain explicit shape metadata. |
| Perturb every feature coordinate by `+/-1/128` in an edge-only squared-error loss | Central difference equals native gradient | PASS, all 57 coordinates across square and rectangular fixtures; no tolerance needed for these dyadic probes. |
| Recompute loss residual in native training, update X, then run forward again | Exact edge/SciPy update and updated prediction; loss decreases for nonzero gradients | PASS, 14 decreases and 6 zero-gradient cases unchanged. |
| Run native forward with G as features on the square graph (wrong `A G`) | Disagree with `A.T G` and fail original adjoint identity | PASS negative control: 15 unequal values; correct inner product `128`, wrong `-56`. |
| Reverse edge storage, negate/reorder/select channels, retain an explicit zero and ignored trailing storage | Preserve the specified edge contributions and exact owned transpose layout | PASS; duplicates/zero entries remain stored; invalid trailing index is ignored. |
| Change seeds at empty targets; change isolated source features | No change to source gradients; no change to forward outputs, respectively | PASS, directly compared native results with the base case. |
| Edgeless graph, no sources/targets/nodes, and zero-width channels | Correct zero or empty shaped results; unchanged features when gradient is zero | PASS. Nonzero loss at unreachable targets is allowed. |
| Send 26 invalid shape/storage/CSR cases, including zero-channel cases | Reject before indexing/scattering malformed CSR; reject inconsistent feature/seed/target buffers | PASS with expected error categories. Invalid CSR is excluded from SciPy multiplication. |
| Repeat native calls; mutate one result, original CSR arrays, then features/seeds/targets | Inputs remain bit-preserved after ordinary calls; results are independent; transpose is an owned snapshot | PASS, including all three original CSR arrays mutated after snapshot creation and earlier native results checked after later input mutations. |

Python fixture bytes and SciPy input arrays were also preserved, with SciPy
forward/pullback results checked for memory independence. These checks concern
copied subprocess fixtures, not a Python/Mojo shared-buffer interface.

## Assessment and limits

Confidence is **high for these finite fixtures**: independent edge accumulation,
hand tables, pinned SciPy, native adjoint identities and independent loss finite
differences agree in both builds. This would change on a failing independent
fixture or reproduction with the recorded source/toolchain. Confidence is
**moderate in the API conclusion**: this caller needs the transpose action but
is expressible with the existing matvec and a local owned CSR snapshot. Another
caller or measured layout/reuse costs could justify a public extension. Snapshot
coherency remains the caller's responsibility; rebuilding after graph changes,
public caching/ownership and a batched API are not decided here.

No broad test, demo or package suites ran. No speed, allocation, peak-memory,
large-graph, arbitrary floating-point/nonfinite, Linux, installed-package,
complex-adjoint, graph-weight-gradient or automatic-differentiation claims were
verified. Only the bounded native caller and pinned oracles were exercised.
Temporary binaries/logs were removed after the retained JSON and source hashes
were checked.
