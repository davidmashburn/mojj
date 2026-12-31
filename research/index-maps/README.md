# From array phrases to source offsets

The two ways of reversing rows give **the same symbolic map**. One
computes row and column numbers. The other asks for positions on a
signed shape. A small interpreter also derived the diagonal and
transpose, then composed reversal with transpose without a rule for
any of those algorithms.

Let A be the flattened R × C input in row-major order. The output
offset k starts at zero and stops before the product of the output
dimensions. At zero volume there is no k and no division to perform.

| Input body | Shape | Source atom |
| --- | --- | --- |
| [Diagonal](https://github.com/davidmashburn/mojj/blob/a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e/tests/trials/primitive-basis/diagonal-gather.mojj) | [min(R,C)] | `A[k + k*C]` |
| [Row arithmetic](https://github.com/davidmashburn/mojj/blob/a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e/tests/trials/primitive-basis/reverse-2d.mojj) and [signed shape](https://github.com/davidmashburn/mojj/blob/a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e/tests/trials/primitive-basis/reverse-leading.mojj) | [R,C] | `A[(R - 1 - floor(k/C))*C + k%C]` |
| [Transpose](https://github.com/davidmashburn/mojj/blob/a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e/tests/trials/primitive-basis/transpose.mojj) | [C,R] | `A[(k%R)*C + floor(k/R)]` |
| Reverse rows, then transpose | [C,R] | Set `u = (k%R)*C + floor(k/R)`. Read `A[(R - 1 - floor(u/C))*C + u%C]`. |

The last row is the held-out composition. Read it backwards from output
to input. Transpose selects offset u in the reversed matrix. Reversal
selects the original atom for u. For a 2 × 3 input with rows `1 2 3`
and `11 12 13`, the resulting rows are `11 1`, `12 2` and `13 3`.

## What was run

1. [The driver](trial.py) takes the initial definitions and first example
   block from each file, replaces the example input and expands aliases
   with the pinned prompt code. [Native Mojo](probe.mojo) runs those
   assignments with `Session` and `evaluate[phrase, False]` to select
   the written tree. A second pass exports the actual parser's nodes.
2. [The model](model.py) interprets those nodes over shape tuples and
   per-element expressions. Shape reversal reverses a tuple. Signed
   iota decodes mixed-radix digits and reflects negative axes. Gather
   substitutes the requested offset for k. Reshape requires a matching
   symbolic volume. The display names the longest repeated expression.
3. For each dimension from 0 through 6 the independent oracle uses
   labeled rows, equal-coordinate filtering, Python row reversal and
   column iteration. It compares shapes and every label against both
   native results and predicted addresses. All **245 cases** passed,
   including **1,855 offsets** and 65 empty outputs. Both reverse
   expressions were structurally identical before evaluating dimensions.

## Where a formula can mislead

**Keep eager scalar checks.** Both the model and native diagonal produce
an empty vector on `[0, Int.MAX]` and `[Int.MAX, 0]`. Changing the address
to `k * (1 + C)` makes the scalar addition overflow on the first shape,
even without a single address to evaluate. The native probe uses the
existing `EAGER_STRIDE` counterexample and checks the addition diagnostic.
The model records scalar checks separately from element expressions.

**Return unknown when data selects the source.** The parser accepts
`(ravel gather ravel) source` and `((1 plus ravel) gather ravel) source`.
The model rejects both because their indices read A. These are model
checks only. The trial did not execute either gather against user data.

Use the view for explaining and checking small rank-two selections.
The model uses exact fractions for division and checks signed 64-bit
integer arithmetic. It does not prove native rounding at large offsets,
check every intermediate gather, or implement all of Mojj's shape,
type and error rules. Only diagonal and its eager variant ran on
extreme shapes. Specialization rejects negative or noninteger dimensions,
Int64 dimension or volume overflow and more than 4,096 output atoms.
Only the five listed programs are in scope. Their result expressions
are checked for depth up to 32 after each program. This does not bound
construction costs for arbitrary compositions or prove their validity.
Keep the original evaluation order.

## Reproduce

With Python 3.10+ (assertions enabled), the existing Mojo 1.1.0 Pixi
environment and a local Mojj clone containing
`a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e`, run from the planning tree.

```sh
python3 research/index-maps/trial.py ../mojj
```

[The native helper](native.py) extracts that commit and builds in a
temporary directory with frozen dependencies and installation disabled.
The helper and [node exporter](inspector.mojo) are shared with the
neighbor trial. No production files are changed.
