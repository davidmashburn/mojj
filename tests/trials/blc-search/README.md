# Can BLC-guided search optimize a Mojj modifier?

The trial starts with the native definition `modifier twice f is f of f`. It asks two questions. Does searching lambda terms by encoded size discover a better implementation than enumerating short chains of words? Does a smaller encoding change the work performed on an Int64 vector?

## The search

Run `python3 tests/trials/blc-search/search.py` from the project root. The script uses [Tromp’s Binary Lambda Calculus encoding](https://tromp.github.io/cl/Binary_lambda_calculus.html). Every bit count includes the same interface, three outer lambdas binding `reverse`, `square`, and the input vector. Mojj supplies the primitives. Their implementations are excluded from every size, and exchanging their binder order would change their bit costs.

For the two-call trials the script enumerates every scope-correct body up to 14 bits, allowing abstraction, application and de Bruijn variables. It retains bodies that return a vector with internally bound parameters of vector or unary vector-function type. Of 412 scoped bodies, 28 pass that type check. It evaluates each on a symbolic vector and takes the first matching result in increasing bit length. The comparison search tries ordinary chains in increasing word count. Both searches get the same equivalence rules.

The symbolic vector records its orientation and number of elementwise squares. Reversing toggles orientation, and squaring increments the count regardless of orientation. These rules follow from reversing a sequence and applying the same total operation to each element. Equal summaries are sufficient for equality within this vocabulary on Int64 vectors. The search makes no general claim about deciding equivalent lambda terms, or across floating-point modes, ranks, effects, or arbitrary primitives.

| Native source | Expanded body | Smallest body in the search | Total BLC bits | Shortest word chain |
| --- | --- | --- | ---: | --- |
| `reverse twice` | `reverse (reverse x)` | `x` | 20 → 8 | empty chain (`identity`) |
| `square twice` | `square (square x)` | `square (square x)` | 18 → 18 | two squares |

The cancellation comes from the semantics of reversal. BLC supplied an ordering of candidates. On these targets the ordinary chain search recovers both answers.

## What a lambda buys in bits

A second search compares the direct chain with every equal-block factorization of that chain using one local function. For sixteen squares, for example, a function applying four squares can itself be called four times. All candidates are type-checked. The search expands each with primitive-call constructors and checks the entire resulting call tree against the direct chain.

| Square applications | Direct bits | Smallest tested encoding | Shared block |
| ---: | ---: | ---: | --- |
| 4 | 28 | 28 | direct chain |
| 8 | 48 | 45 | two squares |
| 16 | 88 | 57 | four squares |

These are minima within the single-block family. A lambda shares the *description* of the operation. Each invocation still has a different input. Under expansion, every candidate for sixteen squares produces the same sixteen nested calls. This trial does not benchmark those factorizations as a runtime closure implementation.

Mojj already spells the sixteen-call program `square repeat 16`. The BLC size comparison uses its stated primitive vocabulary; it cannot rank that additional Mojj operator without specifying an encoding for it and its count. [Repeat semantics](../../../docs/SYNTAX.md)

## What reached native code

The native trial invokes `Expr[source].monad`. It checks only monadic Int64 vectors. Mojj also gives the same words dyadic meanings, including rotation for `reverse`; replacing an entire verb would need a separate argument for each supported valence.

On the tested arm64 binary, `otool -tvV` shows the evaluator for `reverse twice` calling `_rotate` twice. The evaluator for `identity` calls `Noun.copy`, which preserves the owned-result contract. The two square forms have the same reachable operator tree, and the two calls in the correctness driver target the same machine-code evaluator. That evaluator calls `Squared.monad` twice.

On one Apple M4 with Mojo 1.1.0, warmed public expression calls on 8,192 Int64 elements took the following times. Each time is the median over 12 blocks; allocation counts cover one warmed call intercepted through the Mojo runtime.

| Expression | Median µs/call | Allocation requests | Requested bytes |
| --- | ---: | ---: | ---: |
| `reverse twice` | 169.68 | 34 | 393,232 |
| `identity` | 0.765 | 1 | 65,536 |
| `square twice` | 113.69 | 4 | 262,144 |
| `square of square` | 113.23 | 4 | 262,144 |

The median within-block speedup for reversal cancellation was 218.14×. It removes two general reversals and still copies the result. The small timing difference between square spellings is consistent with run variation in a shared evaluator. Timings exclude search, compilation and prompt startup. Native correctness checked shape, dtype and every lane for 17 seeds at lengths 0, 1, 16 and 8,192. Inputs ranged from −15 through 15; overflow was outside the native fixture.

[Build and reproduction commands](native-environment.txt) · [Correctness output](native-correctness.txt) · [Paired timings](native-timing.csv) · [Allocation counts](native-allocations.csv) · [Timing ranges](native-summary.txt)
