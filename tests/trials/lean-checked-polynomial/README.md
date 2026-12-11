# Checked Int64 polynomial rewrite obligation

This trial advances the machine-arithmetic obligation in
`origin/project-planning:plans/lean-rewrite-checks.md` for the existing extractor
fixture:

```text
((x + 1) * (x + 1)) - (x * x)    ->    [1, 2]    ->    (2 * x) + 1
```

The source succeeds **exactly** for `-3037000499 ≤ x ≤ 3037000498`; on those
inputs source and checked Horner both return `2*x+1`. Unconditional replacement
changes failure into success at both adjacent inputs. A guard using precisely
that interval, with fallback to the original source, preserves the modeled
result and failure constructor for every Int64 input. This is trial code,
not an optimizer or a proposed new public feature.

## Reproduce

From the repository root, with the existing Pixi environment and installed
`leanprover/lean4:v4.36.0`:

```sh
pixi run python tests/trials/lean-checked-polynomial/check.py --record
```

The runner uses `elan run leanprover/lean4:v4.36.0 lean`, without `--install`.
There are no new dependencies, Lake project, mathlib, or changes to the pinned
Mojo 1.1.0 toolchain. Omit `--record` to check without replacing retained evidence.
The runner automatically removes temporary fixtures and deliberate false proofs;
timeouts kill its whole subprocess group.

Independent replays of the proof and captured native inputs:

```sh
(cd tests/trials/lean-checked-polynomial && lean CheckedPolynomial.lean)
(cd tests/trials/lean-checked-polynomial && lean checked/Checked.lean)
pixi run mojo run --fp-mode contract=off -I src tests/trials/lean-checked-polynomial/native_checks.mojo tests/trials/lean-checked-polynomial/checked/inputs.txt
pixi run mojo run --fp-mode contract=off -I src tests/trials/lean-rewrite-checks/export_polynomial.mojo tests/trials/lean-checked-polynomial/checked/fixture.tsv
pixi run mojo run --fp-mode contract=off -I src tests/trials/polynomial/test_polynomial.mojo
```

## Claims and correspondence

[CheckedPolynomial.lean](CheckedPolynomial.lean) models exact `Int` arithmetic
followed by a signed Int64 range check at **each intermediate**, as in
`src/mojj/_verb_base.mojo`'s Int128 checked helpers. `Except Failure Int` retains
addition/subtraction/multiplication failure classes and short-circuits in source
order. `source` evaluates both copies of `x+1`, their product, `x*x`, then the
subtraction. `horner` starts with coefficient `2`, checks `2*x`, then checks
addition of `1`, matching `CheckedPolynomial.evaluate_int` for `[1, 2]`.

The main theorems establish:

- `square_fits_iff`: the exact checked square interval is
  `-3037000499..3037000499`.
- `source_success_iff`: `source x = ok v` iff
  `-3037000499 ≤ x ≤ 3037000498` and `v = 2*x+1`. This checks the addition,
  both products and final subtraction, not just the final mathematical value.
- `horner_success_iff`: `horner x = ok v` iff
  `-4611686018427387904 ≤ x ≤ 4611686018427387903` and `v = 2*x+1`.
- `successful_agreement_iff`: both succeed with the same value precisely on
  the source interval. Agreement here means **successful** agreement; both
  evaluations also fail on some other inputs.
- `guarded_eq_source` / `guard_preserves_failures`: the guarded dispatch equals
  the source's complete modeled result, including its failure constructor.
- Kernel-checked concrete endpoint, adjacent-counterexample and extrema laws.

The [runner](check.py) freshly calls the **unchanged**
[existing exporter](../lean-rewrite-checks/export_polynomial.mojo). It reuses
that trial's strict decoder, independently authored first tree/vector fixture,
and mathematical model. The exporter saves the ordered source tree before
extraction and checks the private extractor against the public API. The new
[correspondence fragment](correspondence.inc) interprets that actual tree with
checked operations and the actual vector in native descending Horner order.
The standalone generated [Checked.lean](checked/Checked.lean) proves their
correspondence to this model, the mathematical identity, the exact checked
success condition, and guarded equivalence. No manually substituted coefficient
vector supplies the positive proof.

The independent Python calculation uses `math.isqrt(Int64.MAX)`:

```text
3037000499² = 9223372030926249001 ≤ 9223372036854775807
3037000500² = 9223372037000250000 > 9223372036854775807
```

Intersecting the bounds on `x` and `x+1` yields the proposed source endpoints.
The Python oracle separately executes the exported tree with arbitrary-precision
integers and checks every intermediate; it does not merely apply this interval.

## Native evidence and rejection controls

[native_checks.mojo](native_checks.mojo) binds an actual scalar `Noun(Int)` in
`Session`, evaluates the real source phrase, and invokes
`CheckedPolynomial(SOURCE).evaluate_int(x)` from that **same** phrase. It also
evaluates the explicitly simplified Mojj phrase, a trial-only guarded fallback,
and three intermediate probes (`x+1`, left product, right product). Dtype and
scalar shape are checked on every successful expression result.

The 39 distinct inputs cover neighborhoods of both source endpoints, both
Horner endpoints, Int64 extrema, and `-5..5`: **273 path/probe comparisons**.
Every value and full error string matches the independent oracle. The native
guarded fallback equals the source's full result string in every sample.

| Input | Source observation | Checked Horner / simplified phrase |
| --- | --- | --- |
| `-3037000500` | Left product fits; right product overflows | Both succeed: `-6074000999` |
| `-3037000499` | Succeeds: `-6074000997` | Same value |
| `3037000498` | Succeeds: `6074000997` | Same value |
| `3037000499` | Left product overflows; right product fits | Both succeed: `6074000999` |
| `Int64.MIN` | `x+1` fits, then left product overflows | Both fail on multiplication |
| `Int64.MAX` | First `x+1` overflows, before either product | Both fail on multiplication |

The checker audits **22 theorem axiom reports**; the only logical axioms allowed
are `propext`, `Classical.choice`, and `Quot.sound`. All successful proof sources
are scanned for unfinished/unproved or unchecked proof mechanisms. Four rejection
controls cover a false specialization required by unrestricted replacement,
`sorryAx`, a custom unproved axiom, and missing reports. The false specialization
must fail with Lean's **“decide … is false”** diagnostic; a syntax/import/tool
failure cannot count. Source scans independently reject both unfinished and
custom-axiom controls. The normal checker accepts no Lean warnings or extra output.

The unchanged polynomial acceptance trial also passed, retaining its recognition,
canonicalization, intermediate-overflow, error-byte, preservation and Float64
checks. Its three existing unreachable-code compiler warnings from `strings.mojo`
are preserved in [polynomial-check.txt](checked/polynomial-check.txt).

## Evidence and boundaries

[verification.md](verification.md) reconciles the requested obligations.
[results.json](checked/results.json) records the timestamp, Git base, toolchain
versions, commands, theorem audits, rejection outcomes and source hashes. The
[artifact](checked/artifact.jsonl), [axiom reports](checked/lean-check.txt),
[native TSV](checked/native-check.tsv), [oracle traces](checked/oracle.json), and
[false-law rejection](checked/unrestricted-rejection.txt) are retained. TSV columns
are `x`, `source`, `horner`, `simplified`, `guarded`, `plus_one`, `left_product`,
`right_product`; its final line is the native success marker. Each successful run
verifies that its 95 relevant source/configuration hashes stayed unchanged.

**Formal boundary:** Lean proves the checked model and the exported pair, not
Mojj's compiler, parser/lowering, exporter/decoder, native evaluation, or all future
extractor outputs. Their correspondence is independently mapped and finitely
exercised. Exact Int arithmetic models Int128 widening: sums/differences of Int64
operands and their products fit Int128, but that native implementation/compiler
fact is reviewed, not formally verified here. Tree literals and input bindings
come from the validated Int64 fixture; malformed trees/other vectors are outside
this checked trial.

**Diagnostics boundary:** model failures retain only the arithmetic operation,
not byte positions, strings, stack traces, allocation failures or exception
identity. Native source uses `Int overflow in addition/multiplication` while
Horner uses `Int overflow in polynomial integer Horner` for either step. Matching
failure alone does not prove matching diagnostics. This guard preserves exact
native error strings on the tested inputs by falling back to the source; the
universal Lean law concerns its coarser modeled failure constructor.

Confidence is high for the stated model laws and sampled native correspondence;
a native/model mismatch or changed lowering/arithmetic order would require
revisiting the connection. Native execution was on macOS arm64, not Linux.
Float64 correctness, runtime/space performance, generic rewrite safety, all
machine inputs natively, and core-wide regression coverage were not established.
The full `pixi run test`, `pixi run demo`, and `pixi run package-smoke` suites were
skipped because all changes are confined to this trial. No core/library edits,
new public features/dependencies, commits, pushes, or delegated work were made.
