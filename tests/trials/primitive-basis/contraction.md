# Contract two axes by summing paired cells

[contraction.mojj](contraction.mojj) defines one modifier and uses it
twice.

```mojj
modifier sumPairs u is ((plus insert) of (u rank 0)) rank 1 _
inner is times sumPairs
matchCount is equal sumPairs
```

Take a row from the left and the whole noun from the right. Pair their
atoms and sum along the leading axis. The outer rank `1 _` keeps every
leading axis of the left argument as a frame. The inner rank `0` pairs
a row of length `k` with the first axis of the right argument. Prefix
agreement repeats each left atom across the remaining right axes. So
`[a,b,k]` and `[k,c,d]` produce `[a,b,c,d]`, with no transpose or
precomputed index tensor. Scalars extend across the other argument.

With multiplication, this reconstructs the parser's supported
`sum . times` contraction and its abbreviation `dot`. The same
right-to-left addition matters. In the trial, pairing three ones with
`1.0e16 _1.0e16 1.0` gives zero. Adding from the left gives one.
With equality, the result counts matching positions in each column.
The trial checks those counts against explicit answers because the
[grammar](../../../src/mojj/_syntax.mojo) restricts `.` to summing products.

The comparisons cover well-formed, conforming inputs, including scalar
extension, Bool, Int64, mixed arithmetic, negative zero, empty frames
and zero-width sums. The claim concerns successful evaluations with
representable intermediate shapes and arithmetic. The written phrase
can allocate a full table of paired cells. It does not preserve error
order or diagnostics for malformed storage, incompatible frames,
overflow or resource limits. No equivalence to backend-dependent
[`matmul`](matmul-open.md) is assumed.

```sh
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/contraction.mojj
```
