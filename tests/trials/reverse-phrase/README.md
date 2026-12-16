# Reverse leading items with a parsed gather phrase

This authored Mojj verb reverses leading items without calling reverse:

```text
reverseItems is (((minus bind 1) of tally) minus (iota of tally)) gather right
```

For a nonscalar source with `n` leading items, it computes `(n-1)-iota(n)` and
gathers whole source items in that order. On a `(2,3)` matrix this is the index
vector `[1,0]`, preserving each three-atom row. The same rule works for rank
three without constructing a map for every source atom. An empty leading axis
gives an empty index vector, and singleton leading axes select their only item.
Trailing empty axes retain their original extents. [Authored script](reverse.mojj)
· [Parsed-phrase runner](run.mojo)

There is a scalar counterexample: gathering index vector `[0]` from a scalar
returns a one-item vector. Native reverse preserves scalar rank. The repaired
verb restores the original shape after raveling the gathered items:

```text
reverseShape is shape reshape (ravel of ((((minus bind 1) of tally) minus (iota of tally)) gather right))
```

Ravel is necessary here because Mojj reshape shapes leading items and retains
the right argument's cell shape. Directly reshaping the gathered matrix by its
original shape would append the matrix's trailing cell shape. Ravel supplies
scalar items, making this an equal-atom-count reshape for every accepted input,
including a scalar. For scalar `-0.0`, the raw verb has shape `(1)`; the repaired
verb and native reverse both have shape `()` and preserve its sign bit.

## Dependency bill and scope

Under the repository's [counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md),
the raw body has **five** distinct billed leaves: monadic tally, dyadic minus,
Int64 literal 1, monadic iota and dyadic gather. Repeated minus and tally are
billed once each. The repaired body adds monadic shape, monadic ravel and dyadic
reshape, for **eight**. Bind, composition, forks, right argument selection and
name binding are free wiring under those rules. Fixture construction and the
native comparison word are outside the derivation. The definitions use no host
index map, shape calculation, fill choice or iteration.

The parsed `rank 1` context adds rank as a billed modifier; its literal 1 is
already present. The parsed `rank 0` context also introduces Int64 literal 0.
These context bills are nine and ten respectively for the repaired body.
Neither count is a minimum claim or a derivation of dyadic rotate.

The value argument is direct: for `0 <= j < n`, index `n-1-j` selects exactly the
leading item required by native reverse. Gather preserves the source dtype,
trailing shape and atom bits. The repaired verb then restores precisely the
original shape. This argument depends on the index vector being allocatable;
it does not establish full public substitution under resource limits.

The safe metadata-only source `(Int.MAX,0)` separates the implementations.
Native reverse succeeds immediately because it has no atoms. The phrase tries
to materialize `Int.MAX` Int64 indices and rejects the checked byte count before
allocation. The runner asserts the diagnostic `array storage byte count
overflows Int`. This is a resource-domain mismatch even though the scalar repair
is value-correct on the sampled allocatable domain.

## Executed evidence

Run from the repository root with pinned Mojo 1.1.0:

```sh
pixi run mojo run --fp-mode contract=off -j 1 -I src tests/trials/reverse-phrase/run.mojo
pixi run python3 bin/mojj run tests/trials/reverse-phrase/reverse.mojj
```

The Mojo runner evaluates `Expr[body]` for the exact authored bodies, with
parsing and typed expression evaluation supplied by the production public
facade. It does not replace the phrase with a host index formula. The parsed
bodies contain 14 and 19 syntax nodes. On baseline revision `ca8e421`, the pinned
runner passed:

- **256** raw nonscalar comparisons and **259** repaired comparisons, checking
  dtype, dimensions and every atom bit against native reverse.
- **518** comparisons in actual parsed `rank 0` and `rank 1` contexts. The raw
  scalar mismatch also appears under rank zero, where it adds a singleton axis.
- Scalar and resource counterexamples with asserted outcomes.

The separate `bin/mojj` run exited successfully. All 17 displays matched the expected outputs: three displays for each of five nonscalar sources, and two for the scalar. The Mojo runner supplies the additional dtype and bit checks. Compiling it emitted unreachable-code warnings from the existing public expression dispatcher in `src/mojj/strings.mojo`.

Fixtures include every rank-zero through rank-three shape with extents `0..3`,
all three numeric dtypes, rectangular and singleton axes, leading and trailing
empties, Int64 extrema, both signed zeros, two NaN bit patterns and infinities.
The source host code only generates inputs and compares results. The runner
prints composed descriptions; it does not claim native description equality.

Both bodies materialize an `n`-atom Int64 iota and reversed index list in addition
to the gathered output. The repaired body also ravels and reshapes through the
current public operations, with their materialized copies. No runtime or
allocation measurements were made. Near-limit nonempty allocations, other
modifier contexts, dyadic behavior and full project suites were skipped.
