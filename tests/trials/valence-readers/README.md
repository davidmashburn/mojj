# Decrement versus at-most: retained reader trial

The 22 December 2026 decision in
`project-planning:plans/predictable-arguments.md` gives English `decrement` one
argument and `less_equal` / `le` two. Wrong argument counts are rejected, including
required calls inside trains and modifiers. The J glyph `<:` retains both
decrement and comparison. The [checker](check.py) tests these contracts and valid
repairs from the earlier trial. No reader results are implied.

[Card A](card-a.md), [card B](card-b.md), the [facilitator key](answer-key.md), and
[verification.txt](verification.txt) retain the **17 December historical trial**.
Card B also restricted `<:` to comparison; that part is not the current decision.
The reader response gate has been superseded. No participants, outreach, wrong
predictions, reader timings, or repair success rates have been recorded.

## Historical proposal and context

The trial nominated **decrement / at-most comparison** for a
specification-comprehension trial. Mojj then accepted both meanings through
`less_equal`, `decrement`, `le`, and `<:`. Subtracting one from a number and testing
a relation are distinct operations: `less_equal 8` is Int 7, while
`3 decrement 5` is Bool true. A dropped left operand can silently change both
operation and dtype. No wrong reader predictions have been measured.

The candidate assigned the existing spelling `decrement` to the unary operation
and `less_equal` / `le` / `<:` to the binary operation. No additional spelling is
justified for this first comparison: these aliases already name the operations.
In particular, adding `at_most` would reserve a currently legal session binding;
the checker demonstrates that collision with a noun valued 17. Existing word
aliases are already reserved, so this candidate adds no namespace collision.

The historical request was V3 in `plans/work-packages.md`, read with
`research/verb-valence.md` and `research/valence-reader-trial.md` at
`origin/project-planning` = `9d6b4c2195e03658f46d4a76bfb031f87573c15d`.
Reproduce the context with `git show <that-revision>:<path>`.
The earlier cards address sign/multiplication and square/NAND; they are not
copied here. The broader valence study supplies the decrement/comparison
hypothesis but no reader results for it. This trial does not repeat the
primitive-basis leaf/derivation audit or change its counts. Negate/subtract is
left out: it is the study's related-pair control, not the distinct pair requested.

## Run the current regression checks

From the repository root, with the pinned Pixi environment:

```sh
python3 tests/trials/valence-readers/check.py
```

The checker generates one temporary Mojo driver **inside this directory**, builds
it with `pixi run mojo build --fp-mode contract=off -I src`, executes it, and
removes source and binary. It needs no J runtime, network service, or participants.
Pixi may need to populate its normal dependency environment. Output identifies
the checked revision and changed runtime/corpus/toolchain files.

The checker retains every earlier expression. Supported scalar calls still have
rank, dtype, and value assertions; changed calls have exact diagnostic assertions
in both ordinary and session parse modes. The five conflicting card calls,
unary `less_equal bind identity`, `decrement insert` on a singleton, and unary
`less_equal` on a float or vector must fail. Valid spellings exercise the same
float, vector, bond, and singleton paths. Each alias is checked at both argument
counts, including both supported glyph calls. English leaf descriptions retain
their spelling. Binding validation and the missing-right parse check remain.
`at_most` is still a legal binding, checked by assigning and reading noun 17.

The December 23 run covered 92 tracked scripts and found 34 target lines
in 12 files. Both `copy-segmented.mojj` and `mean-dyad-split.mojj` use
`decrement sourceItems` as a monad. All 142 reference cases retained their expected roles, including
both uses of the J glyph below.

## Historical evidence and corpus observations

The retained snapshot [verification.txt](verification.txt) records macOS arm64,
Mojo 1.1.0 (`8189361e`), runtime/corpus/toolchain unchanged from
`d16f8e5cfa2bb07fb2bea241b49ec9bece18c8e5`. It is not evidence that the updated
checker or current argument contracts passed.

| Counted population on 17 December | Historical observation | Historical card-B role review |
| --- | --- | --- |
| All 142 entries of `tests/reference/cases.json`, parsed by Mojj | 2 target-bearing cases, 2 target nodes | `at-most` (`2 <: 2`) retains its binary role; `decrement` (`<: 4`) needs `decrement 4`: 1 unchanged, 1 spelling edit |
| 87 tracked `.mojj` files under `tests/` and `examples/` | 32 matching lines in 10 files | 27 unary `decrement` and five binary `less_equal` uses retain their roles |

The checker continues to pin each file’s count, spelling and relevant syntax tree edges.
The 27 unary calls include 22 in `iota-signed-rank2`, two in `iota-witness`
and one each in `copy-checked`, `mean-dyad-bounded` and `scalar-derivations`.
The five comparisons illustrate why the parent of the verb matters.

- `moveaxis-list` calls the comparison directly.
- `comparison-reflect` applies reflex, which uses both arguments of the comparison.
- `copy-fold-vector` places the comparison in the middle of a fork.
- `copy-gather` and `copy-scalar` place `less_equal table` in the middle of
  a fork. That position calls the derived verb with two arguments, so the
  comparison runs across pairs of items.

The checker parses every reference case and executes both target-bearing cases.
Both glyph spellings retain their roles under the current decision. Under
historical card B, **one of 142 reference cases needed a spelling edit** because
`<: 4` would have been forbidden. The other 140 cases had no target kind and were
parsed only.

The script scan counts repeated fixture lines. It strips assignment targets
and expands the reviewed prior verb definitions with the prompt’s own
`expand_verbs` before parsing each selected phrase. Other names are treated
as nouns. It does not execute whole sessions, resolve modules or count
embedded Mojo/Python strings, documentation, untracked files or generated
programs. New matching files, counts or unrecognized roles require review.

## Historical implementation observations

This table records the pre-change implementation examined for the trial. The
updated checker requires separate English argument contracts and descriptions,
while retaining `Kind.LESS_EQUAL` and the established glyph behavior.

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

## Historical administration protocol

This protocol belongs to the retained comparison. It is not evidence of the
implemented language or a prerequisite for the 22 December decision.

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

**Historical status:** no participants or outreach. Confidence was high in
the recorded local parser/execution observations, and unestablished for reader benefit.
Reader errors, successful repairs, and failure to reuse useful phrases could
change the design recommendation. Full `test`, `demo`, `package-smoke`, live J
comparison, whole-script execution, exhaustive dtype/domain/overflow testing,
interactive CLI/module binding tests, and performance checks were skipped; only
trial files changed. The compiler emitted the existing unreachable-code warnings
in `strings.mojo`; the historical fixture assertions passed. Those results do not
verify the updated checker. New runs must report their own revision and results.
