"""Exercise an exact, two-decimal sales-column contract on Mojj tables."""

from std.collections import List
from std.testing import assert_equal, assert_raises

from mojj import Expr, Noun, numpy_multiply
from mojj.tables import ColumnType, SchemaField, TextColumn, _parse_int, convert, parse_csv
from mojj.verbs import Insert, Plus, Times


def cents(value: String) raises -> Int:
    var size = value.byte_length()
    var bytes = value.as_bytes()
    var first = 0
    if size > 0 and (bytes[0] == 43 or bytes[0] == 45):
        first = 1
    var point = size - 3
    if point <= first or bytes[point] != 46:
        raise Error("expected signed decimal with two fractional digits")
    for i in range(first, size):
        if i != point and not (48 <= Int(bytes[i]) <= 57):
            raise Error("expected ASCII digits")
    return _parse_int(value.replace(".", ""))


def prices(column: TextColumn) raises -> Noun:
    var result = List[Int]()
    for row in range(len(column)):
        try:
            result.append(cents(column.at(row)))
        except error:
            raise Error("price at record " + String(row + 2) + ": " + String(error))
    return Noun(result)


def decimal_price(value: Int) -> String:
    # Dividing the signed input avoids negating Int.MIN.
    var divisor = -100 if value < 0 else 100
    var whole = value // divisor
    var fraction = abs(value % divisor)
    var sign = "-" if value < 0 else ""
    var pad = "0" if fraction < 10 else ""
    return String(sign, whole, ".", pad, fraction)


def main() raises:
    var raw = parse_csv("sku,units,price\n0012,3,0.10\n12,2,0.29\n0007,1,-0.03\n")
    var decoded = convert(raw, [
        SchemaField("sku", ColumnType.TEXT), SchemaField("units", ColumnType.INT),
        SchemaField("price", ColumnType.TEXT),
    ])
    var amount = prices(decoded.column("price").as_text())
    var lines = Times.dyad(decoded.column("units").as_noun(), amount)
    assert_equal(lines.as_ints(), List[Int]([30, 58, -3]))
    var total = Insert[Plus].monad(lines).as_int()
    assert_equal(total, 85)
    var saved = parse_csv("total\n" + decimal_price(total) + "\n")
    assert_equal(saved.column("total").as_text().at(0), "0.85")
    assert_equal(prices(saved.column("total").as_text()).at(0).as_int(), total)

    var billing = parse_csv("amount,billable\n0.30,true\n0.58,false\n-0.03,true\n-0.11,false\n")
    var billable = convert(billing, [
        SchemaField("amount", ColumnType.TEXT), SchemaField("billable", ColumnType.BOOL),
    ]).column("billable").as_noun()
    var amounts = prices(billing.column("amount").as_text())
    var charged = numpy_multiply(billable, amounts)
    assert_equal(charged.as_ints(), List[Int]([30, 0, -3, 0]))
    assert_equal(numpy_multiply(amounts, billable).as_ints(), charged.as_ints())
    assert_equal(Expr["numpy_multiply"].dyad(billable, amounts).as_ints(), charged.as_ints())
    var billed_total = Insert[Plus].monad(charged).as_int()
    assert_equal(billed_total, 27)
    var billed_saved = parse_csv("total\n" + decimal_price(billed_total) + "\n")
    assert_equal(billed_saved.column("total").as_text().at(0), "0.27")
    assert_equal(prices(billed_saved.column("total").as_text()).at(0).as_int(), billed_total)
    assert_equal(amounts.as_ints(), List[Int]([30, 58, -3, -11]))

    var probes = List[Int]([Int.MIN, Int.MIN + 1, -101, -100, -99, -1, 0, 1, 99, 100, Int.MAX])
    for v in probes:
        assert_equal(cents(decimal_price(v)), v)
    assert_equal(decimal_price(Int.MIN), "-92233720368547758.08")
    assert_equal(decimal_price(Int.MAX), "92233720368547758.07")
    assert_equal(decimal_price(cents("+001.20")), "1.20")
    assert_equal(decimal_price(cents("-0.00")), "0.00")

    var invalid = List[String](["", "1", "1.0", "1.005", ".10", "+.10", "1e2", " 1.00", "1,00", "１.00", "1.+0", "92233720368547758.08", "-92233720368547758.09"])
    for value in invalid:
        var source = TextColumn(["0.10", value])
        with assert_raises(contains="price at record 3"):
            _ = prices(source)
        assert_equal(source.at(1), value)
    with assert_raises(contains="overflow"):
        _ = Times.dyad(Noun(Int.MAX), Noun(2))
    with assert_raises(contains="overflow"):
        _ = Insert[Plus].monad(Noun(List[Int]([Int.MAX, 1])))
    print("exact sales total 0.85; billable sales/credits 0.27; signed cents, round trips and rejection controls passed")
