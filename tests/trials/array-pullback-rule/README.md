# Supply a row-logsumexp reverse rule

This is a local experiment for the custom-backward-rule follow-up in
`origin/project-planning:plans/polynomial-phrases.md` at `9d6b4c2`, “An array
derivative trial.” It uses the public `ArrayGrad.pullback`, not a replacement autodiff
engine. No library, grammar, dependencies, or public API change is required.

Run from the repository root with the pinned Mojo 1.1.0 environment:

```sh
pixi run python3 tests/trials/array-pullback-rule/check.py
```

The stdlib-only Python driver runs the native Mojo trial with contraction off
and with default floating point settings, then checks an expected compile
failure. It retains logs and a timestamped toolchain/revision/source-hash receipt
under `evidence/`. Each subprocess has a 180-second timeout. To run just the
positive trial:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/trials/array-pullback-rule/trial.mojo
```

## The operation and its caller

The existing sentence is `(x matmul weights) (plus rank 1) bias`, with input
`x[4,2]`, `weights[2,3]`, and shared `bias[3]`. All dimensions differ to expose
axis mistakes. The logits are exactly these binary fractions:

```text
[[-0.375,   0.5,    1.375 ],
 [-0.3125,  0.5625, -0.3125],
 [ 1.0,    -1.875,  1.75  ],
 [-0.375,   0.5625,  0.75  ]]
```

For each row, `l_i = log(sum_j exp(z_ij))` is evaluated by the real existing
`scipy_special_logsumexp(z, 1)`. The trial-local `RowLogSumExp[reverse]` pairs
that forward operation with a compile-time supplied Mojo function. Its correct
rule calls the existing stable `scipy_special_softmax(z, 1)`:

```text
p_ij = exp(z_ij) / sum_k exp(z_ik)
dz_ij = seed_i * p_ij
```

The signed, nonuniform seed is `[1.25, -0.75, 0.5, -1.5]`. The actual
`ArrayGrad` logits graph then receives `dz` through `Logits.pullback(env, dz)`
and returns named gradients for **x, weights, and bias**. Independent scalar
loops check `dx = dz Wᵀ`, `dW = Xᵀ dz`, and `db = sum_rows(dz)`. The reference
uses ordinary unshifted scalar libm `exp`/`log` on this small fixture, neither
scientific helpers nor `ArrayGrad`. It also checks the forward row values and
logit cotangents before testing the whole composition.

A concrete multiclass caller forms row log-probabilities `z - row_lse(z)` and
the weighted class loss
`sum_i weight_i * (row_lse(z_i) - z_i,label_i)` for labels `[2,0,1,2]` and
positive weights `[0.75,1.25,0.5,1.5]`. The caller subtracts the selected-logit
cotangent **in addition to** applying the supplied logsumexp rule. Its logit
cotangent is `weight_i * (p_ij - 1[j == label_i])`; rows sum to zero. The
log-probabilities also agree with the existing `scipy_special_log_softmax`.
This caller is a fixed small example, not a classifier abstraction or trainer.

## Contract and checks

The local pair accepts valid owned Float64 nouns: nonempty rank-2 logits,
`abs(logit) <= 10000`, and a rank-1 row seed with `abs(seed) <= 16`. All atoms
must be finite. The returned cotangent must be finite Float64 and have the
logits' exact shape. These checks deliberately narrow the general scientific
helpers' domains. Integer coercion, empty axes, NaN and infinity derivatives,
unbounded values, malformed internal noun storage, and other axes/ranks are
outside this experiment. The affine/reference/class callers use only the fixed
4×2×3 fixture and nearby finite-difference/rebinding inputs; the rule's matrix
shape contract does not make those callers general-purpose.

The native checks cover:

- Every one of 17 input/weight/bias atoms against centered finite differences
  (`h = 1e-5`, absolute tolerance `2e-9`) for both the signed row objective and
  weighted class loss. Scalar references use absolute tolerance `2e-12`.
- Rule and full-graph seed linearity for `a - 2b`, exact zero seeds, and row sums.
- Row shifts `[1024,-1024,4096,-4096]`, which would overflow naive exponentials:
  forward values shift correctly, cotangents stay invariant, and normalized
  log-probabilities remain stable. Single-class rows preserve their seeds.
- Repeated calls, independent returned buffers, unchanged inputs and seeds,
  and rebinding each of x, weights and bias before another reverse call.
- Rejection of wrong dtype/rank, empty row/class axes, wrong seed shape/count,
  nonfinite/out-of-bound input values, and wrong-shaped/nonfinite rule outputs.
  The real upstream `ArrayGrad.pullback` also rejects a row-shaped seed where
  the logits matrix seed is required.
- A deliberately incorrect uniform rule with the same shape, row sums,
  linearity and shift invariance. It passes the adapter's representation checks
  but must disagree with the independent reference and fail the same finite
  difference check. Invariants alone do not establish a correct derivative.

## What this establishes

Users can already write a Mojo wrapper around a scientific operation, supply
its reverse function explicitly, compose loss branches themselves, and feed
the resulting array cotangent into a supported `ArrayGrad` graph. Existing
matrix multiplication and shared-bias rules handle the named upstream inputs.
Each call reevaluates the current logits; the local pair saves no tape or
cached probabilities, and changing a binding affects the next call.

The trust boundary is the author's assertion that the supplied function is
the forward operation's transposed Jacobian on the stated domain. Shape and
finiteness checks cannot prove that assertion. The independent references,
finite differences, and intentionally wrong rule provide evidence for this
particular rule and caller; they are not a proof over every accepted Float64
input or of machine-rounding derivatives.

This is **manual composition at a graph boundary**, not registration inside
`ArrayGrad`. `unsupported.mojo` intentionally attempts to put
`scipy_special_logsumexp axis 1` directly in an `ArrayGrad` sentence and must
fail compilation with “no array gradient rule for monad.” First-class support
would need an explicit way to associate a forward node with its supplied
reverse rule and domain, then have the parser/compiler's reverse traversal
resolve and invoke it. Handling saved intermediates, shared nodes, and composed
loss branches automatically would remain library work. The local pair does
not add expression-tree metadata or let a Python/Mojj phrase register a rule.

No training run, neural-network framework, higher-order derivatives,
data-dependent graph, optimizer, timing, allocation, or performance comparison
is included. Repository-wide tests, demo and package smoke checks are excluded
because only this trial directory changes.

## Recorded verification

The recorded run used the pinned local Pixi environment on macOS arm64 with
Mojo 1.1.0 (`8189361e`). The receipt identifies the checkout revision.
Run from the repository root with `pixi run --frozen python3
tests/trials/array-pullback-rule/check.py`.

| Check | `contract=off` | Default mode |
| --- | ---: | ---: |
| Signed row objective, max absolute finite-difference error over 17 atoms | 4.89e-11 | 4.89e-11 |
| Weighted class loss, max absolute finite-difference error over 17 atoms | 1.08e-10 | 6.39e-11 |
| Reference, domain/shape, shifts, linearity, ownership/rebinding checks | PASS | PASS |
| Wrong-rule rejection by reference and finite differences | PASS | PASS |

The signed row objective was `0.22391693649550293`; weighted class loss was
`5.36545899568323`. The uniform wrong rule's largest named-gradient discrepancy
was `0.5743313238664063`. The direct-in-sentence probe failed with the expected
missing-rule diagnostic, so its negative test passed. Compilation also emits
existing `src/mojj/strings.mojo` unreachable-code warnings.

The source fingerprints, repository-relative commands, exit codes, toolchain, platform,
and capture time are in [`evidence/results.json`](evidence/results.json).
Retained output is in [`contract-off.log`](evidence/contract-off.log),
[`default-mode.log`](evidence/default-mode.log), and the expected failure
[`unsupported.log`](evidence/unsupported.log). The wrapper and trial hashes in
the receipt identify the tested uncommitted code; the Git revision alone does
not include these files. No transient executables or new environments are kept.

Confidence is high for the tested finite fixture and manual composition path.
A counterexample within the stated domain, a failed independent gradient
comparison, or a changed public pullback/helper contract would require revising
that assessment. Other operating systems, packaged imports, and the full
accepted matrix domain were not exhaustively tested.
