# Text, dictionaries, CSV and typed tables

**Implementation update, 2026-12-01.** The library sales workflow and host-assisted prompt trial shipped in `6484cad`; `dbf50d6` reuses validated row indices. The proposal below retains the original design and verification record. Named table/column lookup is the next experiment. [Current contract and runnable example](https://github.com/davidmashburn/mojj/blob/b4eac7b/docs/TABLES.md)


Design proposal, 2026-12-01. The first deliverable should be a pure Mojo library pipeline that reads a sales extract, keeps SKU identity, enriches rows by key, and reduces selected numeric columns using Mojj verbs. A caller can exercise that entire pipeline before Mojj gains a quoted literal. Approve the character model separately before extending the expression language.

## Local implementation result

On 2026-12-01 implementation commit `6484cad` completed the host-library sales workflow on macOS arm64. It preserves the two leading-zero SKU keys, rejects missing and duplicate dictionary keys, selects the first and third rows, and totals 16.0. The same example passed against a precompiled Mojo package. An independent comparison with Python's CSV reader matched 598 headers and fields across 72 valid fixtures. See `docs/TABLES.md` and `tests/test_tables.mojo` at that commit.

The host-loaded prompt trial at `tests/trials/table_prompt.py` also produced 16.0. The host still performs lookup, column access and row selection. The Mojj session owns the Boolean and numeric nouns and evaluates the mask and revenue phrases. Named tables, key access, literal syntax and Explain for table operations remain proposals. The historical baseline and design below explain the chosen contracts.

## Starting point

Inspected the dirty implementation worktree on `main` at `4dfb41df8dd9fee4ff12c89c555853f0c5024525` and the existing planning worktree on `project-planning` at `fd3db41cb2b93b70de37bd02093fbe6064a9fda9`. The implementation revision alone cannot reproduce the observations about the modified compiler, prompt and untracked editor. The planning index had local edits and the module idea was untracked. This design builds on the [vocabulary decisions](j-vocabulary.md), the [expression plan and its historical grammar](expression-strings.md), and the [module proposal](../ideas/modules.md). Modules could eventually organize names. The library slices have no dependency on a module system.

| Observed in the implementation checkout | Design consequence |
|---|---|
| `src/mojj/nouns.mojo` defines scalar and shaped Int, Float64 and Bool storage. Even dtype description has a final Bool fallback. | Adding one tag has effects beyond constructors. Audit copy, shape, display, atom access, fill, comparisons, reductions, dispatch and optimized kernels before admitting another noun dtype. |
| `arrays.mojo::_gather` uses leading-axis items, preserves index shape plus cell shape, checks bounds and supports negative indices. | Reuse numeric gather for column storage. A table row selection accepts a narrower rank-one selector so the result stays rectangular. |
| `strings.mojo::_Syntax` parses and lowers compile-time **source**; `_Value` builds numeric literals. The parser in `_syntax.mojo` checks ASCII and a 512-byte source bound. `_session.mojo::Session` stores named Nouns and copies on lookup. | A host string, source for a verb, a session name, and literal data have different roles. CSV content must never pass through expression compilation. |
| `bin/mojj` recognizes assignment, enforces ASCII, expands verbs, then encodes a Mojo literal. `bin/mojj_prompt.py` tokenizes words inside ordinary punctuation. Dirty explain tooling and `editors/vscode` expose spans, diagnostics, assignment names and completions. The checkout pins Mojo 1.1.0. | Quoting changes every source consumer. Replacing a verb name inside quoted data would silently change a key. Test the actual submission path as well as the Mojo parser. |

## Acceptance example

Input is UTF-8 CSV with a header. The following code blocks use a proposed host API in pseudocode. They specify values and failures, without committing to Mojo overload spellings.

```csv
sku,label,units,price
0012,"Washer, zinc",3,2.50
12,Bolt,1,9.00
0007,"Clip ""A""",2,4.25
0012,,0,2.50
```

```text
raw = parse_csv(input)
sales = convert(raw, [sku: Text, label: Text, units: Int, price: Float64])
family = dictionary(["0007","0012","12"], ["hardware","hardware","special"])
enriched = with_column(sales, "family", lookup(family, column(sales,"sku")))
positive = greater(column(enriched,"units"), 0)
hardware = text_equal(column(enriched,"family"), "hardware")
selected = rows_where(enriched, and(positive, hardware))
billable = project(selected, ["sku","units","price"])
line_revenue = times(column(billable,"units"), column(billable,"price"))
total = sum(line_revenue)
```

Raw SKU cells are exactly `["0012","12","0007","0012"]`; labels include the single field `Washer, zinc`, the decoded `Clip "A"` and the present empty string. Raw price retains `"2.50"`. Conversion leaves these SKUs distinct. Lookup returns hardware, special, hardware, hardware in query order. The two Bool vectors are `[1,1,1,0]` and `[1,0,1,1]`. Their conjunction selects input rows 0 and 2. Projection preserves requested column order; numeric inputs are Int `[3,2]` and Float64 `[2.5,4.25]`. Products are Float64 `[7.5,8.5]` and the sum is 16.0. Use Mojj's existing numeric verb entry points for the final operations. These particular numbers are exactly representable; a general currency contract would require a separate scale, rounding and overflow decision.

## Phase 1 · Whole text cells and key lookup

Start with owning Mojo strings in a rank-one text column and an explicit scalar-key overload. A field of any length, including zero or one character, occupies one row. Define equality by exact valid UTF-8 content, case-sensitive with whitespace preserved and no normalization. Thus composed and decomposed spellings can be different keys. Scope the initial operations to length in rows, positional take, equality with scalar extension or equal-length columns, and copying/ownership across function returns. Disallow numeric coercion. Offsets into a shared UTF-8 buffer could reduce allocations later, after profiling and checking buffer lifetime. Fixed-width character matrices require padding and lose the original trailing-space boundary without lengths. General boxed nouns permit ragged or mixed cells but introduce recursive ownership, fill and opening semantics throughout the evaluator.

Represent a dictionary by ordered unique text keys and one homogeneous value column (Text, Int, Bool or Float64). Check equal lengths and uniqueness at construction, report both duplicate positions, and publish only a valid result. An ordered pair of vectors with linear search gives a reference implementation. An internal key-to-offset hash index is interchangeable if exact equality, insertion order and diagnostics stay identical. Do not derive enumeration order from hash iteration. Start immutable so an index cannot become stale.

A scalar hit returns one typed value; vector lookup returns a same-dtype vector with the query length, including zero. Preserve repeated queries. Strict lookup fails atomically at the first unknown key, with query position and key. If callers need outer enrichment, add a distinct find operation yielding positions plus a found mask or a caller-supplied same-type default; only gather validated hits. The value zero and the empty string can both be successful hits. A first-wins or last-wins ingestion policy would require an explicit opt-in and a use case.

**Gate.** Test empty dictionary with empty and nonempty queries, empty key, duplicate construction, repeated hits, reordered keys, unknown after a hit, Unicode distinctions and all supported value types. Verify that input mutation or destruction cannot alter constructed values. Cross-check lookup against J's index-of on boxed keys followed by guarded from. J index-of selects the first matching item and returns the length on a miss; Mojj's proposed uniqueness and miss checks are deliberate application semantics. [J index-of](https://www.jsoftware.com/help/dictionary/di.htm)

## Phase 2 · Ordered columns and row selection

Use a closed column variant carrying a text column or an existing rank-one numeric/Bool Noun. Reject scalar and higher-rank inputs, including one scalar beside a length-one column. A table owns ordered (name, column) pairs and an explicit row count. Require unique, nonempty names by exact text equality, including names with spaces or punctuation; preserve spelling. Every column has that row count. Construction and derived operations validate before returning. An empty projection of an N-row table retains N rows; a typed header-only table has zero rows. An API constructing a table from no columns needs an explicit count or a documented default of zero.

Column lookup accepts a name and returns a typed column. Projection accepts a list, rejects unknown and repeated names, and preserves requested order. Adding a computed column checks row count and name collision; replacing a column, if offered, is explicit and keeps its position. A row-index vector accepts Ints, permits duplicates, normalizes negative indices as gather does, and rejects out-of-range positions before exposing a result. A mask accepts only rank-one Bool with exactly N entries, even for one row; preserve encounter order, schema and column dtypes when none match. Compute retained indices once, then take each column with the same indices. Expression verbs receive the extracted Noun; combining numeric predicates or a text-equality Bool vector therefore has ordinary array semantics. General integer replication via dyadic J `#` is a separate contract. Row-oriented records simplify per-row input but require transposition for these kernels. A dictionary alone cannot enforce equal lengths, mixed column types and an independent row count.

**Gate.** Test bad constructors and selectors, negative/repeated row picks, all-false and empty masks, zero-column masks, name/order preservation, length mismatch on derived columns, and mixed-type projection. Verify that projecting then masking equals masking then projecting for a mask computed from the original table. Test the acceptance example with columns constructed in memory before introducing CSV.

## Phase 3 · CSV decoding and schema conversion

Implement the pure decoder over bytes or a string first. A host wrapper may read a file and surface I/O errors. Assume UTF-8 with a required first header record, comma delimiter, double-quote quoting, doubled internal quote, LF or CRLF record terminators, and optional final terminator. Strip a UTF-8 BOM only at file start. Reject invalid UTF-8, duplicate or empty headers, empty input, unequal field counts, and bare CR outside quotes. Header-only input is valid. Decode every field as exact text after CSV unescaping; preserve whitespace, leading zeros and embedded newlines (including CRLF). A record terminator finishes the record without adding a phantom record at EOF. A blank physical record outside quotes contains one empty field and follows ordinary width checks.

Use states for field start, unquoted field, quoted field and after closing quote. At field start, comma emits an empty field. In quoted state commas and newlines are data. After a quote, another quote contributes one quote and resumes the field; otherwise require delimiter, terminator or EOF. Reject bare quotes in unquoted text, trailing junk after a closing quote, and EOF in quoted state. Track logical record, field, physical line and byte offset for diagnostics. A terminal delimiter creates a present final empty field. `""` and an unquoted empty field decode identically. A short row is malformed, while `NA`, spaces and `0` are present strings. This preserves decoded text, not the original choice of quoting.

Apply a separate ordered schema to the raw table. First version requires a matching name set, resolves by exact name and emits schema order. Text is identity. Define Int as optional ASCII sign plus decimal digits, checked for host Int range; define Float64 as a finite decimal with optional sign, fraction and decimal exponent. Consume the whole field with locale-independent punctuation; reject overflow, whitespace, empty numeric cells, NaN and infinity. Specify Bool tokens explicitly if enabled (proposal: exactly `true` and `false`). On failure include logical record, column and target type; leave the raw table reusable and return no partial result. Do not infer a numeric SKU, treat an empty numeric as zero or silently trim text. For optional data later, introduce a per-column validity mask and explicit schema missing tokens. Decide missing predicates and reduction behavior before allowing nullable columns into verbs. A quote-sensitive missing policy would also require retaining lexical provenance in phase 3.

**Gate.** Run the sales fixture from bytes through the final numeric reduction. Add multiline LF and CRLF within quotes, escaped quote next to comma, final empty at EOF, blank record, BOM, Unicode, preserved spaces, header-only, wrong widths, invalid encoding and each malformed quoting transition. Verify diagnostic coordinates after multiline fields. Test reordered schema, missing/extra names, overflow, exponent, numeric junk and an empty price. Compare valid decoded fixtures with an independent CSV reader configured for the same dialect. Defer streaming until needed; then run the same corpus split at each byte boundary, especially between CR/LF, quote pairs and multibyte code units. J's tables/dsv add-on illustrates separated-value input and explicit numeric conversion; it supports configurable delimiters and has its own semantics. [J tables/dsv](https://github.com/jsoftware/tables_dsv)

## Phase 4 · Conditional literal and expression integration

Decide whether Mojj needs character-array programming or principally whole-field lookup. J has single-quoted character literals, doubles a quote inside one, makes one character an atom and represents a longer or empty literal as a list. Boxes keep variable-length character lists as separate items. J's rectangular array term “table” alone does not imply a named heterogeneous column schema. [Learning J, lists and tables](https://www.jsoftware.com/docs/help802/learning/02.htm)

If J-compatible array operations are required, start with ASCII character atoms and homogeneous arrays. Proposed examples: `'x'` has rank zero, `''` shape [0], `'0012'` shape [4], `'can''t'` shape [5], and `1 { '0012'` yields character `'0'`. Equality between character arrays follows supported shape agreement and yields Bool atoms; whole-key equality compares complete cells. Ravel a character atom to make a one-character vector. Convert a field to/from a character vector through an explicit checked API, preserving empty and one-character fields; reject non-ASCII on conversion in this slice. Table and CSV UTF-8 support can ship independently. Specify reshape, tally, gather, match and display before accepting the dtype in phrases. Reject arithmetic and mixed numeric/character construction. Defer implicit fill/padding, general boxes, collation and Unicode indexing until required. A UTF-8 byte index, Unicode scalar index and grapheme index give different answers; switching between them silently would break shape and gather.

An alternative is a whole-text scalar noun with arrays of whole strings. Then `'0012'` could be a scalar key, but tally and indexing would diverge from J. Prefer host whole-text cells plus explicit bridges unless a caller needs this language divergence. Avoid overloading double quote (rank) or curly braces (gather) for object literals. Before any dictionary or table syntax, try bound host operations: bind a key dictionary or a column name, apply the resulting pure operation to a query or table, then compose with a predicate or numeric verb. Candidate later phrase `'units' col sales` means one complete name on the left and a table on the right; `keys lookup families` means a vector of whole keys on the left and a dictionary on the right. Both need a value/valence contract, a representation for whole-key lists and session support for structured values. Reserve no words until parse ambiguity, compatibility with existing names and a real caller justify them. Keep file access, schema configuration and conversion errors in the host layer.

**Compiler/editor gate.** Introduce a text literal AST kind with exact source span and a decoded payload; retain original spelling for inspection and diagnostics. Scan quoted regions before keywords and punctuation. Keep the 512-byte limit explicit; an initial ASCII phrase need not admit multiline source literals to support multiline CSV. Exercise description and evaluation on the same parsed tree, ensure lowering preserves opaque literals and never selects numeric kernels for them. Audit session binding, printing and Mojo source escaping, highlighting, completion suppression inside literals, explain JSON/HTML escaping and VS Code selection offsets. Share lexical fixtures across Mojo, Python and JS. Include `'=: ( + axis'`, a quoted bound verb name, doubled quote, unterminated quote, empty text, HTML metacharacters, and an existing rank phrase. Test compile-time evaluation, prompt assignment/readback, selected-source explain and editor recovery after closing a quote. If Unicode phrase text is approved, map UTF-8 byte spans to editor UTF-16 positions and test non-BMP input before removing both ASCII guards.

## Verification and decisions

Direct verification on 2026-12-01 included source and planning inspection and a local J probe using the repository reference harness's checksum-verified Darwin ARM J 9.6.3 runtime. Ranks of `'x'` and `''` were 0 and 1; shape of `'can''t'` was 5. For boxed keys `'001';'001';'01'` and queries `'01';'001';'x'`, index-of yielded `2 0 3`. Boolean copy `1 0 1 # 5 7 8` yielded `5 8`; gather `2 0 { 5 7 8` yielded `8 5`. These probes cover primitive precedents only. Independently decoded the sales fixture with Python’s CSV reader, checked all four labels and both selected SKUs, and recomputed the total of 16.0. All relative planning links resolved in the local worktree; the module proposal is currently untracked. No Mojj implementation, editor execution, performance measurement or core suite run formed part of this plan. Future implementation gates include `pixi run test`, `pixi run demo` and `pixi run package-smoke` for core changes, with pinned J comparison for shared semantics and project-specific fixtures for the stricter contracts.

High confidence that the column boundary fits existing numeric operations, based on exact typed Nouns and leading-axis gather. A Mojo 1.1 prototype exposing prohibitive copy costs or ownership constraints would reopen the storage choice. Confidence is lower for first-class tables in trains: the inspected verb and session machinery expects Nouns. Prototype value dispatch, description and evaluation before proposing a language-wide value union.

User decisions that determine scope:

1. Is the host-only pipeline sufficient for the first release, or must a prompt user run the entire example? The latter needs bindings for tables, dictionaries and operations beyond quoted literals.
2. Should literals follow J character rank, or denote scalar whole strings? The recommended pilot preserves J rank for ASCII and keeps Unicode whole cells in the library.
3. Does the first workload require nullable numerics, permissive duplicate-key handling, another CSV dialect or exact monetary arithmetic? Each changes an observable result or failure policy. Until supported by actual inputs, use strict keys, explicit conversion, the specified UTF-8 dialect and ordinary Float64 arithmetic.
