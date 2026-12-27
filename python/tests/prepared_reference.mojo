"""Emit the inputs and outcomes of compiled expressions for the installed wheel."""
from mojj import Expr, Noun
from mojj._verb_base import Verb
from mojj.verbs import ComposeAll, Divide, Doubled, Insert, Minus, Plus, Squared
from std.math import inf
from std.memory import bitcast


def write_noun(x: Noun) raises:
    # Preserve shape independently of flat storage, including empty axes.
    print(x.dims(), end=":")
    if x.is_float64():
        var bits = List[UInt64]()
        for i in range(x.length()):
            bits.append(bitcast[DType.uint64](x.at(i).as_float()))
        print("float64:", bits, sep="", end="")
    elif x.is_int():
        print("int64:", [x.as_int()] if x.is_scalar() else x.int_values.copy(), sep="", end="")
    else:
        print("bool:", [x.as_bool()] if x.is_scalar() else x.bool_values.copy(), sep="", end="")


def monad[phrase: StringLiteral](y: Noun) raises:
    print(String(phrase), end="\t")
    write_noun(y)
    print(end="\t")
    try:
        write_noun(Expr[phrase].monad(y))
    except error:
        print("error ", error, sep="", end="")
    print()


def dyad[phrase: StringLiteral](x: Noun, y: Noun) raises:
    print(String(phrase), end="\t")
    write_noun(x)
    print(end="\t")
    write_noun(y)
    print(end="\t")
    try:
        write_noun(Expr[phrase].dyad(x, y))
    except error:
        print("error ", error, sep="", end="")
    print()


def reference[phrase: StringLiteral](values: List[Float64]) raises:
    monad[phrase](Noun(values))


def materialized[phrase: StringLiteral, Map: Verb, reduce: Bool = False, mean: Bool = False](
    values: List[Float64],
) raises:
    # Build the mapped noun and reduce it independently of Expr's optimizer.
    var result = Map.monad(Noun(values))
    comptime if reduce:
        result = Insert[Plus].monad(result)
    comptime if mean:
        result = Divide.dyad(result, Noun(len(values)))
    print(String(phrase), end="\t")
    write_noun(Noun(values))
    print(end="\t")
    write_noun(result)
    print()


def fixture(values: List[Float64]) raises:
    materialized["times reflex", Squared](values)
    materialized["plus reflex", Doubled](values)
    materialized["double", Doubled](values)
    materialized["sum of (times reflex)", Squared, True](values)
    materialized["mean of (times reflex)", Squared, True, True](values)
    materialized["sum of (plus reflex)", Doubled, True](values)
    materialized["mean of (plus reflex)", Doubled, True, True](values)
    materialized["sum of double", Doubled, True](values)
    materialized["mean of double", Doubled, True, True](values)
    materialized["double of square", ComposeAll[Doubled, Squared]](values)
    materialized["square of double", ComposeAll[Squared, Doubled]](values)
    materialized["double of minus of double", ComposeAll[Doubled, ComposeAll[Minus, Doubled]]](values)
    reference["minus of square"](values)
    reference["square of minus"](values)
    reference["minus of square of minus of minus of square"](values)
    reference["minus sum"](values)
    reference["square minus tally"](values)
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
    reference["square"](values)
    reference["minus"](values)
    reference["negate"](values)
    reference["times"](values)
    reference["sign"](values)
    reference["*"](values)
    reference["sum of sign"](values)
    reference["sum of *"](values)
    reference["sum of times"](values)
    reference["*/"](values)
    reference["times square"](values)
    reference["square times sign"](values)


def main() raises:
    fixture(List[Float64]())
    fixture([-0.0])
    fixture([-3.0, 2.0, -2.0, 1.0])
    fixture([1.0e16, -1.0e16, 1.0])
    fixture([inf[DType.float64](), -inf[DType.float64]()])
    fixture([bitcast[DType.float64](UInt64(0xfff8000000000042)), 1.0])
    fixture([0., -0., 5.e-324, bitcast[DType.float64](UInt64(0x7ff0000000000001))])
    # Cross the four-lane map boundary with both NaN signs and a scalar tail.
    var quiet = bitcast[DType.float64](UInt64(0x7ff8000000000123))
    var signaling = bitcast[DType.float64](UInt64(0xfff0000000000456))
    fixture([quiet, -quiet, signaling, -signaling, -quiet])
    for x in [-2., -0., 0.25, 1.5]:
        var y = Noun(Float64(x))
        monad["times derivative"](y)
        monad["square derivative"](y)
        monad["(square times sin) derivative"](y)
        monad["(square of increment) derivative"](y)
        monad["numpy.tanh derivative"](y)
        monad["square derivative derivative"](y)
