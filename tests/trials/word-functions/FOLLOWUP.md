# What does a modifier buy an array poem?

[neighbors.mojj](neighbors.mojj) names the choice of adjacent pairs once. The next element is the left operand and the current element is the right operand.

```text
modifier betweenNeighbors f is behead f curtail

area is sum of halve of plus betweenNeighbors
journey is sum of abs of minus betweenNeighbors
```

On `1 4 2 6`, the steps are `3 −2 4`. Their absolute values sum to 9, the total distance traveled. For area, the three adjacent averages sum to 9.5. Signed steps expose a reversed pair even when total distance and area happen to agree. The trial's single-parameter template reader produced exactly the two phrases in the existing native [area and variation benchmark](../../perf/phrase-extensibility/trial.mojo). The ordinary Mojj runner matched all 14 expected results. For these poems the compiler already sees everything it saw before. This check establishes no new speedup.

## Repetition in the compiler

A textual expansion of `halve twice twice twice` contains eight copies of `halve`. The counted form is `halve repeat 8`. Here both apply a unary verb to one input.

| Applications | Expanded bytes | Counted bytes | Native build outcome |
| ---: | ---: | ---: | --- |
| 2 | 14 | 14 | Both compile |
| 8 | 80 | 14 | Both compile |
| 32 | 344 | 15 | Both compile |
| 128 | 1,400 | 16 | Expanded phrase hits the 512-byte limit. Counted form compiles. |

Each successful binary evaluated three signed scalar inputs. For execution time we also compared eight halvings on 32- and 256-element Float64 vectors on an Apple M4 with FP contraction off. Each size used 12 adjacent pairs, equally divided between execution orders, after warmup, with 64 applications per timed batch. The two runs gave median expanded/counted time ratios of 1.01 and 1.03 at 32 elements, and 1.00 in both runs at 256 elements. Individual 32-element pairs in the second run ranged from 0.78 to 1.92. These are batch measurements for one cheap verb. They give little reason to choose a representation for speed here. The parser limit gives a concrete reason to preserve a compact representation for large counts. A rewrite to counted repeat needs to preserve the operand's valence. In particular the earlier [twice trial](README.md) defines composition, which can have a distinct dyadic meaning.

## When the data determines the depth

In the [adaptive integration trial](adaptive/README.md), the [recursive poem](adaptive/adapt.mojj) gives the integral of an unsettled interval as the sum of its two children's integrals. The [split-and-fold poem](adaptive/split.mojj) names the same choices in one line. Each ran through an experimental Python reader, using the same panel calculations. Editing the combine word in either poem changed the result. Across three integrands and one deliberate depth-limit case, the two readers agreed on result bits, every interval visited in order, and every function evaluation. For the steep exponential some leaves stopped after one split and others after eight. The fixed branching pattern lets an explicit stack handle the traversal.

This example earns a role for recursion as a description. It provides no native performance comparison and gives little reason on its own to ship a fixed-point combinator, or even to make binary split-and-fold a language primitive. A further test should choose an algorithm where the first recursive answer determines the next subproblem. That would put pressure on the fixed two-child pattern used here.

The [adaptive ODE trial](adaptive-ode/README.md) tests that dependency. A rejected step retries from the previous state. An accepted step supplies the value and error used to start the next one. The recursive poem and a two-loop poem agreed on every attempt in the Python trial.

## Reproduction

Run from the repository root. Build logs, generated binaries, compiler outcomes and raw timing pairs go under `build/word-functions/`.

```sh
d=tests/trials/word-functions
python3 -B "$d/test_derive.py"
python3 -B "$d/neighbors.py"
python3 -B "$d/adaptive/compare.py"
python3 -B "$d/compile_growth.py"
python3 -B "$d/time_halving.py"
```
