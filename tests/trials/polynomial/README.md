# Explicit checked scalar polynomials

This trial extracts a polynomial from the current parser's authored scalar tree.
Extraction is an explicit preparation step. It does not alter ordinary evaluation
or the phrase's description.

```mojo
from mojj.polynomial import CheckedPolynomial

var p = CheckedPolynomial("(square of (identity plus 1:)) minus square")
print(p.coefficients())                 # [1, 2], ascending powers
print(p.derivative().coefficients())    # [2]
print(p.evaluate_int(-3))               # -5, checked integer Horner
print(p.evaluate(4.0))                  # 9.0, Float64 Horner

var q = CheckedPolynomial("3 + ((2 * x) + (5 * (x * x)))")
print(q.coefficients())                 # [3, 2, 5]
print(q.derivative().coefficients())    # [2, 10]
```

The opt-in module is [polynomial.mojo](../../../src/mojj/polynomial.mojo).
`CheckedPolynomial(source, variable="x", max_degree=32, coefficient_budget=4096)`
accepts a scalar sentence with one chosen name or a monadic verb with an implicit
input. Integer constants, identity, addition, subtraction, multiplication and
monadic `square` are supported. Composition (`of`, `atop`, verb `&`), arithmetic
forks/hooks, noun bonds and reflex are accepted when their scalar roles reduce to
those operations. Authored modifiers may share supported subexpressions. This is
a bounded subset, not a test for every mathematically polynomial phrase: powers,
`increment`/`decrement`, division, other calls and dyadic `square` are rejected.
Write `(identity plus 1:)` and `(identity minus 1:)` for these increments.
Noun operands inside derived verbs must be integer constants; free names there
are rejected to keep them separate from the verb's implicit input. For example,
`x&+` rejects, while `3&+` extracts `[3, 1]`.

The result has nonempty checked Int64 coefficients (`Int` on both supported
platforms), with trailing zeros removed and zero represented by `[0]`. The
`coefficients()` accessor returns a copy. `source()` retains the original text,
including on derivative results where it records provenance. Underscore members
and the `_canonical` constructor are implementation details.

Addition/subtraction align degrees; multiplication convolves with checked products
and checked accumulation. A bound is checked before allocating each coefficient
vector. The allocation budget counts the cumulative coefficient slots constructed,
including copies, rather than only the final degree or live storage. The hard
ceilings are degree 64 and budget 65,536; the existing parser also bounds source
length, AST size and nesting. Degree/budget limits apply to intermediates, so even
later cancellation may not rescue a rejected expansion. Each extraction error
identifies the original byte offset, token and reason. Syntax errors retain the
parser's own diagnostic. No session values are read.

The coefficient derivative uses the existing array phrase:

```mojj
behead times (behead of iota of tally)
```

Read this as “drop the constant, multiply by the remaining degrees.” Constants
take the explicit `[0]` path. Array integer multiplication checks overflow; a
failure reports the originating phrase's root byte offset. No new derivative
primitive is introduced. Integer Horner checks each multiply/add. Float64 Horner
converts the Int64 coefficients and uses separate rounded multiply/add operations,
including an arithmetic fence on each product.

## Reproduce the checks

Run from the repository root with the pinned Mojo 1.1.0 environment:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/trials/polynomial/test_polynomial.mojo
pixi run python tests/trials/polynomial/oracle.py
pixi run python tests/trials/polynomial/benchmark.py --output /tmp/polynomial.csv
```

The trial is deliberately separate from the shared task registry. The handwritten
fixtures cover both acceptance polynomials, signed reuse, zero, constants,
complete cancellation, shared AST nodes, Int64 endpoints, degree and allocation
limits, overflow in each extraction operation, derivative overflow and integer
Horner overflow. Unsupported-call and second-variable rejection checks preserve
normal evaluation, and the verb checks preserve `Expr.describe()`.

The default independent oracle checks 250 generated trees plus three baseline
trees, each as both a scalar sentence and a monadic phrase: 506 phrase cases
(354 distinct sources; repeated generated cases are retained). It
recovers coefficients by rational Lagrange interpolation of exact integer
evaluations. It obtains derivative samples by exact dual arithmetic on the source
tree, then independently interpolates them. It compares both vectors and their
integer/Float64 Horner results at `-3, -1, 0, 1, 2, 4`. The seed is `20261210`;
`--count` changes the generated-tree count. Temporary fixtures are removed on exit.

## Numerical contracts

The handwritten Mojo trial reproduces these with `--fp-mode contract=off`:

| Phrase and input | Source evaluation | Expanded Float64 Horner | Exact value |
| --- | ---: | ---: | ---: |
| `(x + 1)^2 - x^2`, `x = 2^53` | `0` | `2^54` | `2^54 + 1` |
| `(x - 1)^20`, `x = 1 + 2^-10` | `6.223015277861142e-61` | `-1.2973844221164654e-11` | `2^-200` |

The first Horner result is one below the exact integer; integer Horner returns
`18014398509481985` exactly. In the second example, the factored source is exact
for this input and cancellation dominates expanded evaluation. A coefficient
representation does not promise the original machine arithmetic, improved
accuracy, or a speedup.

## Timing method

`benchmark.py` builds one `-O3 --fp-mode contract=off` native executable and times
the same varying scalar inputs through the original compiled `Expr`, the prepared
coefficient evaluator and a hand-written simplified expression. Each arm crosses
one non-inlined function boundary, consumes every result with `keep`, and
accumulates a checksum. Before timing the repeated arms it checks source/hand
agreement and, for the difference example, source/Horner agreement. The near-root
control reports the maximum absolute source/Horner discrepancy over its inputs.
The `Expr.apply` arm includes its normal scalar `Noun` wrapping/unboxing; the
Horner and hand-written arms consume Float64 directly. These timings compare
those APIs, not just their arithmetic instructions.

Extraction (including parse) and derivative construction have separate timings;
each includes consumption of the constructed polynomial. The cold observation
includes extraction plus one evaluation, excluding compilation/process startup.
It is the first extraction for that case in the process; allocator and CPU caches
are not reset between cases. Source/hand first-call latencies are not isolated.
Repeated batches use 1, 16, 256, 4,096 and 65,536 evaluations. Seven samples
alternate arm order; preparation uses 200 repetitions per sample. The first
sampled batch where median extraction plus median Horner time beats median source
time is reported as a sampled break-even. It is not an exact crossover, and a
single-use timing or very short batch is timer-limited. Derivative construction
is not included in the reuse threshold because evaluation does not require it.

The CSV and a `.txt` sidecar retain the raw samples, toolchain, flags, host and
summary at the requested output path. The driver removes its temporary native
executable. Host-specific measurements and verification limits are recorded in
[verification.md](verification.md).
