# Compare two executable array cores for Mojj

**Proposed, December 15, 2026.** Which small set of structural operations gives Mojj readable, executable definitions for common array transformations? Start from the public behavior at `ca8e421`. The first study covers dense Bool, Int64 and Float64 nouns. Its deliverable is a pair of reference models with a decision record. Public syntax and production kernels can be decided separately. [Design note](../research/primitive-basis.md#design-note-december-15-2026) · [Baseline ledger](https://github.com/davidmashburn/mojj/tree/ca8e421/tests/trials/primitive-basis/phrase-ledger)

## December 16 result

The five-operation study supports coordinate tabulation for transpose, reverse and typed padding, ordered item construction for counted copy, and a right fold over whole cells for reduction. Two counterexamples limit substitution. A reverse phrase overflows when it constructs integer indices for an empty array of shape `(Int.MAX,0)`. Reducing append over `(3,2,0)` produces `(6,0)`, which a fold over scalar positions misses. Two blind readers predicted the designated atoms for all five operations. Human readability and global minimality remain open. [Decision record, trials and reproduction commands](https://github.com/davidmashburn/mojj/blob/1906bb0/tests/trials/array-reference-cores.md)

The expanded-list lookup and binary-search theorems were checked separately. Connecting them and relating the result to machine arithmetic remain follow-up work.

## Fix the shared rules first

Give both models the same numeric operations, literals, argument wiring, error mechanism, cell agreement and ordered fold. Specify rank-zero nouns, row-major order, type promotion, empty-fold identities and checked integer arithmetic. List any iteration, recursion or conditional the definition language admits. Make type information available on equal terms, including for empty input. Publish this inventory before comparing counts. Changes to a shared rule require replaying both models. [Mojj counting rules](https://github.com/davidmashburn/mojj/blob/ca8e421/docs/PRIMITIVE-BASIS-COUNTING.md)

1. **List-based construction.** Begin with shape, ravel, same-element-count reshape, range and scalar pick. Try list amendment if needed. Specify how a typed list is created and populated, including at length zero. Record each added capability and the first definition that requires it. BQN's restricted operations provide a starting vocabulary. Mojj supplies the observable numeric and array behavior. [BQN specification](https://mlochbaum.github.io/BQN/spec/primitive.html)
2. **Coordinate-based construction.** Begin with shape, coordinate lookup and a constructor taking result type, result shape and a function from each valid result coordinate to an atom. Write that function in the reference language. Define coordinate bounds, validation and the order in which errors can arise. On an empty domain, construct the typed shape without evaluating an atom function. [Mullin's array formalism](https://surface.syr.edu/eecs_etd/249/)

## Run matched derivations

| Operation | Question the pair of definitions must answer |
| --- | --- |
| Transpose | Can the definition compute the result shape and its own index map? Start with a rectangular matrix and its double transpose, then cover an empty extent and signed, partial and invalid axis controls. |
| Reverse | Can reversing along one axis preserve every other coordinate, including with singleton and empty axes? |
| Take | Where do the result shape, sign convention, padding and fill type come from when the request extends past the source? |
| Counted copy | How are counts validated and output positions assigned? Exercise zero and uneven counts, scalar extension, mismatched lengths and overflow. |
| Reduction over an axis | Which cells are visited and in what order? Check empty axes with and without an identity, empty output frames, and a floating-point fixture sensitive to reduction order. |

Start with a `2×3` Int64 transpose and a `0×2` Bool transpose in both models. Record the two definitions, exact expected results and dependency lists before extending the suite. For each later operation, write the definition first and use the native Mojj word only as a test oracle. Host code may generate fixtures and compare outputs. Any host-supplied index, fill decision or shape calculation used by a definition is an additional primitive that must appear in its inventory.

## Decide what the evidence establishes

- **Array values.** State each domain. Compare result shape, dtype and atom bits, and record acceptance or rejection. Pair a general argument with boundary tests. Keep finite agreement labelled as such.
- **Public substitution.** Exercise the definition inside phrases, including under rank and insertion. Check parser depth, descriptions, empty identities and observable error order where relevant. Record a counterexample even when the value-level result holds.
- **Execution cost.** List materialized intermediates and derive their sizes in terms of rank and atom count. If cost influences the choice, measure allocations or runtime on named inputs, revision and toolchain. Keep measured results separate from a possible compiler lowering.
- **Explanatory value.** Give a reviewer each definition without its commentary. Ask them to predict its result shape, the origin of one atom and its behavior on an empty input. Record the rule they needed when the prediction failed. Count shared rules and exceptions alongside distinct leaves.

Publish the two executable models, paired definitions and fixtures, dependency inventories, and a decision table covering the five operations. Recommend a core when the evidence shows which rules pay for themselves across operations. If the models trade clarity for storage or cover different domains, give the smallest example that separates them and name the next experiment. A necessity claim requires an invariant for the permitted language and a target that violates it when a capability is removed. A global minimum requires ruling out smaller alternatives as well.
