# Nonuniform Simpson verification

The native trial uses this checkout's `src` at base commit
`590af38640c831412b337ab6ca3bdf81eae43187`, plus the uncommitted files in this
directory. [result.json](result.json) records the capture time, full planning
revision, source SHA-256 digests and observations. No core, public export,
grammar, dependency or existing fixture files were edited.

The recorded environment is macOS arm64, Mojo `1.1.0 (8189361e)`, Pixi
`0.81.0`, oracle Python `3.13.11`, NumPy `2.5.5` and SciPy `1.18.0`.
Both builds import `mojj` from `-I src`; no installed wheel or package is used.

## Commands and results

Ran the demo and offline pinned-oracle commands in [README.md](README.md).
The differential command's successful JSON stdout is retained as `result.json`.
It builds `signal.mojo` with each of these argument sequences, using disposable
output paths:

```sh
pixi run --frozen mojo build -I src tests/trials/nonuniform-simpson/signal.mojo -o <temporary-runner>
pixi run --frozen mojo build --fp-mode contract=off -I src tests/trials/nonuniform-simpson/signal.mojo -o <temporary-runner>
```

| Check, per build | Default | Contraction disabled |
| --- | ---: | ---: |
| SciPy parity and exact quadrature | 122 PASS | 122 PASS |
| Additional numerical-limit exact witnesses | 12 PASS | 12 PASS |
| Rejected vector fixtures | 47 PASS | 47 PASS |
| Native dtype/rank/storage rejection controls | 8 PASS | 8 PASS |
| Same noun supplied as both operands | 1 PASS | 1 PASS |
| Analytic polynomial witnesses (subset of parity cases) | 47 PASS | 47 PASS |

Both builds exercised the same 181 distinct vector fixtures.
Native controls run in both the demo and replay invocation. Both compilations
completed without diagnostics. The largest exact error consumed `0.046875` of
the budget in either build; this does not establish an error bound elsewhere.

## Scenarios and observations

| Steps | Expected and observed outcome |
| --- | --- |
| Run seven irregular power readings and the six-reading prefix | `677/36 J` and `3259/288 J`, within the exact error gate and SciPy gate. |
| Reverse both readings/times; translate time; negate power | Odd reversal negates; even reversal gives `-6059/576 J`; representable translation and power negation behave as expected. |
| Integrate degree 0–2 polynomials on uneven grids with 3–9 nodes, in both orientations | Quadrature fractions equal their analytic antiderivatives exactly; native results pass both gates. Two-point constant/linear and uniform odd cubic controls also pass. |
| Integrate `x³` on `[0, 1, 3]` | Matches the quadratic-rule value `45/2`, which differs from the true integral `81/4`. |
| Seeded dyadic signals at 16 lengths, four trials each | All 64 pass rational quadrature and SciPy; lengths include 3/4, 127/128, 255/256 and 257/258. |
| One sample, two samples, cancellation and signed zeros | Documented small-input results and conditioned error gates pass; one sample returns positive-zero bits. |
| Empty, short/long/missing coordinates, repeats, reversals within the grid, nonfinite values | Every case raises the expected error, while preserving input bits and metadata. |
| Scale steps to `1e200`, `1e-200`, `1e-308`; include subnormal steps/ordinates, result underflow and two MAX ordinates | Twelve exact-witness gates pass. Nine SciPy results fall outside the gate or are nonfinite. |
| Amplify a constant subnormal over a wide grid | Both builds return exactly `0x1.8p-53`. On the narrow grid both return exactly three smallest subnormals. |
| Cancel finite terms with a conditioning scale of `7*MAX/6` | Both builds produce a finite result within one binary64 spacing of the rounded exact integral `-MAX/6`. |
| Overflow spacing, panel span, ratios, weighted terms or result; underflow a quadrature scale | Nine numerical-boundary cases reject explicitly, including an independently verified finite-answer/overflowing-term case. |
| Call twice, mutate one result, then mutate the actual input buffers after returning | Native inputs survive the calls and result mutation unchanged; independent result survives later changes to the inputs. Scalar dtype/rank and empty vector storage are checked. |
| Supply the same noun for `x` and `y` | Both borrows preserve it; the result for `y=x` is `0.5` and survives later input mutation. |
| Supply scalar, matrix, Int/Bool or malformed nouns | Eight native controls raise before quadrature. |

The rational oracle is independent algebra, not empirical ground truth for a
measured signal. The power data are synthetic, and interpolation error for an
unknown physical signal is not assessed. The 47 vector rejections comprise
one empty case, five length mismatches, eight coordinate-order cases, 24
nonfinite-value cases and nine numerical-boundary cases. Some are shared
SciPy errors; some deliberately implement a narrower policy.

## Limits and cleanup

Source inspection covered the existing sampled integration code, uniform
Simpson replay/holdout, coordinate trapezoid fixtures and pinned SciPy source.
The new native demo, differential checks and ownership controls were executed.
The focused regression command
`pixi run --frozen mojo run --fp-mode contract=off -I src tests/scipy/simpson/replay.mojo`
also exited successfully with `PASS sampled uniform Simpson`. That existing
replay emitted five unreachable-code warnings in unchanged
`src/mojj/strings.mojo` at lines 382, 392, 395, 403 and 406.

The existing broad holdouts, `pixi run test`, repository demo,
`pixi run package-smoke`, installed Python/packaged-library paths, Linux,
other dtypes/ranks/layouts, nonfinite propagation, arbitrary pathological
conditioning, performance and memory measurements were not tested. This trial
adds no automatic test task and closes no public S1 API obligation.

Temporary native executables are scoped by `TemporaryDirectory` and removed
on exit. The trial-created Pixi environment was removed with
`pixi clean --environment default`; it can be rebuilt from the unchanged
lockfile. Shared Pixi/uv caches are retained. The five files in this directory
are the intended deliverables and retained evidence.
