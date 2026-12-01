"""Whole-text lookup, rectangular tables, strict CSV, and the sales pipeline."""

from std.collections import List
from std.testing import assert_equal, assert_raises

from mojj import Noun
from mojj.nouns import NounDType
from mojj.predicates import And, Greater
from mojj.tables import (
    Column, ColumnType, KeyDictionary, SchemaField, Table, TextColumn,
    convert, parse_csv, parse_csv_bytes,
)
from mojj.verbs import Insert, Plus, Times


def text(actual: TextColumn, expected: List[String]) raises:
    assert_equal(len(actual), len(expected))
    for i in range(len(expected)):
        assert_equal(actual.at(i), expected[i])


def ints(actual: Noun, expected: List[Int]) raises:
    assert_equal(actual.rank, 1)
    assert_equal(actual.dtype == NounDType.INT, True)
    assert_equal(actual.length(), len(expected))
    for i in range(len(expected)):
        assert_equal(actual.at(i).as_int(), expected[i])


def floats(actual: Noun, expected: List[Float64]) raises:
    assert_equal(actual.rank, 1)
    assert_equal(actual.dtype == NounDType.FLOAT64, True)
    assert_equal(actual.length(), len(expected))
    for i in range(len(expected)):
        assert_equal(actual.at(i).as_float(), expected[i])


def bools(actual: Noun, expected: List[Bool]) raises:
    assert_equal(actual.rank, 1)
    assert_equal(actual.dtype == NounDType.BOOL, True)
    assert_equal(actual.length(), len(expected))
    for i in range(len(expected)):
        assert_equal(actual.at(i).as_bool(), expected[i])


def schema() -> List[SchemaField]:
    return [
        SchemaField("sku", ColumnType.TEXT),
        SchemaField("label", ColumnType.TEXT),
        SchemaField("units", ColumnType.INT),
        SchemaField("price", ColumnType.FLOAT64),
    ]


def sales_text() -> String:
    return (
        "sku,label,units,price\n"
        "0012,\"Washer, zinc\",3,2.50\n"
        "12,Bolt,1,9.00\n"
        "0007,\"Clip \"\"A\"\"\",2,4.25\n"
        "0012,,0,2.50\n"
    )


def returned_dictionary() raises -> KeyDictionary:
    var local_keys: List[String] = ["key"]
    var local_values: List[String] = ["value"]
    return KeyDictionary(TextColumn(local_keys), Column(TextColumn(local_values)))


def check_sales(sales: Table) raises:
    var family = KeyDictionary(
        TextColumn(["0007", "0012", "12"]),
        Column(TextColumn(["hardware", "hardware", "special"])),
    )
    var enriched = sales.with_column(
        "family", family.lookup(sales.column("sku").as_text()),
    )
    text(enriched.column("family").as_text(), ["hardware", "special", "hardware", "hardware"])
    var positive = Greater.dyad(enriched.column("units").as_noun(), Noun(0))
    var hardware = enriched.column("family").as_text().equal("hardware")
    bools(positive, [True, True, True, False])
    bools(hardware, [True, False, True, True])
    var mask = And.dyad(positive, hardware)
    var billable = enriched.rows_where(mask).project(["sku", "units", "price"])
    text(billable.column("sku").as_text(), ["0012", "0007"])
    ints(billable.column("units").as_noun(), [3, 2])
    floats(billable.column("price").as_noun(), [2.5, 4.25])
    var products = Times.dyad(billable.column("units").as_noun(), billable.column("price").as_noun())
    floats(products, [7.5, 8.5])
    assert_equal(Insert[Plus].monad(products).as_float(), 16.0)
    var other_order = enriched.project(["sku", "units", "price"]).rows_where(mask)
    text(other_order.column("sku").as_text(), billable.column("sku").as_text().values())
    ints(other_order.column("units").as_noun(), billable.column("units").as_noun().as_ints())


def test_sales() raises:
    var columns: List[Column] = [
        Column(TextColumn(["0012", "12", "0007", "0012"])),
        Column(TextColumn(["Washer, zinc", "Bolt", "Clip \"A\"", ""])),
        Column(Noun(List[Int]([3, 1, 2, 0]))),
        Column(Noun(List[Float64]([2.5, 9.0, 4.25, 2.5]))),
    ]
    check_sales(Table(["sku", "label", "units", "price"], columns, 4))
    var bytes = List[UInt8]()
    var source = sales_text()
    var span = source.as_bytes()
    for i in range(source.byte_length()):
        bytes.append(span[i])
    var raw = parse_csv_bytes(bytes)
    text(raw.column("sku").as_text(), ["0012", "12", "0007", "0012"])
    text(raw.column("label").as_text(), ["Washer, zinc", "Bolt", "Clip \"A\"", ""])
    text(raw.column("price").as_text(), ["2.50", "9.00", "4.25", "2.50"])
    var sales = convert(raw, schema())
    check_sales(sales)
    assert_equal(sales.column("sku").dtype() == ColumnType.TEXT, True)


def test_text_and_dictionary() raises:
    assert_equal(returned_dictionary().text_at("key"), "value")
    var source: List[String] = ["", "x", "0012", "12", "é", "é", " x "]
    var cells = TextColumn(source)
    source[2] = "changed"
    var returned = cells.values()
    returned[3] = "also changed"
    text(cells, ["", "x", "0012", "12", "é", "é", " x "])
    bools(cells.equal("0012"), [False, False, True, False, False, False, False])
    bools(cells.equal(cells.copy()), [True, True, True, True, True, True, True])
    text(cells.take(Noun(List[Int]([-1, 2, 2, 0]))), [" x ", "0012", "0012", ""])
    with assert_raises(contains="equal column lengths"):
        _ = cells.equal(TextColumn(["x"]))
    with assert_raises(contains="out of range"):
        _ = cells.at(-1)
    with assert_raises(contains="out of range"):
        _ = cells.take(Noun(List[Int]([7])))
    with assert_raises(contains="rank-one Int"):
        _ = cells.take(Noun(0))
    var keys = TextColumn(["", "0012", "12", "é", "é"])
    var values: List[Int] = [0, 1, 2, 3, 4]
    var dictionary = KeyDictionary(keys, Column(Noun(values)))
    values[1] = 99
    var dictionary_keys = dictionary.keys().values()
    dictionary_keys[1] = "mutated"
    assert_equal(dictionary.noun_at("").as_int(), 0)
    assert_equal(dictionary.noun_at("0012").as_int(), 1)
    assert_equal(dictionary.noun_at("é").as_int(), 3)
    assert_equal(dictionary.noun_at("é").as_int(), 4)
    ints(dictionary.lookup(TextColumn(["12", "0012", "12"])).as_noun(), [2, 1, 2])
    ints(dictionary.lookup(TextColumn(List[String]())).as_noun(), List[Int]())
    with assert_raises(contains="query position 1: missing"):
        _ = dictionary.lookup(TextColumn(["0012", "missing"]))
    with assert_raises(contains="positions 0 and 2"):
        _ = KeyDictionary(TextColumn(["x", "y", "x"]), Column(Noun(List[Int]([1, 2, 3]))))
    with assert_raises(contains="equal lengths"):
        _ = KeyDictionary(TextColumn(["x"]), Column(Noun(List[Int]())))
    var empty = KeyDictionary(TextColumn(List[String]()), Column(TextColumn(List[String]())))
    text(empty.lookup(TextColumn(List[String]())).as_text(), List[String]())
    with assert_raises(contains="query position 0"):
        _ = empty.lookup(TextColumn([""]))
    var empty_int = KeyDictionary(TextColumn(List[String]()), Column(Noun(List[Int]())))
    ints(empty_int.lookup(TextColumn(List[String]())).as_noun(), List[Int]())
    var empty_float = KeyDictionary(TextColumn(List[String]()), Column(Noun(List[Float64]())))
    floats(empty_float.lookup(TextColumn(List[String]())).as_noun(), List[Float64]())
    var empty_bool = KeyDictionary(TextColumn(List[String]()), Column(Noun(List[Bool]())))
    bools(empty_bool.lookup(TextColumn(List[String]())).as_noun(), List[Bool]())
    var text_dict = KeyDictionary(TextColumn(["x"]), Column(TextColumn([""])))
    assert_equal(text_dict.text_at("x"), "")
    var float_dict = KeyDictionary(TextColumn(["x", "y"]), Column(Noun(List[Float64]([0.0, 2.5]))))
    floats(float_dict.lookup(TextColumn(["y", "x"])).as_noun(), [2.5, 0.0])
    assert_equal(float_dict.noun_at("x").as_float(), 0.0)
    var bool_dict = KeyDictionary(TextColumn(["x", "y"]), Column(Noun(List[Bool]([False, True]))))
    bools(bool_dict.lookup(TextColumn(["y", "x", "y"])).as_noun(), [True, False, True])
    assert_equal(bool_dict.noun_at("x").as_bool(), False)
    with assert_raises(contains="Text column"):
        _ = dictionary.text_at("0012")
    with assert_raises(contains="cannot be coerced"):
        _ = text_dict.noun_at("x")


def test_tables() raises:
    var names: List[String] = ["name, exact", "n", "flag"]
    var values = Noun(List[Int]([10, 20, 30]))
    var columns: List[Column] = [Column(TextColumn(["a", "b", "c"])), Column(values), Column(Noun(List[Bool]([True, False, True])))]
    var table = Table(names, columns, 3)
    names[0] = "renamed"
    values.int_values[0] = 99
    columns[0] = Column(TextColumn(["changed", "changed", "changed"]))
    var extracted = table.column("n").as_noun()
    extracted.int_values[0] = 99
    ints(table.column("n").as_noun(), [10, 20, 30])
    text(table.column("name, exact").as_text(), ["a", "b", "c"])
    var picked = table.rows_at(Noun(List[Int]([-1, 0, -1])))
    ints(picked.column("n").as_noun(), [30, 10, 30])
    text(picked.column("name, exact").as_text(), ["c", "a", "c"])
    var projected = table.project(["flag", "name, exact"])
    assert_equal(projected.names()[0], "flag")
    assert_equal(projected.names()[1], "name, exact")
    var none = table.rows_where(Noun(List[Bool]([False, False, False])))
    assert_equal(none.row_count(), 0)
    assert_equal(none.column_count(), 3)
    assert_equal(none.column("n").dtype() == ColumnType.INT, True)
    assert_equal(none.column("flag").dtype() == ColumnType.BOOL, True)
    text(none.column("name, exact").as_text(), List[String]())
    var zero = table.project(List[String]())
    assert_equal(zero.row_count(), 3)
    assert_equal(zero.column_count(), 0)
    assert_equal(zero.rows_where(Noun(List[Bool]([True, False, True]))).row_count(), 2)
    assert_equal(zero.rows_at(Noun(List[Int]([-1, -1]))).row_count(), 2)
    var empty = Table(List[String](), List[Column](), 0)
    assert_equal(empty.rows_where(Noun(List[Bool]())).row_count(), 0)
    var one = Table(["n"], [Column(Noun(List[Int]([1])))], 1)
    with assert_raises(contains="rank-one Bool"):
        _ = one.rows_where(Noun(True))
    with assert_raises(contains="rank one"):
        _ = Column(Noun(1))
    with assert_raises(contains="rank one"):
        _ = Column(Noun(List[Int]([1, 2])).with_shape([1, 2]))
    with assert_raises(contains="nonnegative"):
        _ = Table(List[String](), List[Column](), -1)
    with assert_raises(contains="names and columns"):
        _ = Table(["x"], List[Column](), 0)
    with assert_raises(contains="nonempty"):
        _ = Table([""], [Column(Noun(List[Int]()))], 0)
    with assert_raises(contains="duplicate"):
        _ = Table(["x", "x"], [Column(Noun(List[Int]())), Column(Noun(List[Int]()))], 0)
    with assert_raises(contains="length mismatch"):
        _ = Table(["x"], [Column(Noun(List[Int]([1])))], 0)
    with assert_raises(contains="repeated projection"):
        _ = table.project(["n", "n"])
    with assert_raises(contains="unknown table column"):
        _ = table.project(["missing"])
    with assert_raises(contains="duplicate"):
        _ = table.with_column("n", Column(values))
    with assert_raises(contains="length mismatch"):
        _ = table.with_column("short", Column(Noun(List[Int]([1]))))
    with assert_raises(contains="rank-one Bool"):
        _ = table.rows_where(Noun(True))
    with assert_raises(contains="rank-one Bool"):
        _ = table.rows_where(Noun(List[Int]([1, 0, 1])))
    with assert_raises(contains="rank-one Bool"):
        _ = table.rows_where(Noun(List[Bool]([True, False, True])).with_shape([1, 3]))
    with assert_raises(contains="mask length"):
        _ = table.rows_where(Noun(List[Bool]([True])))
    with assert_raises(contains="rank-one Int"):
        _ = table.rows_at(Noun(List[Float64]([1.0])))
    with assert_raises(contains="rank-one Int"):
        _ = table.rows_at(Noun(List[Int]([0, 1])).with_shape([1, 2]))
    with assert_raises(contains="out of range at selector position 1"):
        _ = table.rows_at(Noun(List[Int]([0, -4])))
    with assert_raises(contains="out of range"):
        _ = zero.rows_at(Noun(List[Int]([3])))


def test_csv() raises:
    var decoded = parse_csv("﻿key,label,last\r\n0012,\"Washer,\r\nzinc\",\r\n0007,\"Clip \"\"A\"\"\nnext\",end")
    text(decoded.column("key").as_text(), ["0012", "0007"])
    text(decoded.column("label").as_text(), ["Washer,\r\nzinc", "Clip \"A\"\nnext"])
    text(decoded.column("last").as_text(), ["", "end"])
    text(parse_csv("x,y\n\"a\"\",b\",\"\"").column("x").as_text(), ["a\",b"])
    text(parse_csv("x,y\na,").column("y").as_text(), [""])
    text(parse_csv("x\n\n").column("x").as_text(), [""])
    text(parse_csv("x\n \nNA\n0\n").column("x").as_text(), [" ", "NA", "0"])
    text(parse_csv("x\n🔥\né\né\n﻿").column("x").as_text(), ["🔥", "é", "é", "﻿"])
    var header = parse_csv("a,b\r\n")
    assert_equal(header.row_count(), 0)
    assert_equal(header.column_count(), 2)
    assert_equal(parse_csv("a,b").row_count(), 0)
    var bad: List[String] = ["", "﻿", "\n", "a,\n", "a,a", "a,b\nshort\n", "a\nx,y", "a\n\"unclosed", "a\nbare\"quote", "a\n\"closed\"junk", "a\rwrong", "a\nvalue\r", "a,b\n\n"]
    for i in range(len(bad)):
        with assert_raises(contains="CSV record"):
            _ = parse_csv(bad[i])
    with assert_raises(contains="CSV record 2, field 2, line 3, byte 11"):
        _ = parse_csv("a,b\n\"x\ny\",q\"bad")
    var invalid: List[List[UInt8]] = [
        [120, 10, 192, 175], [120, 10, 237, 160, 128],
        [120, 10, 244, 144, 128, 128], [120, 10, 226, 130],
        [120, 10, 128], [120, 10, 226, 65, 128],
    ]
    for i in range(len(invalid)):
        with assert_raises(contains="line 2, byte 2: invalid UTF-8"):
            _ = parse_csv_bytes(invalid[i])


def test_conversion() raises:
    var raw = parse_csv("n,f,b,s\n+12,.5,true,0012\n-7,1.e+2,false, 12 \n")
    var fields: List[SchemaField] = [SchemaField("s", ColumnType.TEXT), SchemaField("b", ColumnType.BOOL), SchemaField("f", ColumnType.FLOAT64), SchemaField("n", ColumnType.INT)]
    var typed = convert(raw, fields)
    assert_equal(typed.names()[0], "s")
    assert_equal(typed.names()[3], "n")
    text(typed.column("s").as_text(), ["0012", " 12 "])
    ints(typed.column("n").as_noun(), [12, -7])
    floats(typed.column("f").as_noun(), [0.5, 100.0])
    bools(typed.column("b").as_noun(), [True, False])
    var limits = convert(parse_csv("x\n" + String(Int.MIN) + "\n" + String(Int.MAX)), [SchemaField("x", ColumnType.INT)])
    ints(limits.column("x").as_noun(), [Int.MIN, Int.MAX])
    var bad_ints: List[String] = ["9223372036854775808", "-9223372036854775809", " 1", "1 ", "1.0", "1e2", "+", "-", "", "１２"]
    for i in range(len(bad_ints)):
        with assert_raises(contains="logical record 2, column x, target Int"):
            _ = convert(parse_csv("x\n\"" + bad_ints[i] + "\""), [SchemaField("x", ColumnType.INT)])
    var bad_floats: List[String] = ["", " 2.5", "2.5 ", "NaN", "inf", "-Infinity", "1e309", "1e", "1e+", ".", "1_2", "0x1", "2.5x"]
    for i in range(len(bad_floats)):
        with assert_raises(contains="target Float64"):
            _ = convert(parse_csv("x\n\"" + bad_floats[i] + "\""), [SchemaField("x", ColumnType.FLOAT64)])
    with assert_raises(contains="target Bool"):
        _ = convert(parse_csv("x\nTrue"), [SchemaField("x", ColumnType.BOOL)])
    with assert_raises(contains="exactly the raw"):
        _ = convert(raw, [SchemaField("n", ColumnType.INT)])
    with assert_raises(contains="repeated schema"):
        _ = convert(parse_csv("a,b\n1,2"), [SchemaField("a", ColumnType.INT), SchemaField("a", ColumnType.INT)])
    with assert_raises(contains="unknown table column"):
        _ = convert(parse_csv("a\n1"), [SchemaField("b", ColumnType.INT)])
    with assert_raises(contains="unsupported schema target"):
        _ = convert(parse_csv("a\n"), [SchemaField("a", ColumnType(99))])
    with assert_raises(contains="all-text raw table"):
        _ = convert(typed, fields)
    var empty = convert(parse_csv("a,b"), [SchemaField("b", ColumnType.FLOAT64), SchemaField("a", ColumnType.INT)])
    floats(empty.column("b").as_noun(), List[Float64]())
    ints(empty.column("a").as_noun(), List[Int]())
    var reusable = parse_csv("x,y\n0012,2.50\n12,\n")
    with assert_raises(contains="logical record 3, column y, target Float64"):
        _ = convert(reusable, [SchemaField("x", ColumnType.TEXT), SchemaField("y", ColumnType.FLOAT64)])
    text(reusable.column("x").as_text(), ["0012", "12"])
    text(reusable.column("y").as_text(), ["2.50", ""])


def main() raises:
    test_sales()
    test_text_and_dictionary()
    test_tables()
    test_csv()
    test_conversion()
    print("PASS test_tables")
