# Facilitator key — do not give to readers

Card A describes current Mojj. Card B is a paper contract using existing
spellings; its rejections have **not** been executed by a new parser or dialect.
`check.py` executes every A answer and every repair below through current `Expr`,
asserting scalar rank, noun dtype, and value. B answers follow the explicit
argument contracts and the displayed train rules; they are specification answers.

| ID | A: current value and required target role | B | Repair under B |
| --- | --- | --- | --- |
| 1 | Int 7; unary decrement | Unsupported | `decrement 8` → Int 7 |
| 2 | Bool true; binary at-most | Unsupported | `3 less_equal 5` → Bool true |
| 3 | Bool true; hook's left verb is binary at-most | Bool true | Unchanged |
| 4 | Int 15; hook's right verb is unary decrement | Unsupported | `(plus decrement) 8` → Int 15 |
| 5a | Int 15; fork's left branch is unary decrement | Int 15 | Unchanged |
| 5b | Int 9; fork's left branch is binary at-most, then true + 8 | Unsupported | `3 (less_equal plus identity) 8` → Int 9 |
| 6 | Bool true; fork's center is binary at-most | Unsupported | `(identity less_equal identity) 8` → Bool true |

There are **seven predictions**: five role conflicts (1, 2, 4, 5b, 6) and two
preserved train calls (3, 5a). A needs no repairs for the six numbered items.
In 5, A's unchanged train supports both calls. Under B the `decrement` version
serves the unary call and the `less_equal` version serves the binary call.
This shows loss of this particular reusable train; it does not prove that no
other formulation can serve a larger task, nor that readers need this pairing.

For the final intent task, A returns Int vector `[3, 7, 11]`, shape `[3]`, which
fails the comparison intent. B says unsupported. Both cards can express the goal
as `6 less_equal samples`, yielding Bool vector `[false, true, true]`, shape `[3]`.
The checker substitutes the literal vector for `samples`. Current `3 less_equal`
already fails to parse; it is deletion of the **left** operand that silently
changes the operation. Actual diagnostic recovery under B remains untested.

## Additional checked controls (not reader questions)

| Expression or operation | Current result | Consequence under the paper contract |
| --- | --- | --- |
| Each of `less_equal`, `decrement`, `le`, `<:` parsed alone | `Kind.LESS_EQUAL`; description `less-equal` | Written alias is already lost at kind dispatch |
| Each alias called on `8`, and between `3` and `5` | 7 and true | Both roles currently work through every alias |
| `2 <: 2`; `<: 4` | Bool true; Int 3 | First survives B; second needs `decrement 4` |
| `(3 bind less_equal) 8` | Bool true | Survives B: outer monad supplies a binary comparator |
| `(less_equal bind identity) 8`; `3 (less_equal bind identity) 8` | Int 7; Bool true | Unary bond needs a different spelling; binary bond survives |
| `decrement insert 8` | Int 8 | Combiner is not called on a singleton. A future policy requiring binary operands must check before that bypass; no such validation was implemented here |
| `less_equal 2.5` | Float64 1.5 | Only an example of current numeric behavior, not exhaustive dtype coverage |
| Assign noun 17 to `less_equal`, `decrement`, `le`, `<:` | Each refused: `reserved or invalid name: …` | Three word aliases are already reserved; glyph is not a usable name |
| Assign noun 17 to `at_most`, then read `at_most` | Int 17 | Adding that new spelling would break a currently legal binding |

The binding probes call the CLI's actual `Session.assign` validation and
`evaluate` implementation, not the interactive Python prompt. They do not audit
every module-local or host-language binding. Card B adds no reserved name.

Current results are backed by [verification.txt](verification.txt). No readers,
reader timings, wrong predictions, or repair success rates have been observed.
