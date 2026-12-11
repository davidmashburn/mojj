# Decrement versus at-most: one reader trial

This nominates **decrement / at-most comparison** for a specification-comprehension
trial, not for a language change. Current Mojj accepts both meanings through
`less_equal`, `decrement`, `le`, and `<:`. Subtracting one from a number and testing
a relation are distinct operations: `less_equal 8` is Int 7, while
`3 decrement 5` is Bool true. A dropped left operand can silently change both
operation and dtype. No wrong reader predictions have been measured.

The candidate assigns the existing spelling `decrement` to the unary operation
and `less_equal` / `le` / `<:` to the binary operation. No additional spelling is
justified for this first comparison: these aliases already name the operations.
In particular, adding `at_most` would reserve a currently legal session binding;
the checker demonstrates that collision with a noun valued 17. Existing word
aliases are already reserved, so this candidate adds no namespace collision.

The request is V3 in `plans/work-packages.md`, read with
`research/verb-valence.md` and `research/valence-reader-trial.md` at
`origin/project-planning` = `9d6b4c2195e03658f46d4a76bfb031f87573c15d`.
Reproduce the context with `git show <that-revision>:<path>`.
The earlier cards address sign/multiplication and square/NAND; they are not
copied here. The broader valence study supplies the decrement/comparison
hypothesis but no reader results for it. This trial does not repeat the
primitive-basis leaf/derivation audit or change its counts. Negate/subtract is
left out: it is the study's related-pair control, not the distinct pair requested.

## Reproduce the current evidence

From the repository root, with the pinned Pixi environment:

```sh
python3 tests/trials/valence-readers/check.py
```

The checker generates one temporary Mojo driver **inside this directory**, builds
it with `pixi run mojo build --fp-mode contract=off -I src`, executes it, and
removes source and binary. It needs no J runtime, network service, participants,
or language changes. Pixi may need to populate its normal dependency environment.
The checked snapshot is [verification.txt](verification.txt): macOS arm64,
Mojo 1.1.0 (`8189361e`), runtime/corpus/toolchain unchanged from
`7aaddf95e24b1830bc1f0c482f9f31d5568161d0`.

| Counted population | Current observation | Candidate role compatibility, not executed rejections |
| --- | --- | --- |
| All 142 entries of `tests/reference/cases.json`, parsed by Mojj | 2 target-bearing cases, 2 target nodes | `at-most` (`2 <: 2`) retains its binary role; `decrement` (`<: 4`) needs `decrement 4`: 1 unchanged, 1 spelling edit |
| 48 tracked `.mojj` files under `tests/` and `examples/`, lexical alias prefilter | 25 matching lines in 3 files; selected right-hand sides parsed by Mojj with session names enabled | All 25 contain unary `decrement`, retaining their role |

The three script counts are 22 in
`tests/trials/primitive-basis/iota-signed-rank2.mojj`, 2 in
`tests/trials/primitive-basis/iota-witness.mojj`, and 1 in
`tests/trials/primitive-basis/scalar-derivations.mojj`.
The checker asserts their identities, counts, spelling, and direct unary parent
nodes; a new target structure stops for manual review. It also asserts the two
reference case identities and their direct call roles, and executes their values.
Thus the bounded reference impact is **1 of 142 cases requiring an edit**, not an
estimate of external migration cost. The other 140 reference cases have no target
kind; their values were not rerun.

The script scan counts repeated fixture lines, not independent algorithms. It
strips a simple noun assignment target, parses selected lines without evaluating
their surrounding sessions, and checks only the currently observed direct calls.
The lexical prefilter is not a module resolver. It excludes embedded Mojo/Python
expression strings, Markdown examples, untracked files, external programs, and
arbitrarily generated phrases. Source-linked host/alias tests below were inspected,
not counted in that denominator. No existing target-bearing corpus train was found
in these populations; the new train probes are deliberately constructed controls.

## Affected implementation and existing coverage

| Location | What it establishes / boundary for any later implementation |
| --- | --- |
| [`_syntax.mojo`](../../../src/mojj/_syntax.mojo), `Kind.LESS_EQUAL`, word tokenizer and `<:` token branch | Four aliases collapse to one kind before evaluation. A spelling-specific contract cannot be recovered from that kind alone |
| [`predicates.mojo`](../../../src/mojj/predicates.mojo), `_Comparison` / `LessEqual` | Unary checked decrement (Float64 subtraction on floats); binary ordered comparison returns Bool. These numeric/domain/shape semantics are not changed by the paper contract |
| [`_atomic.mojo`](../../../src/mojj/_atomic.mojo) and [`strings.mojo`](../../../src/mojj/strings.mojo), `_Syntax` / `_Verb` | Atomic array agreement and dispatch; all aliases describe as `less-equal`. Alias description equality does not establish distinct argument contracts |
| [`verbs.mojo`](../../../src/mojj/verbs.mojo), `Hook`, `Fork`, noun bonds, `Insert`; [`modifiers.mojo`](../../../src/mojj/modifiers.mojo), `BondVerbs` | Outer unary calls can require binary target calls. Both outer counts can also need different roles at the same written occurrence. Singleton insertion bypasses its combiner |
| [`_session.mojo`](../../../src/mojj/_session.mojo), `validate_name`, `Session.assign`, `evaluate` | Actual binding validation used by the CLI; the three word aliases are reserved, `at_most` is available |
| [`test_p2_expr.mojo`](../../test_p2_expr.mojo), numeric/predicate vocabulary; [`SYNTAX.md`](../../../docs/SYNTAX.md) | Existing decrement/comparison behavior and description-equivalence tests. This trial adds role prediction and repair controls; it does not replace those tests |

In particular, `(less_equal identity) 8` calls the target **dyadically**, whereas
`(plus less_equal) 8` calls it **monadically**. The two calls of
`decrement plus identity` expose a real expressiveness cost of the candidate:
one existing train would need two spellings for its left branch. The bond and
singleton controls are in the [separate key](answer-key.md).

## Administer without the analysis or key

Give each reader only [card A](card-a.md) or [card B](card-b.md), with the repair
sheet initially hidden. Randomize assignment, balancing prior J/Mojj experience
where practical; use the same reference time and help policy. Do not identify a
preferred contract. Record seven first predictions before allowing execution,
revealing intent, or showing the key. If using a within-reader follow-up, record
order and treat practice/transfer as a limitation rather than pooling it with
independent first answers.

Keep raw counts separate: five conflict predictions, two preserved train calls,
role/count explanations, confidence, completed repairs, recognition of the final
intent mismatch, loss of train reuse, time, lookups, and help. Record participant
count and prior experience. A rejection without a completed repair is not
successful recovery. This paper exercise cannot measure an actual new diagnostic
or editor workflow. A larger, counterbalanced item set is needed for generalization;
it does not test Unicode, notation preference, or every modifier.

**Status:** no participants, outreach, or adoption decision. Confidence is high in
these local parser/execution observations, and unestablished for reader benefit.
Reader errors, successful repairs, and failure to reuse useful phrases could
change the design recommendation. Full `test`, `demo`, `package-smoke`, live J
comparison, whole-script execution, exhaustive dtype/domain/overflow testing,
interactive CLI/module binding tests, and performance checks were skipped; only
trial files changed. The compiler emitted the existing unreachable-code warnings
in `strings.mojo`; the fixture assertions passed.
