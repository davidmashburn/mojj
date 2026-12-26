# Why a fused right fold gives the same answer

The [Lean model](MappedFold.lean) compares two ways to evaluate a mapped
reduction. One maps a whole list, then inserts a binary operation between
its items with right grouping. The other scans the input backwards and
maps each item just before using it. Both seed a nonempty reduction with
its last mapped item. Only an empty input uses the empty-case value.

`materialize_eq_reverse_scan` proves the two results agree for every finite
list, pure total map and ordered binary operation. It needs no associativity,
commutativity or identity law. For example, the file checks that reducing
`[10, 3, 1]` with subtraction gives `10 - (3 - 1) = 8`.
`finalized_materialize_eq_reverse_scan` allows any shared final operation on
the input length and total, including the division for a mean.

## Check the proof

From this directory with the pinned Lean 4.36.0 toolchain installed, run

```sh
lean MappedFold.lean
```

The file imports only Lean's `Init`. Its ten axiom reports show four
axiom-free results. The others use only `propext` or `Quot.sound` or both.

## What the model assumes

The list elements can represent exact Float64 bit patterns, including
signed zeros and NaN payloads. The map must produce the same rounded bits
in both evaluations. Compare the [rounding fence](../../../src/mojj/_float64.mojo)
and [reverse loop](../../../src/mojj/_optimizer.mojo) with the Float64
vector case of [Insert](../../../src/mojj/verbs.mojo). A throwing map could
change which error appears first when evaluated in reverse.

The [expression evaluator](../../../src/mojj/strings.mojo) can replay the
original phrase when a NaN makes the choice of payload observable.
`replay_eq_reference` proves this guard works **if every unflagged result
agrees with the reference**. Native differential tests check that premise
on concrete inputs. The proof covers the list model. It leaves the actual
floating-point operations, guard selection, pointer bounds and Mojo/LLVM
code generation outside its scope.
