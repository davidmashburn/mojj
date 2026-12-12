# Phrase target/leaf ledger at dfaf78e

This implements the next ledger step in the
[whole-language backlog](../derivation-backlog.md#whole-language-primitive-basis).
Read the generated [target ledger](outputs/ledger.md) for every canonical
valence, alias, retained leaf and candidate gap. The machine-readable
[ledger.json](outputs/ledger.json) also includes full recipe dependencies,
domains, limitations and inventory dispositions.

## Target and counting boundary

The target population is the finite phrase vocabulary admitted by the parser
at `dfaf78e39e630286d4fe8e34b72ef220a701598c`, with callable verb and modifier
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
| Accepted verb/modifier spellings | 261 | 230 primitive + 26 modifier + 5 sugar spellings |
| Primitive verb identities | 162 | Parser Kind, or registered scientific operation |
| Primitive verb targets | 190 | Separate supported M/D arms; includes 4 free projections |
| Modifier schemas / targets | 13 / 23 | Separate M/D applications; includes 6 free wiring arms |
| Sugar targets | 7 | `sum` MD, `mean` MD, `sin` M, `cos` M, `dot` D |
| All finite target rows | 220 | 190 + 23 + 7 |
| Retained baseline leaves | 205 | 186 verb arms + 17 modifier arms + 2 concrete literals |

Aliases coalesce only when the parser selects the same operation. For example,
`shape`, `reshape` and `$` all expose the same MD identity. Separately named
parser operations remain distinct even if their implementations share a helper.
This is a conservative syntactic count, not semantic independence.

The 207 inventory **word** rows reconcile to 177 matching signatures, 8
signature differences, 21 host-only rows and 1 syntax-only `cap` row. Four
legend rows and the basis-wide topic rows are outside that population. Six of
the differences are narrower labels for aliases whose parser exposes both
arms. The other two are `curtail` (inventory D, implementation M) and
`numpy.average` (inventory M, implementation MD). The inventory omits four
actual targets: `CURTAIL/M`, `NUMPY_AVERAGE/D`, `modifier/DERIVATIVE/M`, and
`modifier/DOT/D`. No existing inventory or backlog file is changed here.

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

Assignments in `recipes.json` form expression DAGs. Only the final result's
transitive dependencies are billed; argument nouns are free inputs. Unbound
names raise an error rather than silently becoming free precomputed indices.
The generated `outputs/replay.mojo` evaluates those exact phrases through
`Expr` or the session evaluator. Host code constructs fixtures and compares
outputs; it supplies no intermediate index tensor or arithmetic to a recipe.

## Candidate, witnesses and uncovered targets

The illustrative candidate withholds **both** arms of square, double, tally
and transpose. All other baseline meanings stay retained. Six bounded recipes
are recorded:

| Recipe | Target | Leaves | Evidence boundary |
| --- | --- | ---: | --- |
| `times reflex` | SQUARE/M | 1 | 12 finite numeric fixtures and overflow outcome |
| `plus reflex` | DOUBLE/M | 1 | Same finite fixtures and overflow outcome |
| Leading count | TALLY/M | 4 | 63 scalar/vector/matrix inputs, three dtypes, empty axes |
| Count-vector copy | TALLY/D | 7 | Existing 1,089-case replay; invalid-count counterexamples |
| Rank-two gather transpose | TRANSPOSE/M | 13 | 48 shapes/dtypes; exact signed-zero and NaN bits |
| Rank-two take transpose | TRANSPOSE/M | 12 | Same 48 inputs, including 21 empty cases |

The gather transpose and tally share `SHAPE_RESHAPE/M`: their leaf union is
**16**, not 17. Take transpose and tally have **15** leaves together. Neither
swap removes `GATHER/D` or `RAVEL_APPEND/M` from this candidate: their public
targets are still retained. Expanding *all* recipes against the retained set
leaves the same 197 explicitly enumerated leaves. A smaller local union does
not establish a smaller sufficient whole-language basis.

The candidate has **10 unresolved full-domain targets**: five with only bounded
substitutions (`SQUARE/M`, `DOUBLE/M`, `TALLY/M`, `TALLY/D`, `TRANSPOSE/M`),
three without substitutions (`SQUARE/D`, `DOUBLE/D`, `TRANSPOSE/D`), and both
`mean` arms, whose expansions still require the withheld tally arms. The
baseline retains everything by construction; that is no necessity argument.

## Reproduction

Use the toolchain pinned by `pixi.toml`/`pixi.lock`. From the repository root:

```sh
python3 tests/trials/primitive-basis/phrase-ledger/ledger.py --write
python3 tests/trials/primitive-basis/phrase-ledger/ledger.py --check
python3 -B tests/trials/primitive-basis/phrase-ledger/test_ledger.py
pixi run mojo run --fp-mode contract=off -I src -I tests/trials/primitive-basis/phrase-ledger/outputs tests/trials/primitive-basis/phrase-ledger/controls.mojo
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/copy-gather.mojo
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/transpose.mojj tests/trials/primitive-basis/copy-gather.mojj
pixi run test-primitive-basis-mojj tests/trials/primitive-basis/tally.mojj tests/trials/primitive-basis/take-vs-gather.mojj tests/trials/primitive-basis/arithmetic.mojj
```

The last two commands are optional existing CLI witnesses. Only transpose and
copy arrange every display in each source block as an equivalence check.
`tally.mojj` and `arithmetic.mojj` display results for different inputs;
`take-vs-gather.mojj` also displays an intermediate index tensor. Applying
`DERIVED_CHECK` to those files therefore fails. The native controls above
compare each recipe result to its own reference.

`--write` saves every probe request and raw token/AST/literal record, JSON and
Markdown ledgers, generated recipe replay, and a source/output SHA-256 manifest.
`--check` reruns the actual Mojo parser, reconstructs all outputs and compares
them byte-for-byte, including the manifest. Python needs only its standard
library. The Mojo probe reads TSV from stdin; escaped newlines admit authored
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

## What this establishes, and what remains open

The stored parser evidence establishes the admitted finite spellings, alias
identities and representative AST expansions at this revision. Source-reviewed
signatures fix the target arms; tests reconcile identities and counts, not just
the number of rows. Leaf accounting establishes exact syntactic dependency
sets for the listed recipes under the stated rules. Native replay establishes
success/error outcomes and dense-noun equality only on the enumerated inputs:
same dtype, dimensions and row-major atom bits. Overflow diagnostics differ;
no diagnostic equivalence is claimed.

The candidate is **not certified sufficient**, inclusion-minimal or
minimum-cardinality. There is no arbitrary-rank/control, all-dtype/all-input,
resource-limit, backend, or modifier-context equivalence proof for any bounded
substitution. Integer overflow agreement is a spot check. Generic dependency
analysis deliberately rejects `derivative` and `flood`: their scalar gate /
generated code and data-dependent policy contracts need more than this walker.
Their actual public modifier schemas remain retained, and their syntax is
probed. The parser's own byte/node/depth limits still apply. No search over all
possible phrases or new kernels was performed.

See [CHECKS.md](CHECKS.md) for the observed run, retained evidence, and checks
skipped.
