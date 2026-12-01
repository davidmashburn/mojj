"""Owned UTF-8 cells, strict key lookup, typed tables, and CSV decoding.

These are host-library values. Extract numeric columns as ``Noun`` vectors
before applying Mojj's numeric verbs; text never passes through its parser.
"""

from std.collections import Dict, List
from std.math import isfinite

from .arrays import Gather
from .nouns import Noun, NounDType, VECTOR_RANK


struct ColumnType(Equatable, ImplicitlyCopyable):
    """The four supported homogeneous column types."""

    var _tag: Int

    def __init__(out self, tag: Int):
        self._tag = tag

    def __eq__(self, other: Self) -> Bool:
        return self._tag == other._tag

    def __ne__(self, other: Self) -> Bool:
        return not self == other

    def describe(self) -> String:
        if self == Self.TEXT:
            return "Text"
        if self == Self.INT:
            return "Int"
        if self == Self.FLOAT64:
            return "Float64"
        if self == Self.BOOL:
            return "Bool"
        return "unsupported column type"

    comptime TEXT = Self(0)
    comptime INT = Self(1)
    comptime FLOAT64 = Self(2)
    comptime BOOL = Self(3)


def _checked_indices(indices: Noun, count: Int) raises -> Noun:
    if indices.rank != VECTOR_RANK or indices.dtype != NounDType.INT:
        raise Error("row indices require a rank-one Int noun")
    var result = List[Int]()
    for i in range(indices.length()):
        var index = indices.int_values[i]
        if index < 0:
            index += count
        if index < 0 or index >= count:
            raise Error("row index out of range at selector position " + String(i))
        result.append(index)
    return Noun(result)


struct TextColumn(Sized):
    """A rank-one owning list of whole, exact UTF-8 text cells."""

    var _values: List[String]

    def __init__(out self, values: List[String]):
        self._values = values.copy()

    def __len__(self) -> Int:
        return len(self._values)

    def values(self) -> List[String]:
        return self._values.copy()

    def at(self, index: Int) raises -> String:
        if index < 0 or index >= len(self):
            raise Error("text cell index out of range")
        return self._values[index]

    def copy(self) -> Self:
        return Self(self._values)

    def take(self, indices: Noun) raises -> Self:
        var positions = _checked_indices(indices, len(self))
        return self._take(positions)

    def _take(self, positions: Noun) -> Self:
        var result = List[String]()
        for i in range(positions.length()):
            result.append(self._values[positions.int_values[i]])
        return Self(result)

    def equal(self, scalar: String) -> Noun:
        """Compare complete cells, extending a scalar key over every row."""
        var result = List[Bool]()
        for i in range(len(self)):
            result.append(self._values[i] == scalar)
        return Noun(result)

    def equal(self, other: Self) raises -> Noun:
        if len(self) != len(other):
            raise Error("text equality requires equal column lengths")
        var result = List[Bool]()
        for i in range(len(self)):
            result.append(self._values[i] == other._values[i])
        return Noun(result)


struct Column(Sized):
    """A whole-text column or an exact rank-one Int/Float64/Bool noun."""

    var _type: ColumnType
    var _text: TextColumn
    var _noun: Noun

    def __init__(out self, text: TextColumn):
        self._type = ColumnType.TEXT
        self._text = text.copy()
        self._noun = Noun(0)

    def __init__(out self, noun: Noun) raises:
        if noun.rank != VECTOR_RANK:
            raise Error("a numeric table column must have rank one")
        if noun.dtype == NounDType.INT:
            self._type = ColumnType.INT
        elif noun.dtype == NounDType.FLOAT64:
            self._type = ColumnType.FLOAT64
        elif noun.dtype == NounDType.BOOL:
            self._type = ColumnType.BOOL
        else:
            raise Error("unsupported numeric column dtype")
        self._text = TextColumn(List[String]())
        self._noun = noun.copy()

    def __len__(self) -> Int:
        if self._type == ColumnType.TEXT:
            return len(self._text)
        return self._noun.length()

    def dtype(self) -> ColumnType:
        return self._type

    def as_text(self) raises -> TextColumn:
        if self._type != ColumnType.TEXT:
            raise Error("as_text requires a Text column")
        return self._text.copy()

    def as_noun(self) raises -> Noun:
        if self._type == ColumnType.TEXT:
            raise Error("text columns cannot be coerced to numeric nouns")
        return self._noun.copy()

    def copy(self) -> Self:
        var result = Self(self._text)
        result._type = self._type
        result._noun = self._noun.copy()
        return result^

    def take(self, indices: Noun) raises -> Self:
        var positions = _checked_indices(indices, len(self))
        return self._take(positions)

    def _take(self, positions: Noun) raises -> Self:
        if self._type == ColumnType.TEXT:
            return Self(self._text._take(positions))
        return Self(Gather.dyad(positions, self._noun))


struct KeyDictionary:
    """Immutable ordered unique UTF-8 keys and one homogeneous value column."""

    var _keys: TextColumn
    var _values: Column
    var _positions: Dict[String, Int]

    def __init__(out self, keys: TextColumn, values: Column) raises:
        if len(keys) != len(values):
            raise Error("dictionary keys and values must have equal lengths")
        var positions = Dict[String, Int]()
        for i in range(len(keys)):
            var key = keys._values[i]
            if key in positions:
                raise Error(
                    "duplicate dictionary key at positions " + String(positions[key])
                    + " and " + String(i) + ": " + key
                )
            positions[key] = i
        self._keys = keys.copy()
        self._values = values.copy()
        self._positions = positions^

    def keys(self) -> TextColumn:
        return self._keys.copy()

    def values(self) -> Column:
        return self._values.copy()

    def _position(self, key: String, query_position: Int) raises -> Int:
        if key in self._positions:
            return self._positions[key]
        raise Error(
            "unknown dictionary key at query position " + String(query_position)
            + ": " + key
        )

    def lookup(self, query: TextColumn) raises -> Column:
        """Validate every hit before gathering; preserve query order and dtype."""
        var positions = List[Int]()
        for i in range(len(query)):
            positions.append(self._position(query._values[i], i))
        return self._values._take(Noun(positions))

    def text_at(self, key: String) raises -> String:
        """Return a scalar Text hit, rejecting a numeric dictionary."""
        var position = self._position(key, 0)
        if self._values._type != ColumnType.TEXT:
            raise Error("as_text requires a Text column")
        return self._values._text.at(position)

    def noun_at(self, key: String) raises -> Noun:
        """Return a scalar numeric/Bool hit, rejecting a Text dictionary."""
        var position = self._position(key, 0)
        if self._values._type == ColumnType.TEXT:
            raise Error("text columns cannot be coerced to numeric nouns")
        return self._values._noun.at(position)


struct Table:
    """Owned ordered columns, unique nonempty names, and an explicit row count."""

    var _names: List[String]
    var _columns: List[Column]
    var _row_count: Int

    def __init__(
        out self, names: List[String], columns: List[Column], row_count: Int,
    ) raises:
        if row_count < 0:
            raise Error("table row count must be nonnegative")
        if len(names) != len(columns):
            raise Error("table names and columns must have equal lengths")
        for i in range(len(names)):
            if names[i] == "":
                raise Error("table column names must be nonempty")
            for earlier in range(i):
                if names[earlier] == names[i]:
                    raise Error("duplicate table column name: " + names[i])
            if len(columns[i]) != row_count:
                raise Error("table column length mismatch: " + names[i])
        self._names = names.copy()
        self._columns = List[Column]()
        for i in range(len(columns)):
            self._columns.append(columns[i].copy())
        self._row_count = row_count

    def row_count(self) -> Int:
        return self._row_count

    def column_count(self) -> Int:
        return len(self._names)

    def names(self) -> List[String]:
        return self._names.copy()

    def _position(self, name: String) raises -> Int:
        for i in range(len(self._names)):
            if self._names[i] == name:
                return i
        raise Error("unknown table column: " + name)

    def column(self, name: String) raises -> Column:
        return self._columns[self._position(name)].copy()

    def project(self, names: List[String]) raises -> Self:
        var columns = List[Column]()
        for i in range(len(names)):
            for earlier in range(i):
                if names[earlier] == names[i]:
                    raise Error("repeated projection name: " + names[i])
            columns.append(self.column(names[i]))
        return Self(names, columns, self._row_count)

    def with_column(self, name: String, column: Column) raises -> Self:
        """Add a column; collisions are errors rather than implicit replacement."""
        var names = self._names.copy()
        var columns = List[Column]()
        for i in range(len(self._columns)):
            columns.append(self._columns[i].copy())
        names.append(name)
        columns.append(column.copy())
        return Self(names, columns, self._row_count)

    def rows_at(self, indices: Noun) raises -> Self:
        var positions = _checked_indices(indices, self._row_count)
        var columns = List[Column]()
        for i in range(len(self._columns)):
            columns.append(self._columns[i]._take(positions))
        return Self(self._names, columns, positions.length())

    def rows_where(self, mask: Noun) raises -> Self:
        if mask.rank != VECTOR_RANK or mask.dtype != NounDType.BOOL:
            raise Error("row mask requires a rank-one Bool noun")
        if mask.length() != self._row_count:
            raise Error("row mask length must equal table row count")
        var indices = List[Int]()
        for i in range(mask.length()):
            if mask.bool_values[i]:
                indices.append(i)
        return self.rows_at(Noun(indices))


struct SchemaField:
    """One exact column name and its explicit conversion target."""

    var name: String
    var target: ColumnType

    def __init__(out self, name: String, target: ColumnType):
        self.name = name
        self.target = target


def _digit(byte: Int) -> Bool:
    return 48 <= byte <= 57


def _parse_int(text: String) raises -> Int:
    var bytes = text.as_bytes()
    var end = text.byte_length()
    var i = 0
    var negative = False
    if end > 0 and (bytes[0] == 43 or bytes[0] == 45):
        negative = bytes[0] == 45
        i += 1
    if i == end:
        raise Error("expected an optional ASCII sign and decimal digits")
    # Accumulating negatively includes Int.MIN without negating it.
    var limit = Int.MIN if negative else -Int.MAX
    var threshold = (limit + 9) // 10
    var last_digit = threshold * 10 - limit
    var result = 0
    while i < end:
        var byte = Int(bytes[i])
        if not _digit(byte):
            raise Error("expected an optional ASCII sign and decimal digits")
        var digit = byte - 48
        if result < threshold or (result == threshold and digit > last_digit):
            raise Error("integer is outside the host Int range")
        result = result * 10 - digit
        i += 1
    return result if negative else -result


def _parse_float(text: String) raises -> Float64:
    var bytes = text.as_bytes()
    var end = text.byte_length()
    var i = 0
    if end > 0 and (bytes[0] == 43 or bytes[0] == 45):
        i += 1
    var digits = 0
    while i < end and _digit(Int(bytes[i])):
        i += 1
        digits += 1
    if i < end and bytes[i] == 46:
        i += 1
        while i < end and _digit(Int(bytes[i])):
            i += 1
            digits += 1
    if digits == 0:
        raise Error("expected a finite decimal Float64")
    if i < end and (bytes[i] == 69 or bytes[i] == 101):
        i += 1
        if i < end and (bytes[i] == 43 or bytes[i] == 45):
            i += 1
        var exponent_start = i
        while i < end and _digit(Int(bytes[i])):
            i += 1
        if exponent_start == i:
            raise Error("decimal exponent requires digits")
    if i != end:
        raise Error("unexpected data after decimal Float64")
    var value = Float64(text)
    if not isfinite(value):
        raise Error("decimal is outside the finite Float64 range")
    return value


def _convert_column(
    raw: TextColumn, name: String, target: ColumnType,
) raises -> Column:
    if target == ColumnType.TEXT:
        return Column(raw)
    var ints = List[Int]()
    var floats = List[Float64]()
    var bools = List[Bool]()
    for row in range(len(raw)):
        try:
            if target == ColumnType.INT:
                ints.append(_parse_int(raw._values[row]))
            elif target == ColumnType.FLOAT64:
                floats.append(_parse_float(raw._values[row]))
            elif target == ColumnType.BOOL:
                if raw._values[row] == "true":
                    bools.append(True)
                elif raw._values[row] == "false":
                    bools.append(False)
                else:
                    raise Error("Bool requires exactly true or false")
            else:
                raise Error("unsupported schema target")
        except error:
            raise Error(
                "conversion at logical record " + String(row + 2)
                + ", column " + name + ", target " + target.describe()
                + ": " + String(error)
            )
    if target == ColumnType.INT:
        return Column(Noun(ints))
    if target == ColumnType.FLOAT64:
        return Column(Noun(floats))
    if target == ColumnType.BOOL:
        return Column(Noun(bools))
    raise Error("unsupported schema target")


def convert(raw: Table, schema: List[SchemaField]) raises -> Table:
    """Convert all-text columns atomically, matching names and using schema order."""
    if len(schema) != raw.column_count():
        raise Error("schema must contain exactly the raw table's column names")
    var names = List[String]()
    var positions = List[Int]()
    for i in range(len(schema)):
        for earlier in range(i):
            if schema[earlier].name == schema[i].name:
                raise Error("repeated schema column: " + schema[i].name)
        positions.append(raw._position(schema[i].name))
        names.append(schema[i].name)
        var target = schema[i].target
        if (
            target != ColumnType.TEXT and target != ColumnType.INT
            and target != ColumnType.FLOAT64 and target != ColumnType.BOOL
        ):
            raise Error("unsupported schema target: " + schema[i].name)
        if raw._columns[positions[i]].dtype() != ColumnType.TEXT:
            raise Error("schema conversion requires an all-text raw table")
    var columns = List[Column]()
    for i in range(len(schema)):
        columns.append(_convert_column(
            raw._columns[positions[i]].as_text(), names[i], schema[i].target,
        ))
    return Table(names, columns, raw.row_count())


struct _CsvState(Equatable, ImplicitlyCopyable):
    var _tag: Int

    def __init__(out self, tag: Int):
        self._tag = tag

    def __eq__(self, other: Self) -> Bool:
        return self._tag == other._tag

    comptime START = Self(0)
    comptime UNQUOTED = Self(1)
    comptime QUOTED = Self(2)
    comptime CLOSED = Self(3)


def _csv_error(
    record: Int, field: Int, line: Int, byte: Int, message: String,
) -> Error:
    return Error(
        "CSV record " + String(record) + ", field " + String(field)
        + ", line " + String(line) + ", byte " + String(byte) + ": " + message
    )


def _utf8_width(data: List[UInt8], position: Int) -> Int:
    """Return a valid scalar's byte count, or zero for invalid UTF-8."""
    var first = Int(data[position])
    if first < 128:
        return 1
    var width = 0
    if 194 <= first <= 223:
        width = 2
    elif 224 <= first <= 239:
        width = 3
    elif 240 <= first <= 244:
        width = 4
    if width == 0 or position + width > len(data):
        return 0
    for offset in range(1, width):
        var byte = Int(data[position + offset])
        if byte < 128 or byte > 191:
            return 0
    var second = Int(data[position + 1])
    if (
        (first == 224 and second < 160) or (first == 237 and second > 159)
        or (first == 240 and second < 144) or (first == 244 and second > 143)
    ):
        return 0
    return width


struct _CsvColumns:
    var names: List[String]
    var columns: List[TextColumn]
    var rows: Int
    var has_header: Bool

    def __init__(out self):
        self.names = List[String]()
        self.columns = List[TextColumn]()
        self.rows = 0
        self.has_header = False

    def record(
        mut self, fields: List[String], record: Int, line: Int, byte: Int,
    ) raises:
        if not self.has_header:
            for i in range(len(fields)):
                if fields[i] == "":
                    raise _csv_error(record, i + 1, line, byte, "empty header")
                for earlier in range(i):
                    if fields[i] == fields[earlier]:
                        raise _csv_error(
                            record, i + 1, line, byte,
                            "duplicate header: " + fields[i],
                        )
                self.columns.append(TextColumn(List[String]()))
            self.names = fields.copy()
            self.has_header = True
            return
        if len(fields) != len(self.names):
            raise _csv_error(
                record, min(len(fields), len(self.names)) + 1, line, byte,
                "record width " + String(len(fields)) + " does not match header width "
                + String(len(self.names)),
            )
        for i in range(len(fields)):
            self.columns[i]._values.append(fields[i])
        self.rows += 1

    def table(self) raises -> Table:
        var columns = List[Column]()
        for i in range(len(self.columns)):
            columns.append(Column(self.columns[i]))
        return Table(self.names, columns, self.rows)


def parse_csv_bytes(data: List[UInt8]) raises -> Table:
    """Decode strict UTF-8 comma CSV with a required header, without inference.

    Diagnostics use one-based logical records, fields and physical lines, and
    zero-based offsets into the original bytes (including a leading BOM).
    """
    var position = 0
    if len(data) >= 3 and data[0] == 239 and data[1] == 187 and data[2] == 191:
        position = 3
    if position == len(data):
        raise _csv_error(1, 1, 1, position, "empty input requires a header")
    var state = _CsvState.START
    var record = 1
    var line = 1
    var fields = List[String]()
    var field = List[UInt8]()
    var open_record = False
    var result = _CsvColumns()
    while position < len(data):
        var byte = Int(data[position])
        var width = _utf8_width(data, position)
        if width == 0:
            raise _csv_error(record, len(fields) + 1, line, position, "invalid UTF-8")
        if state == _CsvState.QUOTED:
            if byte == 34:
                state = _CsvState.CLOSED
            else:
                for offset in range(width):
                    field.append(data[position + offset])
                if byte == 10:
                    line += 1
            position += width
            continue
        if byte == 34:
            if state == _CsvState.START:
                state = _CsvState.QUOTED
            elif state == _CsvState.CLOSED:
                field.append(34)
                state = _CsvState.QUOTED
            else:
                raise _csv_error(
                    record, len(fields) + 1, line, position, "bare quote in unquoted field",
                )
            open_record = True
            position += 1
            continue
        if byte == 44 or byte == 10 or byte == 13:
            if byte == 13 and (position + 1 == len(data) or data[position + 1] != 10):
                raise _csv_error(
                    record, len(fields) + 1, line, position, "bare CR outside quoted field",
                )
            fields.append(String(from_utf8=field))
            field = List[UInt8]()
            state = _CsvState.START
            if byte == 44:
                open_record = True
                position += 1
            else:
                result.record(fields, record, line, position)
                fields = List[String]()
                open_record = False
                record += 1
                line += 1
                position += 2 if byte == 13 else 1
            continue
        if state == _CsvState.CLOSED:
            raise _csv_error(
                record, len(fields) + 1, line, position, "unexpected data after closing quote",
            )
        state = _CsvState.UNQUOTED
        open_record = True
        for offset in range(width):
            field.append(data[position + offset])
        position += width
    if state == _CsvState.QUOTED:
        raise _csv_error(record, len(fields) + 1, line, position, "unterminated quoted field")
    if open_record:
        fields.append(String(from_utf8=field))
        result.record(fields, record, line, position)
    return result.table()


def parse_csv(text: String) raises -> Table:
    """Decode an already valid Mojo UTF-8 string using the same byte decoder."""
    var bytes = List[UInt8]()
    var span = text.as_bytes()
    for i in range(text.byte_length()):
        bytes.append(span[i])
    return parse_csv_bytes(bytes)
