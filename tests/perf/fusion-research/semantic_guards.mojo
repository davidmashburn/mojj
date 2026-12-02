"""Small counterexamples to tempting fusion rewrites. Uses public Mojj verbs."""
from std.memory import bitcast
from std.testing import assert_equal, assert_raises
from mojj import Expr, Noun, numpy_diff, numpy_sum
from mojj.verbs import Plus, Squared


def main() raises:
    var x = Noun(List[Float64]([1., 1.e16, 2.]))
    var measured = numpy_sum(numpy_diff(x)).as_float()
    var telescoped = x.float_values[2] - x.float_values[0]
    assert_equal(measured, 2.)
    assert_equal(telescoped, 1.)

    var terms = Noun(List[Float64]([1.e16, 1., -1.e16, 1., 0., 0., 0., 0.]))
    var left = Float64(0)
    for term in terms.float_values:
        left += term
    assert_equal(left, 1.)
    assert_equal(numpy_sum(terms).as_float(), 0.)

    var signal = Noun(List[Float64]([-0.0]))
    var kernel = Noun(List[Float64]([1.0]))
    var conv = Expr["((# @ [) ]\\ ]) (+/ . *) (|. @ [)"].dyad(kernel, signal)
    assert_equal(bitcast[DType.uint64](conv.float_values[0]), UInt64(0x8000000000000000))
    var seeded = Float64(0.) + signal.float_values[0] * kernel.float_values[0]
    assert_equal(bitcast[DType.uint64](seeded), UInt64(0))

    # Both stages can overflow. Eager square checks every atom before the sum.
    var ints = Noun(List[Int]([Int.MAX, 3037000499, 3037000499]))
    with assert_raises(contains="overflow in square"):
        _ = Expr["sum of square"].monad(ints)
    with assert_raises(contains="overflow in addition"):
        var acc = Squared.monad(ints.at(2))
        for i in range(1, -1, -1):
            acc = Plus.dyad(Squared.monad(ints.at(i)), acc)
    print("passed: telescoping, pairwise grouping, signed-zero seed, checked error priority")
