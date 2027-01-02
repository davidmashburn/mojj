# Phrase target and leaf ledger

This implements the next ledger step in the
[whole-language backlog](../derivation-backlog.md#whole-language-primitive-basis).
Read the generated [target ledger](outputs/ledger.md) for every canonical
valence, alias, retained leaf and candidate gap. The machine-readable
[ledger.json](outputs/ledger.json) also includes full recipe dependencies,
domains, limitations and inventory dispositions.

## Dependencies of trial constructions

The separate [trial report](outputs/witnesses.md) asks which leaves
appear in the point-free constructions being tried for scientific words.
Each entry in [witnesses.py](witnesses.py) names a trial verb and a
reference word. The checker requires a matching pair of displays, expands
the local verbs, parses the resulting expressions with Mojj, then applies
the leaf rules below. For staged examples it follows named intermediate
nouns from the reference inputs to the result. It rejects unused stages,
single-leaf substitutions, direct self-reference and cycles across the
union of all listed alternatives.

A row describes one construction, independent of its other fixtures.
[Shared-kernel aliases](../aliases.md) are a separate kind of evidence.
An acyclic graph alone says nothing about domains or numerical equality.
For example, [sinc](../removable.md) can pass a larger argument to sine
than the [circle selector](../circle-words.md) accepts. The report leaves
the withholding totals below unchanged.

```sh
python3 -B tests/trials/primitive-basis/phrase-ledger/witnesses.py --check
python3 -B tests/trials/primitive-basis/phrase-ledger/test_witnesses.py
```

Use `--write` to refresh the report after reviewing a changed construction.

## Dependencies of executable reference bodies

The [reference-body inventory](outputs/reference-bodies.md) lists the native
names whose monads or dyads execute an explicit phrase through `Expr[..., optimize=False]`.
The Mojo probe reads the ordered `_BODIES` table, checks each name against
the reference dispatcher, and parses its target and body. The table includes
recipes marked `definition=True` and additional arithmetic, logical, scientific and structural
phrases. The compiler also
recognizes the signed-iota construction of `reverse`. The report applies
the same valence and literal rules as this ledger. It
shows direct body leaves, the terminal union after expanding selected bodies,
reverse dependencies, optional axis forwarding and the paired-bit input rule. Its [JSON data](outputs/reference-bodies.json)
and captured parser output have a separate source manifest.

The [one-constant trial](../one-constant.mojj) also gives a second count
for the same definitions. Each assignment before the first blank line
builds a closed noun from earlier assignments. Each subsequent block
pairs a constructed noun with a literal fixture. The parser records both
sides separately. [The counter](literal_basis.py) expands every referenced
word before checking for cycles. For example, using `plus` to build −1
would depend on −1 through integer addition. The counter rejects unused
assignments and requires exactly one fixture per typed literal. Run
`pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/one-constant.mojj`
to check values, types and shapes independently of this count.

The named calls still supply public ranks, input checks, descriptions and
diagnostics. Counting their dependencies leaves these responsibilities in place.
For the four Boolean gates, the named word first pairs atoms and converts
each participating input to a bit. The reported leaves describe the
truth function on those bits. Validation and array traversal still come
from the shared [Boolean kernels](../../../../src/mojj/predicates.mojo).
For `drop`, the name converts counts to an Int64 list per cell, including
the native infinity and rounding rules. The [phrase](../drop-take.mojj)
derives the signed take counts from that list and the right argument.
Terminal counts use calls without an axis. For `numpy.all` and `numpy.flip`,
selecting an axis bypasses the whole-array definition. This also applies
to the `numpy.all` reached inside `numpy.any` with a selected axis.
Unselected recipes remain guarded or alternative implementations. Parser sugar
already has its own rows in the [target ledger](outputs/ledger.md), and the
reference-body report leaves all baseline and withholding totals unchanged.

```sh
python3 -B tests/trials/primitive-basis/phrase-ledger/reference_bodies.py --check
python3 -B tests/trials/primitive-basis/phrase-ledger/test_reference_bodies.py
```

Use `--write` to refresh these outputs. `--mojo /path/to/mojo` uses an existing
toolchain executable in its configured environment instead of `pixi run mojo`.

## Target and counting boundary

The target population is the finite phrase vocabulary admitted by the parser
in the sources hashed by the generated manifest, with verb and modifier
valences split. This includes scientific words and retains `MATMUL/D` as its
actual runtime operation, including backend-dependent bits. It excludes
typed-only APIs, host-generated controls, CLI statement/worklist language and
backend-independent reimplementations of matrix multiplication.

Modifier targets are **schemas** parameterized by admitted operands, not a
finite list of derived verbs. Literal nouns and constant verbs remain allowed
as a parameterized syntax family. Finite leaf totals enumerate only the
concrete literals used by named sugar and the recorded recipes. They are not
the cardinality of a basis for every possible literal or program.

The census reconciles as follows:

| Population | Count | Reconciliation |
| --- | ---: | --- |
| Scientific dotted spellings | 121 | Actual `_scientific_names.mojo` entries, all tokenized |
| Accepted verb/modifier spellings | 262 | 231 primitive + 26 modifier + 5 sugar spellings |
| Primitive verb identities | 163 | Parser operation, or registered scientific operation |
| Primitive verb targets | 191 | Separate supported M/D arms; includes 4 free projections |
| Modifier schemas / targets | 13 / 23 | Separate M/D applications; includes 6 free wiring arms |
| Sugar targets | 7 | `sum` MD, `mean` MD, `sin` M, `cos` M, `dot` D |
| All finite target rows | 221 | 191 + 23 + 7 |
| Retained baseline leaves | 206 | 187 verb arms + 17 modifier arms + 2 concrete literals |

Spellings coalesce by operation and argument count. The parser probe records
each node's WordRole. For example, `shape` and unary `$` share one target,
while `reshape` and dyadic `$` share another. Unary `*` and `sign` select
`SIGN/M`. Unary `times` multiplies by integer one and counts separately as
`TIMES/M`. Both multiplication spellings select `TIMES/D` with two arguments.
The count is syntactic and makes no claim of semantic independence.

Of the 222 inventory entries, four are basis-wide topics. The remaining
218 include words, modifiers, typed APIs and syntax. We found 196 matching
signatures, 21 host-only rows and one syntax-only `cap` row. All 221 parser targets
are represented, including both arms of `numpy.average`, monadic `curtail`,
the `derivative` and `.` modifiers and the seven sugar arms. The tests
also remove entries and change signatures to verify that gaps surface.

## Leaf rules and expansion

The [counting rules](../../../../docs/PRIMITIVE-BASIS-COUNTING.md) supply free
wiring: projections, composition `of`, binding `bind`, reflex, trains, grouping
and noun assignments. Bound literals are still billed. `atop` is billed because
it carries cell-rank behavior and is outside the free-wiring list.

Every billed verb or modifier leaf includes its application valence.
`modifier/INSERT/M` is reduction; `modifier/INSERT/D` is table. Thus the
count-vector copy recipe has seven leaves even though `insert` and `table`
share one parser Kind. Prefix/infix/scan share `PREFIX`; suffix/outfix share
`SUFFIX`. Operand leaves and literal rank/repetition/axis controls are counted
separately. Modifier rank, insertion identity, failure policy and prototype
behavior remain part of the retained schema's semantics.

`dot` expands to `+/ . *`: `PLUS/D`, `TIMES/D`, `modifier/INSERT/M`, and
`modifier/DOT/D`. `mean` expands differently by valence: its monad uses
`TALLY/M` and insertion M; its dyad uses `TALLY/D` and table D. `sin` and `cos`
expand into left-bound circle selectors. The literal `1` is **Bool** in this
parser; `2` is Int64. `1.0` is a distinct Float64 leaf. Literal identity records
the promoted noun dtype, scalar/vector shape, and exact Float64 bits, so
positive and negative zero differ. Authored modifiers are expanded by the
actual parser before counting; a focused `f of f` control checks both operand
valences.

Assignments form expression DAGs. Arguments are the target's inputs. Every
billed staged body is parsed through the Mojj parser, including stages read
from the checked-in trial files. Undefined inputs, cyclic recipe references,
reassignments, dead stages, and dependencies on withheld valences fail the
audit. Generated replay evaluates the same expressions through `Expr` or
the session evaluator.

A callable recipe is a verb expression. A staged recipe runs multiple noun
assignments through the session evaluator. Where a typed rank wrapper gives
a staged cell the native frame behavior, the table bills both the rank
schema and its control literal in addition to the cell body. A projection
under the same rank specification verifies those leaves. The typed replay
exercises application to the actual cell body.

## Candidate and coverage

Withholding square/NAND, double/NOR, tally/copy and both transpose arms leaves **198**
baseline leaves. The union of retained leaves and the eight-arm experiment's
regular witnesses, including every alternative and its rank adapter, has
**202** enumerated leaves. It adds Bool scalar `0`, Bool vector `[0,0]`,
the shared Float64 rank vector `[∞,1,∞]` written `_ 1 _`, and uniform
copy's Int64 rank vector `[0,-1]` written `0 _1`. The new constructed-zero
alternatives use append D and the Bool scalar `0` already in this union.
The older stages remain in the menu and still bill the Bool vector.

| Target | Recorded evidence | Outstanding boundary |
| --- | --- | --- |
| Square and double M | One billed leaf each for reflex direct calls. Two each for [certified monadic evaluation and rank](../square-double.md) via `bind plus`. | Overflow diagnostics, parser depth, and typed `ArrayGrad` for square. |
| NAND and NOR | Two billed leaves each for direct Boolean outcomes. | The [rank obstruction](../square-double.md#why-the-two-boolean-dyads-cannot-both-be-removed) excludes every retained callable with both operand ranks zero in the current grammar. |
| Tally M and mean M | Five and seven leaves, certified for canonical dense monadic numeric evaluation and monadic rank. The mean certificate resolves the tally dependency in that scope. | Parser depth, expression descriptions and extra rank allocations still distinguish substitution. Exceptional optimizer-path checks use the pinned arm64 macOS build. |
| Copy D | Checked copy uses 25 staged leaves or 24 with constructed zero, plus two rank leaves. A callable 12-leaf [uniform-copy phrase](../copy-assembly-rank.md) uses ranked assembly. | Checked copy can exceed the logical Int64 position byte bound for a Bool result. Uniform copy relies on equal converted counts, representable sizes and rank allocation. Padding, empty prototypes and cell descriptors limit its use. |
| Mean D | The [mean-specific denominator](../mean-dyad-bounded.md) uses 23 leaves with either zero shape. The complete staged body uses 25 and the denominator rank adds two. The ranked checked-copy mean uses 29 or 28 with constructed zero. | The Float64 result bounds the logical Int64 scan and position sizes on successful native calls. List capacity doubling can exceed signed byte arithmetic. The [split trial](../mean-dyad-bounded.md#splitting-count-conversion-and-skipping-uniform-indices) outside the menu bounds these buffers with 31 ranked leaves. The typed fork applies rank only to the denominator. A single callable source substitution remains open. |
| Greater D and greater-equal D | `less reflex` and `less_equal reflex` each bill one retained dyadic leaf. The [comparison trial](../comparison-reflect.md) covers direct agreement and shape rejection. | Inline reflection reverses shape diagnostics, changes monadic admission or behavior, and loses the empty-insert identities. Both public dyads remain retained. |
| Transpose M | One retained NumPy alias on restricted inputs. [Callable packing](../transpose-packed-callable.md) certifies dense monadic evaluation and rank with the same 16 leaves as the staged form. Independent staged gather uses 21. | The unwrapped NumPy alias rejects rank 65 and some huge empty shapes. Packing adds allocations and can bypass validation of malformed typed storage. |
| Transpose D | Signed partial-axis controls cost 24 leaves for the grid, 23 for [sorted boundaries](../transpose-axis-order.md) or 21 for [stable positions](../search-positions.md). Rank adds two to each. | The last two replace the grid with linear storage and an offset fold. Intermediate vectors and frame padding still have to fit. The typed wrapper supplies rank lifting. Malformed storage and diagnostics can differ. |

The four direct arithmetic recipes share five leaves. The two rank-aware
monads share three under the current free-wiring rule for verb–verb `bind`.
All six arithmetic recipes fail admission under 15 or 16 nested compositions
that admit the original verb. Float64 bit checks used the pinned arm64 macOS
toolchain. The atomic arithmetic replacements build a list of scalar cells, so
they require more intermediate storage than their native counterparts.

The older fixture-bounded rank-two gather or take transpose with append-based
tally has a union of 16 or 15 leaves respectively. Both `GATHER/D` and `RAVEL_APPEND/M` remain
public retained meanings in the experiment.

All **five monads** in the experiment have certified numeric outcomes
and monadic rank on canonical dense nouns with representable intermediate
storage and successful allocations. The **five dyads** lack replacements
at that standard. Even with the other retained, neither NAND nor NOR has
a replacement with the same ranks and numeric behavior in this grammar. The
direct witnesses preserve outcomes while changing operand ranks. The
remaining searches concern copy, transpose and dyadic mean.
The raw `mean` expansions retain both tally dependencies. Only the monadic
one resolves in the value ledger.

All **10 whole-substitution gaps** remain. Of the 26 recipes for these
targets, 13 are staged noun programs that cannot be supplied directly as
verb operands. Each of the 13 callable candidates has a counterexample.
The [parser capture](outputs/parser-output.tsv) contains 12 native/expanded
pairs where the original verb fits and its expansion exceeds the nesting
limit. This includes seven enclosing compositions for packed transpose,
11 for each callable copy candidate and monadic mean, and 12 or 14 for
the two tally candidates. The remaining one-node `numpy.transpose` alias
rejects rank 65 and the huge empty shape `0 Int.MAX 2`.

Outside the ten targets above, [guarded average](../numpy-average-mean.md)
certifies a sixth monadic value replacement. The two-leaf fork
`numpy.transpose right numpy.mean` checks layout and reduces the original
data. Its parser control fails at 16 enclosing compositions. The four-leaf
empty-take control avoids the discarded permutation. Only the transpose
fork enters the recipe menu. The baseline and whole-phrase census retain
`numpy.average` M, weighted `numpy.average` D, and `numpy.mean` M separately.

The ledger resolves the constructed-zero stages through the transformation
used by the [trial runner](../copy-literal.py) at `55ed07a`. In the guarded
denominator, append D replaces the Bool vector and leaves the standalone bill
at 23. The separate [selection audit](../phrase-selection/README.md) compares
the current menu with the historical `3470d06` pin. On that historical staged menu the
[constructed-zero trial](../copy-literal.md) reports 199, 197 and 196
if both chosen bodies switch, for delegations off, flips, and flips plus
conjugation respectively. The current all-witness union and its conditional
profiles are unions over a different menu.

### Fixed inline substitution

For the eight withheld primitive arms there is a stronger negative result.
Suppose a **single fixed verb** must occupy the same operand position in
every admitted source tree, preserve admission and reported ranks, and
agree on numeric outcomes and success or failure. Keep the surrounding
operators and operand boundaries intact. This is a constraint on in-place
source expansion. It is stricter than asking for the same evaluation
wherever both phrases fit.

Wrap the operand in 16 nested `plus of (…)` compositions. Each native
primitive fits. [`Syntax.add`](../../../../src/mojj/_syntax.mojo) gives
each composition one more level than its deepest child, and refuses depth
above 16. Any replacement with positive depth therefore fails admission.
After parser expansion, a depth-zero callable must be a primitive. A
literal is a noun, a constant verb has a noun child, and `cap` alone has
no callable arm. Sugar or authored syntax that reduces to a primitive
still selects that primitive's operation.

[Native checks](../primitive-obstructions.mojo) exercise the depth boundary
and eliminate the depth-zero candidates. [The census check](test_ledger.py)
matches the tested spellings to all 132 monadic and 59 dyadic primitive
arms, once each. The [split runner](obstructions.py) compiles at most 48
arms at a time in both floating-point modes. Each part repeats the shared
setup and only the last includes the trailing controls. A [reconstruction
test](test_inline_basis.py) checks that concatenating the four bodies
reproduces the original source in order. Use this runner when a single
compiler invocation strains memory.

Let `A` be a 2-by-3 Int64 matrix filled with 3.

* Square and `numpy.square` return matrices of nines of the original
  shape. On Int64 minimum, square rejects overflow while `numpy.square`
  wraps to zero. Only double returns the original shape filled with
  Int64 sixes. Only tally returns the Int64 scalar 2. Transpose
  and `numpy.transpose` both return a 3-by-2 matrix of threes, but the
  latter rejects a rank-65 singleton accepted by transpose.
* Among dyads with two atomic ranks, only NAND and NOR match their
  respective four-entry Bool truth tables on Int64 inputs. The two
  off-diagonal entries distinguish them from each other.
* Among dyads of left rank one and whole right rank, only copy returns a
  4-by-3 matrix of threes given the Int64 scalar 2 and `A`. Only transpose returns
  a 3-by-2 matrix of threes given the Int64 vector [1, 0] and `A`.

No retained primitive survives. The depth-zero argument does not apply
to either arm of `mean`, whose native spelling already expands to a fork.
The following check uses a different admission boundary for that word.

#### A lower bound for all primitive arms

The same depth argument applies to every one of the 191 primitive arms.
[The driver](inline_basis.py) takes one spelling per arm from the checked
census. [The native replay](inline_basis.mojo.in) checks each spelling
under 16 compositions, including the requested argument role. Separately
it evaluates the unwrapped verb on the same inputs as every other verb of
that valence. A valid fixed replacement must pass **both** tests. It cannot
use a deeper body only when there is spare room.

Group arms by their reported ranks and direct outcomes. A failure is one
outcome regardless of diagnostic. Successful results must agree in dtype,
shape and all ordered atoms. Ignore NaN payloads and signs of zero. Compare
other Float64 values exactly. Each monad receives 15 inputs and each dyad
18 input pairs. The 3,042 calls include the Int64 minimum, empty arrays,
rank-65 Int64 and Float64 singletons, unequal weights, Boolean masks,
asymmetric matrices and nonfinite values. Every arm has at least one
successful call. The Int64 minimum distinguishes `numpy.absolute` (wraps)
from `|` (promotes to Float64). The Float64 singleton separates
`numpy.average` (rejects rank 65) from `numpy.mean` (returns one).
The Int64 singleton alone misses this split because both reject it.

On macOS arm64 with Mojo 1.1.0 and contraction disabled, the 132 monadic
arms formed 125 classes. All 59 dyadic arms separated. Three classes
contain free wiring (the two monadic projections together and each dyadic
projection separately). Thus **at least 181 of 187 paid primitive arms**
are necessary even before testing an axis suffix. One retained arm can
cover only one class.

#### A matching direct-call construction

For the direct observations above, 181 paid arms also suffice. Keep
every arm except the six on the left. The driver checks each substitution
against the original rank, success or failure, dtype, shape and atom bits
**before** grouping NaNs and signed zeros for the lower bound. Each
replacement is a shorter primitive spelling. Both free projections stay.

| Replace this monad | Use this monad | Shared behavior |
|---|---|---|
| `numpy.real` | `plus` | Identity on all three numeric types |
| `numpy.conjugate` | `numpy.positive` | Identity on Float64 and Int64, reject Bool |
| `scipy.special.cbrt` | `numpy.cbrt` | `_Libm["cbrt"]` |
| `scipy.special.i0` | `numpy.i0` | `I0` |
| `scipy.special.log1p` | `numpy.log1p` | `Log1p` |
| `scipy.integrate.trapezoid` | `numpy.trapezoid` | `numpy_trapezoid` with its default axis |

The source explains why these pairs agree beyond the sample. On valid
dense nouns, [Plus](../../../../src/mojj/verbs.mojo) copies its input.
[The unary dispatcher](../../../../src/mojj/_unary_word.mojo) maps the
Float64 identity and restores the original shape. Its two integral
identity policies differ only in accepting Bool. The two
[NumPy identity kernels](../../../../src/mojj/numpy_unary.mojo) return
their argument unchanged. The three [SciPy unary
entries](../../../../src/mojj/scipy_special.mojo) select the same scalar
operations and Float64 checks as their NumPy counterparts. Both
[trapezoid branches](../../../../src/mojj/_numpy_verbs.mojo) call the
same reduction. This argument assumes valid storage, successful
allocations and the same numerical settings. The exact-bit checks cover
the fixtures on this host.

The construction covers bare monadic or dyadic calls at a known valence
and their reported ranks. It makes no assertion that one spelling can
replace another inside any larger expression. In particular, replacing
a monad by an ambivalent verb can change which dyads are accepted.

#### Context checks

* On a Float64 array of shape `[0, 3]`, `numpy.mean axis 1` returns an
  empty vector and `numpy.average axis 1` raises on zero output size.
  This rank-two witness splits the same pair as rank 65. Count it once.
* To preserve parser rejection as well, `plus`, `+` and `numpy.positive`
  each admit `derivative` and return one at 2. Both `numpy.real` and
  `numpy.conjugate` reject that suffix. The driver checks all spellings.
  This splits the two identity pairs, requiring **183 of 187 paid
  primitive arms** on these fixtures. Keep both identities in each pair
  and use the four SciPy replacements in the table. Both spellings of
  each remaining pair reject differentiation. For axes `0`, `1`, `_1`,
  `_2` and `2`, the driver checks rejection on the five unary pairs
  and compares the two trapezoid spellings on all 15 monadic inputs.
  A Float64 cube of shape [2, 2, 2] must also succeed on every axis.
  These 80 comparisons include ranks, errors versus successes and
  exact result bits. Error text and source offsets may differ.
  Preserving only admitted expressions would
  allow a replacement to admit additional sources, so that weaker rule
  alone does not justify these two extra arms.

These counts exclude modifier and literal costs. They do not constrain
a new primitive, an alternative parser, named delegation or a rewrite of
an enclosing tree.

#### Preserving public descriptions

If a fixed inline replacement must also preserve `Expr.describe()`, all
**187 paid primitive arms** are necessary. The direct observations already
separate every paid dyad. For each remaining paid monadic tie the driver
checks all spellings against the census. Both spellings of monadic
plus describe themselves as `+`. The replay checks that 99 singly
spelled qualified monads each describe themselves exactly. A member cannot supply its peer's description,
even when both call the same scalar kernel. Free projections cost nothing
under this convention.

For example, `scipy.special.i0` and `numpy.i0` both use `I0`, yet each
describes the name written by the caller. The same distinction holds for
`cbrt`, `log1p` and the two trapezoid names. This result concerns replacing
the source text with an existing primitive. Sharing an implementation
behind two names can preserve both descriptions. The numeric bounds above
do not depend on description equality.

#### Fixed text in the argument position of `mean`

For this check, replace exactly the four bytes of `mean` with a closed verb.
Keep every other byte, including spaces. In `plus of mean`, put enough
spaces before `mean` to reach 512 bytes. That source parses. One more byte
fails. The new verb must therefore fit in four bytes and must still be the
right operand of the original composition.

In [the reduction table](../../../../src/mojj/_syntax.mojo), a conjunction
to the left of a verb prevents a hook, fork, ordinary postfix or another
conjunction beginning at that verb from reducing first. For example,
`plus of +/` applies insertion to the composition. The postfix exceptions
are `derivative`, which exceeds four bytes, and caller-defined modifiers,
which are outside a closed replacement. This leaves a single verb token
or a parenthesized verb. Groups have room for two bytes inside. Apart from
single tokens, that allows two one-byte verbs forming a hook, or a verb
with a one-byte postfix. A noun cannot stand alone as the verb, and a
conjunction needs operands on both sides.

[The driver](mean_inline.py) uses the scanner census, checks the context
with the live parser and generates [compiled calls](mean_inline.mojo.in).
The nonconstant menu has 342 spellings including the original. It even allows the
withheld primitives. Of 254 monadic calls, only `mean` returned the Float64
scalar 4 for `2.0 6.0`. Of 264 dyadic calls, only `mean` returned the
Float64 matrix with rows `2 4` and `1 3` for left argument `2 0` and the
same right argument. Errors fail these successful witnesses.

Numeric literals followed by `:` form a separate family of single-token
verbs. [The scanner](../../../../src/mojj/_syntax.mojo) requires one number.
[ConstantNoun](../../../../src/mojj/verbs.mojo) returns that same scalar on
every call. The trial checks that `4.:` matches the first monadic answer
but misses the mean of `2.0 8.0`, which is 5. No fixed number gives both
results or returns the matrix required by the dyad.

This excludes fixed text replacements of either arm under this byte and
operand requirement. Reformatting, rewriting the enclosing expression,
named delegation, and value equality where both expressions fit remain
separate questions.
The [Boolean rank argument](../square-double.md#why-the-two-boolean-dyads-cannot-both-be-removed)
excludes single rank-preserving replacements for eight dyads even
when each is removed individually and source limits are set aside.

### Conditional named delegation

`numpy.flip axis 0` and `numpy.flip axis 1` use the same native kernels as
`numpy.flipud` and `numpy.fliplr`. Each recipe bills three leaves. The union
is four because they share monadic `NUMPY_FLIP` and monadic `AXIS`.
The named `numpy.conjugate` wrapper must reject Bool before delegating
to `numpy.real`, a single already-retained meaning. Both copy Int64 and
preserve all Float64 bits. Direct substitution would admit Bool. The
[identity trial](../real-conjugate.mojo) also checks the distinct
derivative behavior of `numpy.positive`.

The two comparison adapters from `79617ac` swap atoms after public atomic
agreement. They retain the original agreement order, names, descriptions,
monadic behavior, and empty-insert identities. Each adapter replaces one
dyadic bill with a leaf already retained. The checked-in callable witnesses
and the separate typed adapter model support the two distinct claims.

| Population | Delegations off | Both fixed-axis flips | Flips and conjugate | Reflected pair only | All five |
| --- | ---: | ---: | ---: | ---: | ---: |
| Baseline | 206 | 205 | 204 | 204 | 202 |
| Retained before recipe literals | 198 | 197 | 196 | 196 | 194 |
| Expanded witnesses and adapters | 202 | 200 | 199 | 200 | 197 |

The first two populations gain Bool `0` from the fixed-axis forms. The
expanded population already contains it. All five targets remain retained
in the primary census. Each profile assumes preserved public operations and
admission. Inline expansion of 22 balanced fixed-axis calls can exceed the
64-node parser limit that the original expression fits. Empty insertion
distinguishes the comparison phrases even when diagnostic text is outside
the equivalence rule. These conditional bills leave the whole-language basis
and its minimum size open.

## Reproduction

Use the toolchain pinned by `pixi.toml` and `pixi.lock`. From the repository root:

```sh
python3 -B tests/trials/primitive-basis/phrase-ledger/ledger.py --write
python3 -B tests/trials/primitive-basis/phrase-ledger/ledger.py --check
python3 -B tests/trials/primitive-basis/phrase-ledger/test_ledger.py
pixi run mojo run --fp-mode contract=off -I src -I tests/trials/primitive-basis/phrase-ledger/outputs tests/trials/primitive-basis/phrase-ledger/controls.mojo
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/copy-gather.mojo
python3 -B tests/trials/primitive-basis/phrase-ledger/inline_basis.py
python3 -B tests/trials/primitive-basis/phrase-ledger/mean_inline.py
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/tally-mean.mojo
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/square-double.mojo
pixi run --locked python3 -B tests/trials/primitive-basis/phrase-ledger/obstructions.py
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/transpose_basis_cells.mojo
pixi run python3 -B tests/trials/primitive-basis/transpose-axis-order-check.py
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/transpose-axis-order.mojo
pixi run python3 -B tests/trials/primitive-basis/search-positions-check.py --transpose
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/transpose-packed-callable.mojo
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/transpose-packed-callable.mojj
pixi run python3 -B tests/trials/primitive-basis/copy-checked.py --audit
pixi run python3 -B tests/trials/primitive-basis/copy-checked.py
pixi run python3 -B tests/trials/primitive-basis/mean-dyad-bounded.py
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/copy-assembly-rank.mojo
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/numpy-average-mean.mojo
python3 -B tests/trials/primitive-basis/flip-fixed-axis.py
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/flip-fixed-axis.mojo
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/real-conjugate.mojo
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/{transpose,copy-gather,tally,mean-tally,copy-checked,square-double,flip-fixed-axis,real-conjugate}.mojj
```

The strict runner compares equivalent pairs in `take-vs-gather.mojj` and
checks `arithmetic.mojj` against its saved display witness.

`--write` saves every probe request and raw token/AST/literal record, JSON and
Markdown ledgers, generated recipe replay, and a source/output SHA-256 manifest.
`--check` reruns the actual Mojo parser, reconstructs all outputs and compares
them byte-for-byte, including the manifest. The source hashes also use raw
bytes, so a line-ending change makes the prior manifest stale. Recipe evidence
paths resolve relative to this directory and enter the source manifest.
All three staged packed and gather transpose recipes require typed replay evidence.
Generation checks the evaluator bodies against the ordered billed stages,
including the shared gather body. The native driver supplies the typed
rank adapter around the dyadic cell.
Python needs only its standard library. The Mojo probe reads TSV from stdin
and accepts escaped newlines for authored
modifier examples. It uses runtime `parse(..., session=True)` so noun names in
recipe assignments are parsed, and `tokenize(False)` to test public spellings
without treating unknown names as session nouns. Captures include rejected
candidates and rejected native underscore spellings.

Scanner-source extraction proposes ordinary words and one-/two-character
punctuation candidates; **the actual lexer filters them**. It is deliberately
specific to this source version, not a general Mojo parser. Axis is checked
with a derived verb because standalone `axis` is not an expression. Supported
valences come from the reviewed dispatch signatures in `ledger.py`, with their
implementation files hashed in the manifest; successful parsing alone cannot
prove a valence is implemented. New accepted kinds fail closed for review.
The proposal can only withhold retained primitive verb arms.

## What this establishes, and what remains open

The parser evidence establishes admitted spellings, alias identities and
billed dependencies. Reviewed dispatch signatures supply valences. Replay
checks exact outcomes, dtype, shape and atom bits on its fixtures. Linked
source arguments explain where those outcomes extend to broader dense-noun
domains.

Whole-language sufficiency, inclusion-minimality and minimum cardinality
remain open. Allocation behavior, cross-platform Float64 bits, and complete
modifier substitution are outside the tested domains. The parser's byte,
node and depth limits still apply. Generic dependency analysis rejects
`derivative` and `flood` because their generated code and data-dependent
policy calls require separate analysis. Their schemas remain retained.

See [CHECKS.md](CHECKS.md) for the observed run, retained evidence, and checks
skipped.
