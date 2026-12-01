"""Generate compiled Expr results for comparison with installed runtime phrases."""
from mojj import Expr
from std.math import inf, nan


def reference[phrase: StringLiteral](values: List[Float64]):
    print(String(phrase), end="\t")
    print(values, end="\t")
    try:
        print(Expr[phrase].reduce(values))
    except error:
        print("error ", error, sep="")


def vector_reference[phrase: StringLiteral](values: List[Float64]):
    print(String(phrase), end="\t")
    print(values, end="\t")
    try:
        print(Expr[phrase].map(values))
    except error:
        print("error ", error, sep="")


def fixture(values: List[Float64]):
    vector_reference["minus of square"](values)
    vector_reference["square of minus"](values)
    vector_reference["minus of square of minus of minus of square"](values)
    vector_reference["minus sum"](values)
    vector_reference["square minus tally"](values)
    reference["sum"](values)
    reference["mean"](values)
    reference["sum divide tally"](values)
    reference["sum of square"](values)
    reference["+/@:*:"](values)
    reference["times insert"](values)
    reference["tally"](values)
    reference["sum of minus"](values)
    reference["mean of square"](values)
    reference["mean of minus"](values)
    reference["square of sum"](values)
    reference["sum minus tally"](values)
    reference["tally divide sum"](values)
    reference["sum of (times square)"](values)
    reference["(sum plus tally) times (tally minus sum)"](values)
    reference["sum of (divide minus)"](values)
    reference["square of square of square of square of square of square of tally"](values)


def main():
    fixture(List[Float64]())
    fixture([-0.0])
    fixture([-3.0, 2.0, -2.0, 1.0])
    fixture([1.0e16, -1.0e16, 1.0])
    fixture([inf[DType.float64](), -inf[DType.float64]()])
    fixture([nan[DType.float64](), 1.0])
