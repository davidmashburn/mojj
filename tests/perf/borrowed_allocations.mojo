"""Compare borrowed square reductions with explicit noun construction."""
from std.benchmark import keep
from std.memory import bitcast
from std.testing import assert_equal

from mojj import Expr, Noun
from measure import begin, check_counter, end


@no_inline
def original[phrase: StringLiteral](values: List[Float64]) raises -> Float64:
    return Expr[phrase].monad(Noun(values)).as_float()


def check[phrase: StringLiteral](values: List[Float64]) raises:
    var expected = original[phrase](values)
    assert_equal(Expr[phrase].reduce(values), expected)
    for block in range(3):
        keep(values.unsafe_ptr())
        begin(True)
        var before = original[phrase](values)
        var copied = end()
        keep(values.unsafe_ptr())
        begin(True)
        var after = Expr[phrase].reduce(values)
        var borrowed = end()
        assert_equal(bitcast[DType.uint64](before), bitcast[DType.uint64](after))
        assert_equal(copied[2], UInt64(0))
        assert_equal(borrowed[2], UInt64(0))
        print(phrase, len(values), block, copied[0], copied[1], borrowed[0], borrowed[1], sep=",")
        assert_equal(copied[0], UInt64(1))
        assert_equal(copied[1], UInt64(8 * len(values)))
        assert_equal(borrowed[0], UInt64(0))
        assert_equal(borrowed[1], UInt64(0))


def main() raises:
    check_counter()
    print("phrase,length,block,copied_calls,copied_bytes,borrowed_calls,borrowed_bytes")
    for n in [5, 4096, 1048576]:
        var x = List[Float64](length=n, fill=1.)
        x[0] = -3.
        check["sum of square"](x)
        check["mean of square"](x)
