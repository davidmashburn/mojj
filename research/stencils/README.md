# A zero coefficient can still affect the answer

The [neighbor measures example](https://github.com/davidmashburn/mojj/blob/a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e/examples/algorithms/neighbor-measures.mojj)
can explain which samples matter in exact arithmetic. Its modifier
`behead f curtail` applies f to the next sample and its predecessor.
Substituting minus gives a forward difference. Applying that difference
to adjacent **sums** exposes a limit of the explanation.

```text
steps of (plus betweenNeighbors)
(x[i+2] + x[i+1]) - (x[i+1] + x[i])
x[i+2] - x[i]                            in exact arithmetic
```

| Native input | Written composition | Endpoint subtraction |
| --- | ---: | ---: |
| Float64 `[1, 1e16, 2]` | [2] | [1] |
| Int `[Int.MAX, 1, Int.MAX]` | Addition overflow | [0] |

At 10¹⁶, adding 1 rounds back to 10¹⁶ and adding 2 reaches the next
Float64. The middle coefficient cancels, but each rounded sum still
depends on that sample. In the integer case both additions exceed the
representable range. Keep the authored calculation visible beside any
collected coefficients.

## What the model found

Weights run from the oldest to the newest sample in a window. For width
w, visit `0 <= i < max(0, n - w + 1)`. Drop incomplete windows at both
ends. A reduction over no windows returned zero in this trial.

| Phrase | Weights | Operation after weighting | Result on [1, 4, 2, 6] |
| --- | --- | --- | --- |
| `steps` | −1, 1 | Keep each difference | [3, −2, 4] |
| `journey` | −1, 1 | Take absolute values, then sum | 9 |
| `area` | ½, ½ | Sum | 9.5 |
| `steps of steps` | 1, −2, 1 | Keep each second difference | [−5, 6] |
| `steps of (plus betweenNeighbors)` | −1, 0, 1 | Keep each difference | [1, 2] |

The last two compositions are additional tests. [The interpreter](trial.py)
starts with weight 1. Dropping the first sample prepends a zero weight.
Dropping the last appends one. Both shrink the valid domain by one.
A fork adds or subtracts aligned weights and halve scales them.
Absolute value and sum remain explicit outer operations. Journey has no
single linear coefficient vector for the entire result.

## Replay and limits

From the planning tree, with Python 3.10+ and the existing Mojj Pixi
environment (Mojo 1.1.0), run the following.

```sh
python3 research/stencils/trial.py ../mojj
```

The driver reuses the [index trial's native harness](../index-maps/native.py)
to extract local Mojj commit `a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e`
and build in a temporary directory. The pinned prompt expands the actual
example's aliases and supplies the modifier declaration to the parser.
The Python model consumes those parsed nodes. [The native probe](probe.mojo)
compares the written and default evaluation paths, including output shape.

All **1,830 results per native mode** agreed with exact rational weights
on 366 Float64 inputs. These include every vector over −1, 0 and 1 at
lengths 0 through 5, the example and one length-eight vector. Those
inputs use exactly representable small values. Both evaluation modes
also reproduced the two counterexamples above. The endpoint reference
ran on the written path. The compiler warned about unreachable code in
the pinned `strings.mojo` at lines 908 and 911.

Scope is limited to these five rank-one phrases. The trial does not model
general reductions, boundary padding, dtype promotion or finite-precision
arithmetic. The counterexamples rule out a general replacement even when
the linear coefficients and valid range are correct.
