# Integrate a polynomial through a point

[The poem](jets.mojj) starts from ordinary coefficients in ascending
degree. `jets` multiplies by the cumulative products of 1, 1, 2, 3, …
to store successive derivatives at zero. In that basis the integral
with zero constant is `0 bind append`. Given a pair [a, y] on the left,
`through` evaluates that provisional integral at a, subtracts the result
from y and prepends the difference to the input. Apply it from highest
derivative down. Each new constant leaves the higher derivatives intact.

| Input | Conditions | Derivatives at zero | Samples |
| --- | --- | --- | --- |
| p′ = 2x | p(3) = 11 | [2, 0, 2] | p(5) = 27 |
| p″ = x | p′(6) = 19, p(6) = 42 | [0, 1, 0, 1] | p(3) = 7.5 |
| p″ = 2 − 6x + 12x² | p′(−1) = −14, p(−1) = 10 | [2, −5, 2, −6, 24] | p(2) = 4 |

The last case uses the same words on a different degree and a negative
anchor. Two `behead` calls and `ordinary` recover [2, −6, 12].

This implements the [triangular solve](../anchoring/README.md) with
[derivative arrays](../symbolic/README.md). It saves the caller of
[explicit constants](../explicit-constants/README.md) from working out
a particular integral. It requires polynomial data and one complete
pair per step. The poem neither checks the pair length nor tracks shared
unknowns. It can even accept different anchors at each step.

Keep the noun bindings. In the CLI, nesting two calls to `through` with
the ranked evaluator exceeded the 64-node limit after verb expansion.
Prepending and dropping need no division. `ordinary` divides by the
factorials for evaluation, so even an integral answer can come back
as Float64. The separate [overflow probe](overflow.mojj) computes 21!, whose exact value
51,090,942,171,709,440,000 exceeds signed 64-bit range.

From the Mojj checkout with this planning checkout alongside it, run

```sh
pixi run mojj run ../mojj-symbolic-research/research/jet-words/jets.mojj
```

The [overflow case](overflow.mojj) uses the same command with
`overflow.mojj` in place of `jets.mojj`. It should fail with
`Int overflow in multiplication`.

On December 31, 2026, the full poem gave all three rows above and
exited successfully. The overflow case failed as expected. The replay
used the archived CLI and sources at `a65aa6b5fe97` and the installed
Mojo 1.1.0 (8189361e) environment. A temporary launcher directed the
CLI's Pixi invocations to the installed Mojo executable. Independent
rational integration of ordinary powers confirmed the expected numbers.
Those checks cover these inputs only. Float64 evaluation in the poem
has no general exactness guarantee.
