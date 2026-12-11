"""Check tab-separated fixtures produced by the independent exact Python oracle."""

from mojj.polynomial import CheckedPolynomial
from std.sys import argv
from std.testing import assert_equal


def integers(text: String) raises -> List[Int]:
    var result = List[Int]()
    for field in text.split(","):
        result.append(Int(String(field)))
    return result^


def main() raises:
    var args = argv()
    var count = 0
    var content: String
    with open(args[1], "r") as fixtures:
        content = fixtures.read()
    for row in content.split("\n"):
        if row == "":
            continue
        var fields = String(row).split("\t")
        var source = String(fields[0])
        var polynomial = CheckedPolynomial(source)
        var derivative = polynomial.derivative()
        assert_equal(polynomial.coefficients(), integers(String(fields[1])))
        assert_equal(derivative.coefficients(), integers(String(fields[2])))
        var values = integers(String(fields[3]))
        var slopes = integers(String(fields[4]))
        var inputs = List[Int]([-3, -1, 0, 1, 2, 4])
        for i in range(len(inputs)):
            assert_equal(polynomial.evaluate_int(inputs[i]), values[i])
            assert_equal(derivative.evaluate_int(inputs[i]), slopes[i])
            assert_equal(polynomial.evaluate(Float64(inputs[i])), Float64(values[i]))
            assert_equal(derivative.evaluate(Float64(inputs[i])), Float64(slopes[i]))
        count += 1
    print("PASS exact polynomial oracle:", count, "phrases; coefficients, derivatives, and six signed inputs")
