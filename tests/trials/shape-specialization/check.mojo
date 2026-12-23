"""Compare static and dynamic shapes at the public and typed boundaries."""

from std.math import inf, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from mojj import Expr, MeanFold, SharedReduce, Square, SumFold
from fixed import Generic, SquareMean


def check[n: Int](values: List[Float64]) raises:
    comptime Known = SquareMean[DType.float64, 1, n]
    comptime Dynamic = SquareMean[DType.float64, 1]
    comptime assert Known.output_rank == 0 and Known.mapped_rank == 1
    comptime assert Known.element == DType.float64
    var expected = Expr["mean of square"].reduce(values)
    var stream = MeanFold[Square]()
    comptime if n <= 5:
        comptime for i in range(n):
            stream.update(values[n - 1 - i])
    else:
        for i in reversed(range(n)):
            stream.update(values[i])
    var shared = SharedReduce[SumFold[], MeanFold[], Square].evaluate(values)
    for result in [
        Known.evaluate(values), Dynamic.evaluate(values), Generic.evaluate(values),
        stream.finish(n), shared[1],
    ]:
        if n == 0:
            assert_true(isnan(result) and isnan(expected))
        else:
            assert_equal(bitcast[DType.uint64](result), bitcast[DType.uint64](expected))


def main() raises:
    check[0]([])
    check[1]([-0.0])
    check[3]([1., 2., 3.])
    # Fusing the first product into the addition raises the mean by 2.
    var witness: List[Float64] = [134217729., 1.25]
    assert_equal(Expr["mean of square"].reduce(witness), Float64(9007199388958720))
    check[2](witness)
    check[4]([134217728., 1., 1., 1.])
    check[4]([1., 1., 1., 134217728.])
    check[5]([0.1, -0.2, 0.3, -0.4, 0.5])
    check[2]([inf[DType.float64](), -inf[DType.float64]()])
    check[2]([bitcast[DType.float64](UInt64(0x7ff8000000000042)), 1.])
    check[2]([5e-324, 1.e308])
    check[4096](List[Float64](length=4096, fill=0.375))
    with assert_raises(contains="declared vector extent"):
        _ = SquareMean[DType.float64, 1, 3].evaluate([1., 2.])
    with assert_raises(contains="declared vector extent"):
        _ = SquareMean[DType.float64, 1, 0].evaluate([1.])
    # Vary the order and neighbours of the rounding witness. Cover both
    # signs, loss of subnormal squares, underflow and finite overflow.
    var atoms: List[Float64] = [
        -0., 5.e-324, 1.e-160, -1., 1.25, 134217727., 134217728.,
        134217729., -134217729., 1.e154, 1.e308,
    ]
    var cases = 0
    for a in atoms:
        for b in atoms:
            check[2]([a, b])
            cases += 1
            for c in atoms:
                check[3]([a, b, c])
                cases += 1
    assert_equal(cases, 1452)
    print("11 shape cases,", cases, "ordered vectors and two length errors passed")
