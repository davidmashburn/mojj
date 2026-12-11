# Picked levels of a block-size pyramid

This bounded **J2 · Repetition extensions** trial follows
`origin/project-planning:plans/work-packages.md` (planning revision
`9d6b4c2195e03658f46d4a76bfb031f87573c15d`). A multiresolution workload
halves each block size with integer rounding down:

```text
shrink = floor of halve
65 → 32 → 16 → 8 → 4 → 2 → 1 → 0
```

Requesting levels `3 0 1 3 7 2` returns `8 65 32 8 0 16`. The order belongs
to the request: these are powers of the original seed, not successive powers
of the preceding requested result. Repeated levels repeat the same answer.
Zero selects the seed without invoking `shrink`. Zero-sized blocks remain zero;
this experiment specifies no convergence or stopping policy.

For independent block sizes `65 129 7`, the same request returns shape `[6, 3]`:

```text
 8  16  0
65 129  7
32  64  3
 8  16  0
 0   1  0
16  32  1
```

## Reproduce

Install the existing [checksum-pinned J runtime](../../reference/README.md)
once, then run one grouped check from the repository root:

```sh
pixi run python tests/trials/power-array/check.py
```

[check.py](check.py) verifies the existing runtime's executable and library
hashes and its exact version string. It compiles one temporary Mojo driver,
runs one J script, and removes both along with the binary on exit. There are
no new dependencies, downloads during the check, core edits, or additional
full-suite runs.

For each fixture, the driver evaluates each requested level with an existing
scalar expression such as `Expr["(floor of halve) repeat 3"].monad(seed)`.
It reuses the runtime's private `_assemble` to collect the selected cells.
J evaluates the corresponding power array, `(<.@-:)^:(3 0 1 3 7 2) seed`.
An independent Python recurrence using exact `// 2` checks the expected atoms.
All comparisons include status, dtype, rank, dimensions, and atom order.

## Observed boundary

The workload contract is a **nonempty vector of literal integer exponents
from 0 through 1024**, applied to a nonnegative `Int` scalar or fixed vector.
The result shape is `[number of requests] + seed.shape`; the dtype is `Int`,
even for an empty `Int` cell. Only the listed fixtures establish agreement,
not every value in that proposed domain: block sizes through 129, exponents
`0`, `1`, `2`, `3`, `7`, and `1024`. A length-one request stays an array:
selecting only zero gives shape `[1]` for a scalar or `[1, 3]` for the example
vector. Scalar exponent zero itself still returns the original cell.

The grouped check covers eight integer workload fixtures and four Boolean
storage probes: **eleven typed matches and one expected dtype difference**.
The probes establish that zero-only selection preserves Boolean storage and
positive iteration produces integers. For an empty Boolean seed with request
`0 1`, both runtimes infer shape `[2, 0]`, but Mojj's assembly returns `Bool`
while J returns `Int`. Existing `_assemble` starts with the first cell's
dtype and promotes when appending atoms; no atoms are appended in this case.
The checker preserves this difference explicitly. Boolean storage is outside
the proposed integer workload contract.

**Empty requests are rejected by pinned J**, rather than yielding an inferred
empty result. `(<.@-:)^:(i.0) seed` reports domain error 3 for the scalar,
fixed vector, and empty vector probes. Explicitly Float64 empty controls also
report domain error 3. There is consequently no J result shape or dtype to
copy. This differs from an empty *cell* with nonempty requests: the integer
empty-cell fixture infers shape `[6, 0]` and dtype `Int`. This trial does not
invent an empty-request prototype rule.

Other limits are checked without widening the fixture:

- **Shape changes:** J's `(2&{.)^:(0 1 2) 65 129 7` pads shorter cells with
  zeros to shape `[3, 3]`. This is outside the fixed-cell trial contract;
  independent scalar repetition does not by itself specify assembly rules.
- **Negative controls:** integer halving with floor has no available J inverse
  in this probe; exponent `_1` gives domain error 3. Plain halving does have
  an inverse: `(-:)^:(_1) 64` returns integer `128`. This trial adds no inverse.
- **Noninteger controls:** J rejects `1.5` with domain error 3 but accepts
  integral Float64 controls `0.0 1.0 3.0`, returning integer `65 32 8`.
  Mojj's scalar repetition requires integer literal syntax and rejects `3.0`.
- **Mojj source:** runtime parser probes reject array, computed empty,
  negative, fractional, integral-float, and above-1024 controls. This is the
  existing scalar grammar; the checker does not add power-array syntax.

These are **fixtures, not a public power-array implementation**. The Python
checker generates fixed scalar calls; it accepts no user-supplied recurrence
or requests. Higher-rank request arrays/cells, dyadic repetition, changing
cell shapes, inverse discovery, fractional seeds, signed block sizes,
large-integer rounding, overflow, and performance remain unverified. No
performance or optimization claim is made.

## Verification record

Verified December 10, 2026 (America/New_York) on macOS arm64 with
Mojo 1.1.0 (`8189361e`, the repository pin), using `--fp-mode contract=off`
and the shared source checkout at baseline
`4101239b9ab9f19e0e9955c87aab38311f8e72a1`. Pre-existing edits to the parser,
string runtime, and scientific modules were present; this is not evidence
for a pristine baseline or a packaged build. Pinned J identifies itself as
`j9.6.3/j64arm/darwin/commercial/www.jsoftware.com/2026-02-02T04:34:00/clang-17-0-0/SLEEF=1`.
The grouped command checks the twelve cases above, six J domain errors,
three successful J boundary witnesses, and six Mojj parser rejections.
Core `test`, `demo`, and `package-smoke` suites are intentionally skipped:
this change owns only this trial directory and changes no library code.
