# Float64 log1p (SciPy)

`scipy.special.log1p y`, `jj.scipy_special_log1p(y)`, and installed
`jj.prepare("scipy.special.log1p A")(A=A)` preserve shape and apply the shared
`Log1p` scalar operator already used by `numpy.log1p`.
On 86 frozen inputs, the replay checks finite nonzero results within four ULP
of the rounded mathematical result, NumPy 2.5.5 and SciPy 1.18.0. Across
29,242 inputs on macOS arm64, the largest observed differences were one ULP
against the mathematical result and two against SciPy.

At −1 the result is negative infinity. Inputs below −1 return NaN. Positive
infinity and both signed zeros retain their input bit patterns.

The shared unary registry appends index 55 (`scipy.special.log1p`); indices 0
through 54 remain frozen by earlier replays. This is a monadic verb with no axis
modifier.

The [offline replay](replay.mojo) contains the 86 reference inputs and expected
bit patterns. It checks typed and compiled calls, composition, shape, ownership,
registry order, and agreement with the shared kernel. Installed tests exercise prepared calls, with an
additional reference comparison when SciPy is installed.

Run targeted offline replays from the repository root:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/scipy/log1p/replay.mojo
pixi run mojo run -I src tests/scipy/log1p/replay.mojo
pixi run package
pixi run mojo run --fp-mode contract=off -I build tests/scipy/log1p/replay.mojo
pixi run mojo run -I build tests/scipy/log1p/replay.mojo
```

The replay is included in `test-scientific` and `package-scientific-smoke`.
