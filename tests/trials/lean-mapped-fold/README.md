# Why composed maps and a fused right fold give the same answer

The [Lean model](MappedFold.lean) compares materialized, rounded elementwise
maps followed by a right insert with a fused reverse scan. Both seed a
nonempty reduction with its last mapped item. Only an empty input uses
the empty-case value.

`materialize_eq_reverse_scan` proves the results agree for every finite
list, pure total map and ordered binary operation. It needs no associativity,
commutativity or identity law. For example, reducing `[10, 3, 1]` with
subtraction gives `10 - (3 - 1) = 8`.
`finalized_materialize_eq_reverse_scan` allows any shared final operation on
the input length and total, including the division for a mean.

## Multiple maps and written composition trees

`MapTree` models a typed tree of `COMPOSE` nodes and unary map leaves. Every
`RoundedStage` contains its operation and its own rounding function. A leaf
can change its output type. Adjacent types must match. A `COMPOSE` node
means applying its inner subtree before its outer subtree, with no extra
operation or rounding at the composition node.

The reference `MapTree.materialize` evaluates each leaf over the whole list
before the next leaf starts. `MapTree.stages` flattens the tree into a typed
execution-order sequence, visiting inner stages first, as `_fold_stages`
does. `StageSeq.apply` runs that sequence on one item, preserving each
operation and rounding boundary.

`MapTree.materialize_eq_stages_map` proves these evaluations agree for every
tree and input list. Both children may themselves be composition trees, so
the theorem covers arbitrary written association. The separate
`MapTree.materialize_compose_assoc` states associativity of pure whole-result
composition. Neither result moves or reassociates arithmetic or rounding.

`materialized_tree_eq_fused_scan` combines that compositional bridge with the
existing reduction theorem. It equates the materialized tree followed by a
right insert and finalizer with the flattened per-item reverse scan and the
same finalizer. The finalizer has type `Nat → β → γ`, so its output may have
a different type or shape. It can include mean division and any remaining
pure outer verbs. Two checked examples use three stages, type changes,
nonidentity rounding, both tree associations, and nonassociative subtraction.

## Check the proof

From this directory with the pinned Lean 4.36.0 toolchain installed, run

```sh
set -e
proofs="$(mktemp -d)"
export LEAN_PATH="$proofs"
lean -o "$proofs/MappedFold.olean" MappedFold.lean
lean -o "$proofs/PairwiseReplay.olean" PairwiseReplay.lean
lean ComposedPairwise.lean
```

The two base files import only Lean's `Init`. The third imports both base files. The fourteen axiom reports for
`MappedFold.lean` show six axiom-free results. The others use only
`propext` or `Quot.sound` or both.
There are no proof holes or custom axioms.

## Connection to the implementation

Each part of the model has a counterpart in the implementation.

| Model | Production obligation |
| --- | --- |
| `MapTree.compose` | [`_fold_stages`](../../../src/mojj/_optimizer.mojo) flattens only whole-result `COMPOSE` nodes, in inner-before-outer order. |
| Typed leaves and `StageSeq` | `_fold_map` selects callable total Float64 monads, and `_fold_plan` preserves their execution order and rejects unsupported calls. |
| `RoundedStage.apply` | `_mapped_value` and the [`rounding fence`](../../../src/mojj/_float64.mojo) reproduce each separately materialized primitive's exact result. |
| `reverseAccumulator` | `_fold_mapped_values` preserves right insertion, the last-item seed and empty-input behavior. |
| Arbitrary finalizer | Optional mean division and [`_finish_fold`](../../../src/mojj/strings.mojo) apply the same remaining verbs in order. |

The theorem covers every typed map tree. Correct construction of the tree
by the Mojo parser and selector remains a separate obligation. Rank, atop
and forks stay intact. The selected maps currently use Float64 throughout.

List elements can represent exact Float64 bit patterns, including signed zeros
and NaN payloads. The operation and rounding functions are arbitrary pure total
functions, but must be the same in both evaluations. Both sides must retain
all intermediate roundings. A throwing or
stateful map could expose the changed evaluation order.

For centering or dyadic subtraction, instantiate the input with the result of
a shared pure preparation, or use paired inputs and a rounded subtraction
leaf after shape validation. No separate theorem here proves the center's
computation, zip lengths, scalar broadcasting or the selector's shape checks.

The expression evaluator can replay the original phrase when a NaN makes a
payload difference observable. `replay_eq_reference` proves this guard works
**if every unflagged result agrees with the reference**. The guard must be
applied before outer verbs that could hide the NaN. Native differential tests
check that premise on concrete inputs. The theorem assumes it. Actual
floating-point operations, guard selection, pointer bounds, allocation,
exceptions and Mojo/LLVM code generation remain outside the proof.

## Why a pairwise sum sometimes needs replay

The [pairwise model](PairwiseReplay.lean) asks a different question.
Suppose two additions of NaNs can each return **either** operand's quieted
NaN bits. Can we still use a lazy mapped sum in place of the eager one?

Keep the same tree of rounded additions, including its signed zero seeds.
Two executions agree on every numeric result and on whether the result
is a NaN. If the sum is a NaN, its bits come from a mapped input.
So it suffices to scan the mapped inputs and check that every NaN agrees
with the observed result after quieting, including the sign. With two
different identities, even a two-input sum permits unequal answers.
The file checks examples where only the sign or only the payload differs.

`eager_lazy_guarded` proves agreement whenever that check passes, including
after a mean's final division. `replay_eq_reference` adds the fallback for
a failed check. The proof uses the same UInt64 masks as the Mojo guard. It shows that
a scan covering every input suffices, even if the scan and the tree visit
inputs in different orders. The thirteen axiom reports show six axiom-free
results, including `guarded_agreement`. The others use only `propext` and `Quot.sound`.

For [squared values](../../../src/mojj/_mapped_numpy_sum.mojo), adding
non-NaNs cannot create a NaN because all squares are nonnegative.
The model assumes that both paths use identical rounded leaves and the
[same tree](../../../src/mojj/_pairwise_sum.mojo), that NaN propagation
chooses an operand, and that division by a positive count preserves quiet
NaN bits. Empty means use a shared NaN. The model doesn't establish these
assumptions for a particular compiler or processor. The
[native tests](../../test_composed_folds.mojo) exercise the scan and compare
the resulting Float64 bits with eager evaluation.

## From written maps to a guarded pairwise result

[ComposedPairwise.lean](ComposedPairwise.lean) connects the two models.
For a phrase such as `sqrt of numpy.mean of square of halve`, the written
path builds the entire array of halves and then the array of squares.
The fused path reads one input index and performs both rounded steps
as the sum needs them. Each index has type `Fin xs.length`, so both paths
read the same finite input. The proof works for any typed map tree ending
in UInt64 bit patterns.

1. `same_inputs` proves that each indexed result equals the corresponding
   entry in the fully materialized array.
2. `scan_suffices` proves that scanning all those indices with the bit masks
   covers every leaf the reduction tree can read. Numeric results skip the scan.
3. `composed_replay` proves that accepting the candidate or replaying the
   eager result gives the same answer after any shared pure outer operation.
   The two evaluation witnesses can choose different NaNs at each merge.

All three axiom reports list only `propext` and `Quot.sound`. The shared tree
and arithmetic assumptions above still apply. The theorem allows any
in-bounds tree, including repeated indices. It does not check that the
compiler chose the correct NumPy tree, that the selected final map rules
out opposite infinities, or that the emitted code implements each rounding
step. The [native tests](../../test_composed_folds.mojo) compare the two
evaluators on named inputs, different associations, empty axes, overflow
and conflicting NaNs.
