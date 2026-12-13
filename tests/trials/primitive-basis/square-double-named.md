# Named square and double at the evaluator boundary

The four forward bodies can share **four distinct phrase leaves**. The new
NOR phrase removes `OR/D` from the five-leaf direct recipe union in
[square-double.md](square-double.md). The named Mojo adapter delegates whole
noun calls to these bodies and reproduces the tested rank, insertion and
diagnostic behavior. The four target meanings still count as retained for
whole substitution under the
[counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md).

| Named arm | Forward body | Billed phrase dependencies |
| --- | --- | --- |
| `SQUARE/M` | `times reflex` | `TIMES/D` |
| `DOUBLE/M` | `plus reflex` | `PLUS/D` |
| `SQUARE/D` | `complement of and` | `COMPLEMENT/M`, `AND/D` |
| `DOUBLE/D` | `norViaAnd` | `COMPLEMENT/M`, `AND/D` |

All four dependencies already occur in the ledger's retained population.
This reduces the recipe union by one distinct dependency. Even the older
five-leaf union added no new retained leaves. This trial gives no reduction
to the whole-language ledger population. The named arms keep their four
rows, and the ledger independently retains `OR/D`. An OR forward recipe
could apply `complement` to `norViaAnd` with the same two dependencies.
A whole OR substitution would also have to preserve its own contexts,
including its Bool-false empty insertion identity.

## NOR using AND and complement

The [runnable phrase](square-double-named.mojj) uses a Bool noun of all
true atoms with the same shape as the agreed output. Its recipe is

```text
allTrue is complement of (identity and complement)
pairTrue is allTrue of and
leftBit is (left and pairTrue)
rightBit is (right and pairTrue)
norViaAnd is ((complement of leftBit) and (complement of rightBit))
```

The first paired `and` checks prefix agreement and admission on exactly the
pairs that native NOR would visit. Its result is Bool even for zero output
pairs. `allTrue` sends each Bool bit `b` to `¬(b ∧ ¬b)`, preserving the
shape and dtype. Applying `and` to this result and either original operand
now checks only agreed pairs and yields that operand's admitted bits
extended over the agreed shape. Every complement in this recipe operates on
Bool. The final conjunction computes `¬x ∧ ¬y`. When there are no pairs,
every stage produces an empty result of the agreed shape. If the shapes
disagree, the first `and` detects it before reading atoms. The final fork
may recompute the all-true noun, with the same admission outcome each time.
The argument covers well-formed dense Bool, Int64 and Float64 nouns,
including arbitrary prefix-agreeing shapes, subject to successful
allocation of the intermediate arrays.

Applying `and bind complement` directly fails on the admitted Float64 value
`1.000000000000001` because numeric complement yields a nonzero residual.
Normalizing each whole input with `and reflex` first fixes that scalar case
but rejects `3 NOR emptyFloatVector` before discovering there are zero
pairs. The all-true noun supplies both agreement and the correct admitted
domain using existing phrase words. The alternative host-side experiment
used `AtomicKernel` and `boolean_value` before applying De Morgan on each
actual pair. It passed the initial native trial. The Mojj recipe makes that
extra adapter unnecessary and makes the dependency reduction admissible.

Assignment, grouping, forks, `left`, `right`, `identity`, `of` and
`reflex` are free wiring. Constructing all true atoms uses the two billed
Boolean operators. There are no derivation literals or additional billed
modifiers. Fixture values and `insert` in the runner exercise contexts.
They belong to the test, and `insert` would be a billed leaf in any recipe
that used it as a body operation. Within this four-leaf candidate,
removing `COMPLEMENT/M` leaves zero-preserving operations on all-zero
arguments. Removing `AND/D` leaves Int-preserving operations on successful
Int inputs, with no source of Bool output. These are obstructions to simply
deleting either Boolean operator from this candidate.

## Behavior the named evaluator keeps

The proposed seam is the pair of `_VerbAt` entries selected for
`Kind.SQUARE` and `Kind.DOUBLE` in
[strings.mojo](../../../src/mojj/strings.mojo). Leave authored and lowered
trees intact, including the spellings `square`, `nand`, `*:`,
`double`, `nor` and `+:`. At the implementation seam the normal
`monad` and `dyad` calls can delegate all value work on well-formed nouns.
The trial instantiates typed replacements locally and compares them with
native expressions. The parser, registry, optimizer and AD code used by
those expressions are the original ones.

| Retained behavior | Effect and accounting |
| --- | --- |
| Name, descriptions, node and valence dispatch | Keep the registry slots, AST kinds and `*:` / `+:` descriptions. This preserves parser depth accounting and optimizer and AD dispatch. A binding in Mojj is free wiring, but expands to its body and cannot preserve a registry kind. |
| Atomic ranks, full-noun forward dispatch | Advertise three atom ranks on each named adapter. Hand whole nouns to each forward body. An explicit rank lift or an `atop` caller can still evaluate a prototype. The smallest counterexample to a generic atomic lift as the body is the scalar pair `(3, 0.0)` versus scalar `3` with a rank-one empty Float64 right input. The latter has that same prototype, yet the bare native call succeeds with empty Bool. `rank` and `atop` would be billed if used in a recipe. |
| Boolean admission, dtype and frame assembly | This policy remains in public `AND/D` and is paid for there. The phrase reuses it before writing any new bits. Neither a private Boolean conversion nor a host predicate provides an unbilled step in the recipe. |
| Empty insertion and nonempty folds | Retain the noun-independent `nand` / `nor` absence-of-identity errors. Their recipes have the default derived-verb error. The adapter's dyad suffices for real fold steps. A single item can bypass Boolean admission, and two rows of width zero fold to empty Bool. Zero rows consult the identity even when row width is zero. |
| Checked arithmetic and error labels | Bool promotion, Int64 checked addition or multiplication, first failing atom and empty dtype follow the arithmetic dyad. Diagnostic equivalence needs the verb-specific error name. The trial translates the exact arithmetic overflow message at the boundary. A production implementation could parameterize the diagnostic in the shared kernel. Error text is outside the forward value count. The prototype assumes well-formed nouns, including a valid dtype tag. |
| Optional Float64 path | The trial retains the monadic kernel flag and invokes the matching Float64 dyad kernel on two copies of the same value. Boolean dyads keep the Float64 dyad flag false. This preserves the typed fast-path contract for composition and insert. The prototype does not preserve native double's four-wide dedicated traversal or establish a cost or speed improvement. |
| Optimizer and alternate evaluators | Named `sum of square` keeps the mapped-reduction rule, which can bypass the registered noun evaluator via `core.Square` or a rounded inline product. Expanding the AST to reflex loses that recognizer. `Polynomial` also dispatches on the square kind and separately supports reflex multiplication. None of these evaluator paths supplies a leaf to the forward recipe. Retain them for a behavioral replacement. |
| Symbolic derivative | Keep `Kind.SQUARE` lowering to `2&*` and `Kind.DOUBLE` to scalar constant `2`, along with the scalar boundary. Reflex lowering builds the product or sum rule instead. Both square first derivatives overflow for Float64 `1e308`, but at `+∞` the named second derivative returns `2` while the expanded second derivative evaluates terms involving zero times infinity and returns NaN. Generated derivative literals and operators are retained rule semantics. They are outside these forward recipes and would be billed in a derivative-body recipe. |
| Reverse array AD | Retain the square rule's multiply by already-doubled input, and the current rejection of native double and the Boolean dyads as reverse rules. At `x = 1e308`, seed `0.25`, the named schedule returns positive infinity, while `x times x` accumulates the two products to `5e307`. At seed `0.0`, the results are NaN and positive zero respectively. A named double value delegate can supply the arithmetic inside the retained square pullback. |

The result is a licensed **forward value derivation** for all four arms
using the existing three bodies and the new NOR phrase. Its named
implementation is more than scalar helper sharing, because it delegates
complete noun calls, including array agreement and empty output. Under the
current rules the host adapter cannot supply part of a Mojj derivation.
Evaluator-body accounting can record four forwarded bodies alongside
the retained named semantics. The whole-meaning count continues to
charge those four public arms.

## Reproduction and limits

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/square-double-named.mojj
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/square-double-named.mojo
```

On arm64 macOS with Mojo 1.1.0, the native trial passed using typed
adapter calls for the proposed seam and real parser, optimizer and AD
consumers as separate controls. The four compile-negative replays
produced the expected array gradient diagnostics for reflex square,
native double, and the NAND and NOR dyads.

A batch replay captured the public CLI frontend's emitted code for all
20 cells, checked the five verb-assignment sentinels at runtime, and ran
the runner's comparison checker. All 10 displays matched across five
blocks. The live REPL command was stopped after about five minutes while
still compiling. Its result is unverified. Registry replacement,
malformed-storage and resource exhaustion replays, Linux, performance,
and the core suite were outside the trial.
