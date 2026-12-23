"""Check aligned allocation scaling of mixed mask operations."""
from std.benchmark import keep
from std.testing import assert_equal
from mojj import Expr, Noun
from measure import begin, check_counter, end


def sample[phrase: StringLiteral](mask: Noun, values: Noun, reverse: Bool) raises -> UInt64:
    keep(mask.bool_values.unsafe_ptr())
    keep(values.int_values.unsafe_ptr())
    begin(True)
    var output = Expr[phrase].dyad(values, mask) if reverse else Expr[phrase].dyad(mask, values)
    var row = end()
    keep(output.int_values.unsafe_ptr())
    assert_equal(row[2], UInt64(0))
    assert_equal(len(output.int_values), len(values.int_values))
    assert_equal(output.int_values[0], 1 if phrase == "numpy.multiply" else (2 if phrase == "numpy.add" else 0))
    print(phrase, reverse, len(values.int_values), row[0], row[1], sep=",")
    return row[1]


def check[phrase: StringLiteral](reverse: Bool) raises:
    var small = sample[phrase](Noun(List[Bool](length=4096, fill=True)),
                               Noun(List[Int](length=4096, fill=1)), reverse)
    var large = sample[phrase](Noun(List[Bool](length=1048576, fill=True)),
                               Noun(List[Int](length=1048576, fill=1)), reverse)
    assert_equal(large - small, UInt64((1048576 - 4096) * 8))


def main() raises:
    check_counter()
    for reverse in [False, True]:
        check["numpy.multiply"](reverse)
        check["numpy.add"](reverse)
        check["numpy.subtract"](reverse)
