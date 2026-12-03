# Float64 cbrt (SciPy)

`scipy_special_cbrt y`, `jj.scipy_special_cbrt(y)`, and installed
`jj.prepare("scipy_special_cbrt A")(A=A)` preserve shape and apply the shared
`_Libm["cbrt"]` scalar operator already used by `numpy_cbrt`. The 54 frozen witnesses check finite nonzero results within four ULP of each of three references: exact-input mathematical rounding, NumPy 2.5.5, and SciPy 1.18.0. The larger macOS arm64 trial observed at most one ULP across 45,612 inputs.

Signed real cube root: finite nonzero outputs are odd (`cbrt(-x) = -cbrt(x)`),
and signed zero, signed infinity, and NaN classifications follow NumPy.

The shared unary registry appends index 54 (`scipy_special_cbrt`); indices 0
through 53 remain frozen by earlier replays. This is a monadic verb with no axis
modifier.

The [offline replay](replay.mojo) contains the 54 reference inputs and expected
bit patterns. It checks typed and compiled calls, composition, shape, ownership,
registry order, and agreement with the shared kernel. It also checks monotonicity
and odd symmetry around eight. Installed tests exercise prepared calls, with an
additional reference comparison when SciPy is installed.

Run targeted offline replays from the repository root:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/scipy/cbrt/replay.mojo
pixi run mojo run -I src tests/scipy/cbrt/replay.mojo
pixi run package
pixi run mojo run --fp-mode contract=off -I build tests/scipy/cbrt/replay.mojo
pixi run mojo run -I build tests/scipy/cbrt/replay.mojo
```

The replay is included in `test-scientific` and `package-scientific-smoke`.
