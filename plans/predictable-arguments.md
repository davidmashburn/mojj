# Predictable arguments in Mojj

**Decision, 22 December 2026.** Make English phrases readable without memorizing a second, unrelated meaning for a word. The first implementation starts from main at `ea4474a` on `feat/predictable-arguments`. The discussion used `a1edce7`, which has the same parser, verbs and modifiers. This decision supersedes the reader-response gate for these changes in the [earlier study](../research/verb-valence.md) and [reader trial](../research/valence-reader-trial.md). No reader results are implied.

## Where did the other argument go?

Read `minus 5` as “subtract five from zero.” In ordinary arithmetic, a missing left argument can come from the operation's family.

- Addition and subtraction start from zero. `plus 5` gives 5 and `minus 5` gives −5.
- Multiplication and division start from one. `times 5` gives 5 and `divide 5` gives 0.2. Spell the sign of a number `sign`.
- Zero and one preserve the input for addition and multiplication. Subtraction and division produce the additive and multiplicative inverse where defined. Zero is a right identity for subtraction and one for division. Neither is a two-sided identity for those operations.

A familiar convention can also supply the missing argument. Read `root 25` as `2 root 25`. Natural logarithm and exponential use base e. Some useful operations have their own names for a fixed argument, such as increment (add one) and complement (subtract from one).

These are reading rules. Preserve the actual kernels, ranks, errors and types where the semantics agree. For example, unary minus negates positive floating zero to negative zero, whereas subtracting positive zero from positive zero gives positive zero. Unary plus preserves Boolean data even when binary addition would promote it. Do not replace these kernels with literal arithmetic. For unary English multiplication, use the behavior of multiplication by integer one, including numeric promotion.

## The input itself can supply the missing argument

For one input `y`, start with a two-argument operation F.

- Reflex uses the input twice. `(times reflex) 3` computes 3 × 3 = 9.
- A hook transforms the right copy. `(times square) 3` computes 3 × 9 = 27.
- A fork transforms both copies. `(double times square) 3` computes 6 × 9 = 54.

In formulas these are `y F y`, `y F (G y)` and `(H y) F (G y)`. Pass an input through unchanged to recover the simpler one-input patterns from the fork. Square and double are multiplication and addition with the input repeated.

With two inputs a hook computes `x F (G y)`. A reflex swaps the inputs to give `y F x`. A fork gives both inputs to each outer verb. The one-input analogy does not license rewriting every train. Preserve expression structure, descriptions, evaluation order, rank and differentiation.

## Changes and checks

1. Keep familiar defaults for plus, minus, divide, root, log and power. Give English `times` the one default and reserve `sign` for the old sign operation. Keep J symbols available with their established meanings, including unary `*` for sign. This deliberately differs from the older binary-only multiplication proposal. Check session binding collisions and distinguish the spellings in explanations.
2. Separate English square from NAND, double from NOR and tally from copy or filter. Split the other explicit English pairs where the words already name different operations, including comparisons, rounding, magnitude, match and array operations. Keep `sqrt` for square root. Reject the wrong argument count with a useful diagnostic, including inside trains, modifiers, definitions and optimized calls. Preserve the J glyph operations and existing low-level Mojo kernels. Do not invent new vocabulary for every glyph in this pass.
3. Test direct and implicit calls, compile-time expressions, sessions, explanation, exceptional values, array shapes and empty inputs. Update examples, syntax documentation and the primitive evidence affected by the new grammar. Run the pinned test, demo and package-smoke tasks serially. Retain checks and report anything left unverified. Review against these criteria before publication.

The five earlier two-input research questions concerned deriving NAND, NOR, copy, generalized transpose and the two-input mean phrase from a smaller vocabulary. Those operations already run. Renaming words does not prove that an equivalent phrase exists for every input, rank and empty case. Keep those proofs separate from this language change. Also leave new glyphs, wholesale changes to derived sum and mean, and rewriting hooks into forks for separate decisions.
