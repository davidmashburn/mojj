# Float64 i1

`jj.I1.apply(x)`, `jj.scipy_special_i1(y)`, and the compiled phrase
`scipy.special.i1 y` compute the modified Bessel function of order one,
`I1(x)`, for real Float64 inputs. Installed Python uses
`jj.prepare("scipy.special.i1 A")(A=A)` with NumPy arrays. SciPy is an optional test dependency.

The scalar kernel is `exp(abs(x)) * I1e(x)`, where `I1e` is the
exponentially scaled Cephes expansion documented in
[i1e](../i1e/README.md). SciPy 1.18.0 overflows to signed infinity when exp(abs(x)) overflows, including at
710 where the mathematical result is finite, and
returns quiet NaN at either input infinity. Mojj follows SciPy at these
boundaries.

Both signed zeros return exactly positive zero. NaNs return quiet NaN.
Payload, sign, errno and exception flags are unspecified. The function is
odd on finite nonzero inputs.

The shared unary registry appends index 53 (`scipy.special.i1`); indices 0
through 52 remain frozen by earlier replays. This is a monadic verb with no
axis modifier.

The offline replay freezes 30 input/output pairs from SciPy 1.18.0. It checks
zero and infinity signs and quiet NaN classification. Finite results must be
within eight ULP and an absolute error of `2e-15 * abs(reference) + 2^-1074`.
Cases cover subnormal ties, the interval around eight, and the overflow edge.
For 25 inputs the third column also records the rounded mathematical result.
The replay checks this second reference when both references are finite and
within eight ULP of each other. All 30 cases still check the SciPy result.

The installed Python tests use the same SciPy pairs and exercise strided and empty
inputs. On 14,698 M4 inputs in both compiler modes the kernel stayed within
two ULP of SciPy. Around 7.33 the mathematical error reached ten ULP.

Run targeted offline replays from the repository root:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/scipy/i1/replay.mojo
pixi run mojo run -I src tests/scipy/i1/replay.mojo
pixi run package
pixi run mojo run --fp-mode contract=off -I build tests/scipy/i1/replay.mojo
pixi run mojo run -I build tests/scipy/i1/replay.mojo
```

The replay is included in `test-scientific` and `package-scientific-smoke`.
