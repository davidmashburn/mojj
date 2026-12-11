# A hard-routed two-expert prediction

The data-dependent-graph question in `9d6b4c2:plans/polynomial-phrases.md`
does not require a dynamic graph or grammar extension for this caller.
The Mojo host selects one of two statically compiled `ArrayGrad` sentences
from the current input, then invokes that sentence's published pullback.
This establishes a bounded composition path, not general dynamic-graph support.

Before implementation, the inspected precedents were
[`docs/AUTODIFF.md`](../../../docs/AUTODIFF.md), the native
[`xor-network` trial](../xor-network/xor.mojo), the imported
[`XOR example`](../../../examples/algorithms/xor/README.md), and the
[`array-pullback-rule` trial](../array-pullback-rule/README.md).
XOR already checks static NN gradients and training; the latter trial supplies
a custom backward rule. This trial adds host routing of existing rules, with
no custom derivative, training loop, new API, grammar, dependency, or framework.

## Caller and derivative contract

[`trial.mojo`](trial.mojo) predicts one scalar with two one-unit tanh experts:

```text
expert = left if x < 0 else right       # ties, including -0.0, select right
h      = tanh(weight[expert] * x + bias[expert])
y      = scale * h + offset
```

All seven bindings are finite Float64 scalars. Each expert has its own weight
and bias; `scale` and `offset` are shared. `Left` and `Right` are fixed
compile-time `jj.ArrayGrad` types, each with one readable forward sentence.
No graph is constructed, traced, or recompiled when data change.

The host owns the fixed zero threshold, tie policy, dispatch, binding updates,
and explicit zero padding for inactive exclusive parameters. Raw `ArrayGrad`
results omit the two unreferenced expert names; the trial verifies those
lookups fail before testing the caller's seven-entry result. Mojj evaluates
and differentiates the selected numerical sentence with the current bindings.
Both parameter and input derivatives come from its actual `pullback`.
The host supplies a scalar `jj.Noun(seed)` and reselects on every forward and
pullback call. A caller using delayed backward evaluation would also have to
retain its corresponding bindings/route; this trial does no such caching.

For seed `s`, the result is the derivative of `s*y` within the active region.
The independently written scalar reference uses libm `tanh`, without Mojj
evaluation or the host selector, and computes:

```text
q                  = s * scale * (1 - h*h)
dx                 = q * active_weight
d(active_weight)   = q * x
d(active_bias)     = q
d(inactive_weight) = d(inactive_bias) = 0
d(scale)           = s * h
d(offset)          = s
```

Shared parameters receive the active expert's contribution once. They do not
receive a second contribution from the inactive expert. Away from zero, the
router is locally constant, so these are derivatives of the routed prediction,
including with respect to `x`. At the switch, `pullback` means only the
tie-selected branch's VJP; it does not claim a derivative of the host predicate
or a two-sided derivative of the complete prediction.

## Checks and controls

The initial fixture is `left_weight=-0.5`, `left_bias=0.25`,
`right_weight=1`, `right_bias=-0.125`, `scale=1.5`, `offset=-0.25`.
The same bindings and compiled branches are reused in this order:

| Input | Expected route | Prediction |
| ---: | --- | ---: |
| -1 | left | 0.702723428580931 |
| 0.75 | right | 0.5818995835240734 |
| -0.5 | left | -0.22636171429046548 |
| 1.25 | right | -0.09658786794500729 |

Before the last two rows, rebind `left_weight=-1`, `right_weight=0.5`,
`scale=-0.75`, and `offset=0.25`. This checks both fresh routing and fresh
numerical intermediates. Every row uses seeds `1.25` and `-0.75`, checking
all seven gradient entries: **56 scalar derivative comparisons** against both
the analytic reference and centered finite differences of the actual routed
prediction. Each perturbation uses `epsilon=1e-5`; assertions ensure it stays
within the same route. Scalar Float64 results and exact inactive zeros are
required. Analytic values/gradients must agree within `2e-12`; the maximum
finite-difference gradient error must be at most `2e-9`.

Two deliberately incorrect controls must be rejected:

- Force the left sentence at `x=0.75`, modeling a stale route after rebinding.
  Its forward value differs by more than `0.1`; its padded gradient disagrees
  by more than `0.1` with both the analytic answer and finite differences of
  the correctly routed caller.
- Keep the correct forward route but replace the requested negative seed with
  `1.0`. Forward checks pass; both gradient references reject the result by
  more than `0.1`.

For the switch probe, reset the original fixture, set both expert biases to
zero, and use `x=0`. The prediction is continuous at `y=-0.25`. The explicit
tie rule selects right and its pullback gives `dx=1.5`, inactive left bias
gradient `0`, and active right bias gradient `1.5`. The exact limiting input
slopes are nevertheless **-0.75 from the left and 1.5 from the right**.
At `h=1e-4` and `1e-5`, the trial checks one-sided differences against those
slopes and the centered difference against `0.375`, all within `1e-8`.
Thus even a converging centered difference need not be a derivative at a
switch. A tie-selected branch VJP is an explicit backward policy; changing
tie selection, choosing another generalized derivative, or rejecting such
inputs needs a separate contract. Dynamic graph construction would not resolve
this mathematical ambiguity.

## Reproduce

Run from the repository root using the already available Pixi environment and
the repository's pinned **Mojo 1.1.0**. This activation also works from a Git
worktree, reusing the primary checkout's environment without installing or
updating anything. Every source path below is repository-relative:

```sh
(
  set -e
  mojj_primary="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"
  eval "$(pixi shell-hook --as-is --shell zsh --manifest-path "$mojj_primary/pixi.toml")"
  mojo --version
  mojo run --fp-mode contract=off -I src tests/trials/conditional-gradient/trial.mojo
  mojo run -I src tests/trials/conditional-gradient/trial.mojo
  mojo run --fp-mode contract=off -I src tests/test_array_grad.mojo
)
```

The executable checks depend only on `src/mojj` and Mojo's standard library.
They do not read the planning branch or require Python, NumPy, a wheel build,
network access, or an external data source.

## Recorded results and limits

**PASS, exit 0 for all three native commands**, on macOS 27.2.1 arm64 with
Mojo `1.1.0 (8189361e)`, captured on **2026-12-11 UTC**. The source revision was
`8c0b03bce4c32a23713c2aa05ac36a23cbc076f3`, with changes confined to this new
trial directory. The tested `trial.mojo` SHA-256 was
`29c3063b5f724792882048866c1670bceae3eef29b35b659fe6dc6b31ca2e418`.
The numerical stdout is retained in [`results.txt`](results.txt). A second run
against published revision `5a77274` reproduced all 14 lines in each mode.

| Check | `contract=off` | Default floating-point mode |
| --- | ---: | ---: |
| Analytic values and all 56 signed derivatives, tolerance `2e-12` | PASS | PASS |
| Maximum absolute finite-difference gradient error | 2.1289192631002152e-11 | 2.3454571618231057e-11 |
| Raw omissions, exact inactive zeros, shared derivatives, rebinding | PASS | PASS |
| Wrong-route maximum analytic gradient discrepancy | 1.3327732276258328 | 1.3327732276258328 |
| Wrong-seed maximum analytic gradient discrepancy | 1.8176002634212187 | 1.8176002634212187 |
| Tie selection and unequal one-sided switch slopes | PASS | PASS |

The existing `tests/test_array_grad.mojo` also passed with `contract=off`.
Compilation emitted the existing unreachable-code warnings in
`src/mojj/strings.mojo`; no library changes were made to suppress them.
Scratch compiler logs were removed after retaining the numerical results;
no disposable executable or new environment is retained.

Confidence is **high for this finite scalar caller**: independently computed
values and gradients, finite differences away from switching, both signed
seeds, parameter/input rebinding, and failing controls support the result.
A mismatch in those checks or a change to the published pullback/binding
contract would change that assessment. This does not establish derivatives of
trainable routing decisions, arbitrary dynamic topology, loops, batched routing,
new primitives, or performance gains. Source imports were tested; packaged
imports, other platforms, training/convergence, and the full test/demo/package
smoke suite were not run. Those broader checks are outside this isolated trial.
