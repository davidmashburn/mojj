# Text, dictionaries, CSV and typed tables

`mojj.tables` is a pure Mojo host library. It keeps complete UTF-8 text fields
separate from numeric `Noun` arrays, so a SKU such as `0012` keeps its identity.
Extract numeric columns to use the existing Mojj verbs. CSV contents and column
names are data; they are never expression source.

## Sales example

This complete program decodes the extract, applies an explicit schema, enriches
rows by SKU, selects positive hardware sales, and computes revenue with numeric
verbs. The result is `16.0`.

```mojo
from std.collections import List
from mojj import Noun
from mojj.predicates import And, Greater
from mojj.tables import (
    Column, ColumnType, KeyDictionary, SchemaField, TextColumn,
    convert, parse_csv,
)
from mojj.verbs import Insert, Plus, Times


def main() raises:
    var raw = parse_csv(
        "sku,label,units,price\n"
        "0012,\"Washer, zinc\",3,2.50\n"
        "12,Bolt,1,9.00\n"
        "0007,\"Clip \"\"A\"\"\",2,4.25\n"
        "0012,,0,2.50\n"
    )
    var schema: List[SchemaField] = [
        SchemaField("sku", ColumnType.TEXT),
        SchemaField("label", ColumnType.TEXT),
        SchemaField("units", ColumnType.INT),
        SchemaField("price", ColumnType.FLOAT64),
    ]
    var sales = convert(raw, schema)
    var families = KeyDictionary(
        TextColumn(["0007", "0012", "12"]),
        Column(TextColumn(["hardware", "hardware", "special"])),
    )
    var enriched = sales.with_column(
        "family", families.lookup(sales.column("sku").as_text()),
    )
    var positive = Greater.dyad(enriched.column("units").as_noun(), Noun(0))
    var hardware = enriched.column("family").as_text().equal("hardware")
    var billable = enriched.rows_where(And.dyad(positive, hardware)).project(
        ["sku", "units", "price"]
    )
    var revenue = Times.dyad(
        billable.column("units").as_noun(),
        billable.column("price").as_noun(),
    )
    print(Insert[Plus].monad(revenue).as_float())
```

The raw SKU cells are `0012`, `12`, `0007`, `0012`; raw prices retain spelling
such as `2.50`. Labels decode to `Washer, zinc`, `Bolt`, `Clip "A"`, and an empty
string. The two masks are `[true, true, true, false]` and
`[true, false, true, true]`. Their conjunction retains rows 0 and 2. Integer
units `[3, 2]` times Float64 prices `[2.5, 4.25]` produce Float64 revenues
`[7.5, 8.5]`. These values are exactly representable. General currency arithmetic
would need a separate rounding, scale, and overflow contract.

## Values and ownership

`TextColumn(List[String])` owns a rank-one sequence of whole cells. Empty and
one-character strings each occupy one row. `len(column)` counts rows;
`column.at(i)` returns one string, and `column.values()` returns a copy.
`column.take(indices)` accepts a rank-one Int `Noun`, supports negative indices
and repeated positions, and rejects out-of-range positions. `column.equal(key)`
extends one whole string over the rows; `column.equal(other_column)` requires
equal lengths. Both return rank-one Bool `Noun` vectors.

Equality is exact UTF-8 equality, case sensitive, with whitespace preserved and
no Unicode normalization. Composed `é` and decomposed `é` can be distinct keys.
Text has no implicit numeric conversion or character-array indexing here.

`Column(TextColumn(...))` holds text. `Column(Noun(...))` accepts only a rank-one
Int, Float64 or Bool noun; scalars and higher ranks fail. `column.dtype()` returns
the named `ColumnType.TEXT`, `.INT`, `.FLOAT64` or `.BOOL` value. `as_text()` and
`as_noun()` return typed copies and reject the wrong kind. Constructors, table
operations, dictionary accessors and extraction own or copy their data. Mutating
the supplied lists or extracted values does not change a constructed value.

## Key dictionaries

`KeyDictionary(keys: TextColumn, values: Column)` requires equal lengths and
unique keys. Duplicate errors identify the first and repeated zero-based
positions. Empty keys are valid. `keys()` and `values()` return owning copies in
the original order; an internal `Dict[String, Int]` indexes positions.

`lookup(query: TextColumn)` returns a `Column` of the same dtype in query order,
including repeated keys and empty queries. It validates every key before
gathering. The first unknown key raises an error with its zero-based query
position and exact key; no partial result is returned. Empty strings, numeric
zero and `false` are successful values. `text_at(key)` returns a scalar string
from a Text dictionary, and `noun_at(key)` returns a scalar numeric/Bool `Noun`.

The reference semantics correspond to exact key index-of followed by guarded
gather. Unlike J's first-match/miss-index behavior, this API rejects duplicate
keys during construction and rejects missing keys during lookup.

## Tables and selectors

Construct a table with
`Table(names: List[String], columns: List[Column], row_count: Int)`.
The explicit nonnegative row count also represents tables with zero columns.
Names must be nonempty and unique by exact equality; spaces and punctuation
are allowed. Name and column counts must match, and every column must have the
specified number of rows. Header-only typed tables therefore have zero rows.

| Operation | Contract |
| --- | --- |
| `row_count()`, `column_count()`, `names()` | Inspect row count, column count and ordered copied names. |
| `column(name)` | Return a copied typed column; unknown names fail. |
| `project(names)` | Preserve requested order; reject unknown or repeated names. Empty projection retains the row count. |
| `with_column(name, column)` | Add a column with the existing row count; reject empty names and collisions. |
| `rows_at(indices)` | Require rank-one Int; normalize negative positions; preserve duplicates and order; reject every invalid position before returning. |
| `rows_where(mask)` | Require rank-one Bool of exactly the row count, including for one row; retain encounter order and every column dtype. |

An all-false mask retains the schema with zero rows. Masks also work on
zero-column tables. Scalar masks, numeric masks and higher-rank masks fail.
These APIs select rows; they do not implement integer row replication.

## CSV decoding and schema conversion

`parse_csv(text: String)` and `parse_csv_bytes(data: List[UInt8])` return an
all-Text `Table`. The byte entry point validates UTF-8, rejecting malformed,
overlong, surrogate and out-of-range encodings. Both use the same decoder.

The supported dialect has a required first header record, commas, double-quote
quoting, doubled internal quotes, LF or CRLF record terminators and an optional
final terminator. Only a UTF-8 BOM at the very beginning is stripped. Quoted
commas and embedded LF/CRLF are preserved; terminal delimiters create a present
final empty cell. `""` and an unquoted empty field decode identically. A record
terminator adds no phantom record at EOF. A blank record contains one empty
field and must satisfy the ordinary width check. Whitespace and strings such
as `NA` or `0` remain present text.

Empty input, empty or duplicate headers, unequal record widths, bare quotes in
unquoted fields, junk after a closing quote, unterminated quotes, invalid UTF-8
and bare CR outside quotes raise errors. CSV diagnostics identify the one-based
logical record (header is 1), field and physical LF-based line, plus a zero-based
offset in the original bytes, including any leading BOM. Structural record and
header errors point to the detected record end. The decoder preserves decoded
text rather than the original quoting choices.

`convert(raw, schema: List[SchemaField])` requires an all-Text table and exactly
the same name set, rejects repeated names, and emits columns in schema order.
The targets are explicit:

| Target | Accepted text |
| --- | --- |
| `ColumnType.TEXT` | Every original text value, unchanged. |
| `ColumnType.INT` | Optional ASCII `+`/`-` followed by decimal digits; checked against the host `Int` range. |
| `ColumnType.FLOAT64` | Optional ASCII sign, decimal digits with an optional decimal point (at least one digit in total), and optional `e`/`E` exponent with optional sign and required digits. The result must be finite. |
| `ColumnType.BOOL` | Exactly `true` or `false`. |

Numeric conversion consumes the whole cell, uses a decimal point independent
of locale, and rejects whitespace, empty cells, junk, overflow, NaN and infinity.
Float64 conversion follows ordinary binary floating-point rounding, including
underflow to zero. It does not provide exact decimal or currency semantics.
Conversion errors identify the logical record, column and target type; the raw
table remains reusable and no partial typed table is returned. For an in-memory
raw table, logical record means row index plus 2, as though a header preceded it.

This slice has no inferred schema, nullable numerics, configurable dialect,
streaming decoder, file I/O wrapper, table expressions or quoted language
literals. Callers can read bytes with their host I/O code and pass them to the
pure decoder.

## Verification

`pixi run test-tables` exercises the sales workflow from constructed columns and
CSV bytes, every supported column dtype, strict lookup and conversion failures,
ownership, ordered projection, negative/repeated indices, empty schemas and
masks, Unicode distinctions, malformed UTF-8 and quoting, multiline coordinates,
and host integer boundaries. `pixi run package-tables-smoke` checks the module
through the compiled package. The sales example above is also executable Mojo.

The [host-loaded prompt trial](../tests/trials/table_prompt.py) runs the same
sales calculation across the library and a real Mojj session. Run
`pixi run python tests/trials/table_prompt.py` from the checkout. Mojo loads
the CSV, looks up the families and applies the selected mask. The Mojj prompt
computes and reads back the mask and revenue. Explain inspects those two phrases.
