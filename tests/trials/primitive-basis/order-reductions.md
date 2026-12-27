# Sorting and extremum indices from stable ordering

The [executable trial](order-reductions.mojj) builds a vector sort from an
index sort and a gather.

```mojj
sortVector is numpy.argsort gather right
sortLast is sortVector rank 1
sortColumns is transpose of sortLast of transpose
```

Read the fork as “gather the input in its argsort order.” Gather copies
the original atoms, preserving Bool, Int64 and Float64 storage, including
signed zero and NaN bits. Both native sorts use the same stable ascending
order, with NaNs after numbers. Equal values retain their input order.
The Int64 example includes adjacent integers above `2^53` and both signed
endpoints. The phrase never converts them to floating point.

Gather selects leading items. Calling `sortVector` directly on a matrix
therefore does not implement sorting along its final axis. `sortLast`
applies the vector phrase to each final-axis cell, matching bare
`numpy.sort` for the tested arrays of positive rank. On a matrix,
transposing before and after that phrase sorts columns, matching
`numpy.sort axis 0`. The examples include a rank-three array and empty
vectors, rows and frames. They do not establish a general axis wrapper.
Native bare sort rejects a scalar. `sortVector` produces a
one-element vector, so scalar sort is outside this replacement.

## First extrema

```mojj
firstAscending is (0 bind gather) of numpy.argsort of ravel
argmaxVector is (decrement of tally) minus ((_1 bind gather) of numpy.argsort of reverse)
argmaxFlat is argmaxVector of ravel
hasNan is numpy.any of numpy.isnan
argminFlat is hasNan gather (firstAscending append argmaxFlat)
```

For a nonempty input without NaNs, the first stable ascending index is
the first minimum. Ravel makes this the C-order flattened index returned
by bare `numpy.argmin`, including zero for a scalar.

Taking the last ascending index directly would return the last tied
maximum. Instead, `argmaxVector` reverses the input, takes the final
ascending index, and subtracts it from the original length minus one.
The last tie in the reversed input maps to the first tie in the original.
This handles Bool, both Int64 endpoints and Float64 signed zeros without
negation. When NaNs are present, their final sorted group selects the
first original NaN, also matching native `numpy.argmax`. Ravel supplies
the bare reduction's flattened index.

The trial applies each flat phrase at `rank 1` to demonstrate final-axis
reductions on matrices. Those return indices within each row, matching
`numpy.argmin axis _1` and `numpy.argmax axis _1`. An arbitrary explicit
axis or the typed API's `keepdims` option needs additional shape handling.

For `[-infinity, NaN, infinity, NaN]`, the first ascending index is zero.
Native argmin selects the first NaN at index one. We already have that
index whenever `hasNan` is true, because `argmaxFlat` found it.
Use the flag to select between the two indices. The final matrix example
uses both alternatives in one call. Both candidates are evaluated, so
this construction orders the input twice.

Both extremum phrases use scalar gather rather than padded `head` or
`tail`. Empty flattened inputs therefore raise instead of manufacturing
index zero, although their diagnostic text differs from native argmin
and argmax. Error and scalar-sort probes need a separate harness because
the one-line trial runner stops on an exception.

These are bounded value derivations for canonical owned nouns, with
successful allocation and representable shapes. The examples do not
establish identical validation, diagnostics, rank limits or allocation
behavior for malformed typed nouns or enormous empty shapes. Ordering
also does more work than a native extremum scan.

## Reproduce

```sh
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/order-reductions.mojj
pixi run test-primitive-basis-grouped tests/trials/primitive-basis/order-reductions.mojj
```

The compiled command checks dimensions, dtype and every atom's bits in
each source block. The CLI command checks the ordinary script path and
printed agreement. The mixed-NaN blocks also pin the expected indices.
