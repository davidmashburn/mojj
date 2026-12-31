# When selecting results loses the operation

**Keep numeric selectors. Trial lazy choice separately.** A list of verbs earns
its keep when a program rearranges the operations themselves and reuses the
result in different roles. There is a small working example of the distinction.
I found demand for lazy branches in two experimental readers, but no comparable
application for that second use of a list. Confidence in deferral is moderate.

## Same answers, different forks

Number four operations from zero. They are `right`, `plus`, `square` and
`3 bind gather`. Choose three IDs, allowing repetitions. Apply each selected
operation to 3, then reuse the same selection as a fork on 3.

| IDs | Applied separately | As a fork | Result |
| --- | --- | --- | --- |
| `2 0 2` | `9 3 9` | `square right square` | 9 |
| `2 1 2` | `9 3 9` | `square plus square` | 18 |

Both middle operations return 3 on one argument. On two arguments one
keeps the right square and one adds both. No function of the three **answers
alone** can recover both forks. The bundled J 9.6.3 [control](control.ijs)
actually gathers a gerund, then evokes it both ways. Selecting just arm zero
returns 3. Selecting arm three or applying the entire collection raises
index error 6.

The counterexample has a cheap counterproposal. **Keep the IDs too.** For
these two patterns and small integers the following ordinary Mojj sentences
encode both consumers. The first table omits the known unused fourth arm.
The second knows both outer positions are square.

```text
ids gather (right append plus laminate square) data
(1 gather ids) gather (square laminate (square plus square)) data
```

This specialization would need changing for a different menu. Both candidate
fork results must be safe, including the unused addition. A less specialized
alternative is a fixed menu of compiled verbs with an integer selector.
[The probe](trial.mojo) models that dispatch in Mojo, validating all indices
first with Mojj gather and calling only the requested arms in order. It handles
an empty request by declaring Int scalar results in advance. No callable nouns,
parser changes or inference of an empty result's type are assumed.

## When evaluation order matters

A fork calls both arms before its middle verb (`src/mojj/verbs.mojo`, `Fork`).
Gather then selects from **already assembled** data. Three discriminators
for a proposed selector are below.

| Input and selection | Assemble then gather | Evaluate only the chosen arm |
| --- | --- | --- |
| 3, IDs `2 0 2` from all four, or no IDs | Out-of-range fourth arm | `9 3 9` or empty Int vector |
| `2 3 4`, choose `behead` from `right laminate behead` | `3 4 0` | `3 4` |
| Int 3, choose `right` from `right laminate (plus bind 0.5)` | Float64 3 | Int 3 |

Sometimes dispatch collapses into data. For a three-item vector and choice 0 or 1,
`(choice gather 0 3) gather data` selects the first or fourth item and fails
only for choice 1. For unrelated operations such as sum and fourth item,
[the CLI workaround](guard.mojj) uses two filtered singleton worklists.
It needs a validated 0/1 selector and updates a binding. It cannot be dropped
into a verb train. Literal `repeat 0` skips an operation, but the parser
requires a literal count for both `repeat` and `^:` (`_syntax.mojo`, lines
1719–1725). A zero count returns the input, a narrower contract.

## Evidence of demand

At `a65aa6b`, 17 of 147 tracked `.mojj` files contain `gather` followed on the
same line by `append`, `laminate` or `stitch`. All are primitive-basis trials.
This screen has false positives and misses named helpers. For example,
`selection.mojj` picks a signed unit or the original atom and `entropy.mojj`
chooses among logarithm formulas. These use fixed alternatives.
`examples/algorithms/adam.mojj` gathers state rows and repeats a fixed step.

Both existing `tests/trials/word-functions/{adaptive,adaptive-ode}/compare.py`
suites passed. They compare experimental **Python** readers with structured
alternatives. The ODE check at lines 144–149 deliberately makes the unchosen
arm recurse on the same state. With a finished interval the reader returns
within its 20-node budget without attempting a step. That motivates lazy
binary choice or a loop. It does not exercise permutation or reuse as a fork.

Revisit if a real program supplies runtime order and repeated IDs, then uses
the same selection under multiple consumers and pays for duplicated dispatch
tables. Compare against retaining IDs and a closed menu first. Test invalid
indices, valence errors, empty requests and mixed outputs independently.
No human preference, optimization benefit or general impossibility is claimed.

## Replay

From the planning worktree, run `bash research/selection/run.sh /absolute/path/to/mojj`.
The script archives the pinned source, uses the checkout's installed Pixi
environment and optionally runs the bundled J console. The full replay passed
with Mojo 1.1.0 at `-O 1`, both Python suites and J 9.6.3. The native probe
passed 30 value or error checks and four parser rejection checks. The compiled expressions ran
with phrase optimization off and on. The two guards used the CLI's own
lowering at the default setting and returned Int 9 and an out-of-range
error respectively. The probe did not drive a live CLI.
