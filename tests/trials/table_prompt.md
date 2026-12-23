# Host-loaded named table prompt trial (T2)

Run from the checkout root:

```sh
pixi run test-table-prompt
```

The trial loads the existing quoted sales CSV into a real Mojo `Table` using
an explicit schema. SKU values remain whole text fields: `0012` and `12` are
different dictionary keys. The host still parses and converts CSV, looks up
product families, and binds the `hardware` mask.

The authored phrases now name columns and perform selection:

```text
keep =: hardware and (sales__units greater 0)
keptRows =: keep filter (iota tally sales__units)
revenue =: sum (keep filter (sales__units times sales__price))
revenue
```

The expected readbacks are `[True, False, True, False]`, `[0, 2]`, and `16.0`.
The former host-assisted `rows_where` step has moved into the revenue phrase
as the existing numeric `filter` verb. The harness also checks selected units
`[3, 2]` and prices `[2.5, 4.25]` in input order. Library `rows_where` calls
remain only as an independent check of row identity and empty selection;
they no longer supply inputs to revenue evaluation.

## Experimental bridge, unchanged grammar

`TablePrompt` exists only in this trial. Its host-owned registry maps `sales`
to the live Mojo variable holding the table. On each submitted phrase it
resolves an identifier such as `sales__units` through
`sales.column("units").as_noun()`, temporarily binds that copied column in
the native session, and calls the existing prompt with its `Modules` and
namespace objects. It removes temporary aliases after success or failure.
Reordering the host table and reading its columns again checks that the
bridge reads the table on demand. Previously assigned numeric results remain
snapshots, following ordinary session semantics.

Double underscore is a deliberately local naming convention, not adopted
language syntax. It uses the existing ASCII identifier grammar, reserves
double underscore in this trial's top-level assignment targets, and splits
at the first separator. It does not introduce quoted field literals or
general table-valued expressions. Ordinary `mojj` still treats these names
as ordinary noun names. Column extraction copies; no optimization or
performance improvement is claimed.

Dotted names still mean module members. The trial imports a synthetic
`sales.mojj` alongside the table, checks `sales.units == 99` and
`sales.extra__name == 7`, and separately reads the real `sales__units`
column. An unknown dotted member retains the module diagnostic.

## Checks and limits

The replay asserts assignment/readback, sales total `16.0`, selection order,
an all-false mask, empty Int and Float64 selections, and an empty revenue
of `0.0`. It checks recovery from an unknown table, an unknown column after
a prior column has resolved, and unsupported text extraction, including
cleanup and absence of a failed result binding.

Unknown table and column diagnostics include the exact offending name's
half-open byte range. For an assignment, these ranges address the authored
right-hand phrase after trimming surrounding whitespace. Inputs are ASCII,
so character and byte offsets agree. Explain runs through the real prompt:
it preserves authored source, complete expression ranges and named-column
noun ranges, including phrases whose names cannot be resolved at runtime.
It describes the numeric expression structure; it does not validate table
schemas or describe the bridge's host-side column extraction.

Tables, text fields and dictionaries are not first-class prompt values.
Mask computation and numeric filtering run in Mojj, but CSV loading, schema
conversion, family lookup and the name-to-column bridge remain host-assisted.
Masks are numeric snapshots and are not refreshed automatically after a host
table changes. Nullability, exact money, arbitrary field-name syntax, table
row selection as a table-valued expression, module-scoped table bindings and
generalizing the session value model remain open.

The bridge uses the prompt's sentence and assignment checks before resolving
table columns. A qualified definition raises the same diagnostic with either
`is` or `=:`, even when its right-hand side names a missing table. An input
containing a non-ASCII character fails the prompt's text check before a
column lookup can report a misleading byte offset.

## Local verification

Verified on 2026-12-10 (America/New_York), macOS arm64, with the pinned Mojo
1.1.0 toolchain (`8189361e`). The checkout base was
`4a246e745d00859ede6955a24be2ac6b6fcc9c53`, with only this record and
`table_prompt.py` changed. Planning inputs were `plans/work-packages.md`
and `plans/integrated-roadmap.md` at `origin/project-planning`
`9d6b4c2195e03658f46d4a76bfb031f87573c15d`.

| Replay from checkout root | Observed result |
| --- | --- |
| `pixi run python3 tests/trials/table_prompt.py` | Passed all assertions: total `16.0`, rows `[0, 2]`, empty total `0.0`, diagnostic spans, Explain, module access, cleanup and late column reads. |
| `pixi run test-tables` | `PASS test_tables`. |
| `pixi run test-explain` | 27 tests passed. |
| `git diff --check` | Passed. |

The numeric column bridge and existing `filter` suffice for this query.
Public field syntax and first-class table values remain undecided. Other
platforms and the core `test`, `demo` and `package-smoke` gates were not run
for the original trial.

The integrated macOS replay on December 11 UTC passed all three validation-order
controls with the shared checks applied. The live prompt selected rows
`[0, 2]`, returned totals `16.0` and `0.0`, and preserved module access,
Explain output and column reads after the table was reordered.

On December 17 UTC, `pixi run test-table-prompt` passed the same replay.
The task starts a real Mojo REPL and took about seven minutes on a cold run.

## A second query over the scientific inventory

Run the [inventory join](table_inventory.mojo) from the repository root.

```sh
pixi run --locked mojo run -I src tests/trials/table_inventory.mojo
```

Which high-fit operations in the porting census have a prepared dyad?
The two CSVs use different row orders and populations. The trial indexes
`scientific.csv` by the complete `api` string, skips the unnamed CSR
adapter in `qualified-words.csv`, and looks up each remaining qualified
name. It checks that every key exists before filtering on the prepared
role. The compiled session evaluates `goodFit and (binaryOnly or either)`.
In inventory order the answer is `numpy.add`, `numpy.divide`,
`numpy.maximum`, `numpy.minimum`, `numpy.multiply`, `numpy.power` and
`numpy.subtract`. Fit is the census rating for the core operation.

The small controls include a word with both roles, the same leaf in two
namespaces, repeated queries, an empty selection, duplicate keys and a
missing key on a row the final filter would discard. The host still
performs whole-text comparisons, dictionary lookup and text projection.
These steps recur in both queries. A numeric mask suffices for selection
but cannot express the lookup or return the names. This trial introduces
no public field syntax.
