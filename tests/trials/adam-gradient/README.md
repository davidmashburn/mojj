# One Adam update, two gradients

The fitted line has an intercept and a slope. Its gradient is one Mojj verb:

```text
gradient is (minus bind 0.25 1.25) of (identity plus (halve of reverse))
```

The native replay below applies the repeated verb to the initial state through Mojo's `Expr.monad`. In the ordinary prompt, substituting this gradient into the named Adam script and entering `(adam repeat 1024) initial` hits the 64-node limit. In that form the input and its application must also fit in the parsed expression.

Run from the repository root:

```sh
pixi run python3 tests/trials/adam-gradient/compare.py
```

The trial reads the update definitions from
[`examples/algorithms/adam.mojj`](../../../examples/algorithms/adam.mojj).
It substitutes a verb parameter for `gradient`, using the CLI's ordinary
named-verb expansion, and passes the resulting declaration to the native
Mojo parser. The array phrases execute in Mojo; Python builds the source and
computes a scalar reference. `--emit` prints the generated Mojo replay.
Compilation and execution have a 180-second limit.

The same native `adamUsing` modifier takes either `identity` or the verb in
[`gradient.mojj`](gradient.mojj). Its expression tree must match the original
update after each substitution. The learning rate, two decay rates, epsilon,
bias correction, five state rows, and update order are preserved.

The second objective fits `a + b*x` to four observations:

| x | y |
| ---: | ---: |
| −1 | −2 |
| 1 | 1 |
| 1 | 1 |
| 1 | 1 |

The loss is half the mean squared error. Its Hessian is
`[[1, 0.5], [0.5, 1]]`, so the two coefficients interact. The gradient is
`w + 0.5*reverse(w) − [0.25, 1.25]`; the unique solution is `[-0.5, 1.5]`.
Python independently computes residuals observation by observation, checks the
gradient with finite differences, and applies scalar Adam with exponent-based
bias correction. It compares every weight, decay power, and moment at steps
1, 10, and 100 for the quadratic, and additionally 1024 and 2048 for regression.
Two native `repeat 1024` applications must match the regression trace exactly.

With Mojo 1.1.0 and `contract=off` at `0c6c5ab`, all eight state checkpoints
agreed within `3.11e-15` absolute error. After 2048 steps the regression weights
were `[-0.49994932801904957, 1.4999066276189905]`, and loss fell from `11.625`
to `3.27734383851e-9`. Native repetition matched the step trace exactly.

Native modifiers can take the gradient verb and compose the whole update.
Their bodies cannot capture named verbs or use another authored modifier.
Consequently the readable named steps must be expanded into one declaration.
A direct residual/matrix-product gradient also exceeds the current 64-node
limit inside this update. The compact two-coefficient gradient fits. The
replay checks all three limits with the native parser; none requires changing
the library or raising its bounds.

This is an accuracy and composition trial, with synthetic data and fixed
hyperparameters. It makes no performance or general convergence claim.
The repository-wide tests, demo, package smoke checks, and default floating
point mode were not run for this isolated trial.
