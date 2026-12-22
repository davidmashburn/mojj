"""Reverse rules for repeated inputs, rank agreement and explicit output seeds."""
from std.testing import assert_equal, assert_raises
from mojj import ArrayGrad, Bindings, Expr, Noun


def main() raises:
    var env = Bindings()
    env.assign("x", Expr["2 3 reshape 1.0 2 3 4 5 6"].value())
    env.assign("b", Expr["10.0 20"].value())
    var g = ArrayGrad["numpy.sum ((x times b) plus x)"].gradient(env)
    assert_equal(
        g.lookup("x").as_floats(), [11.0, 11.0, 11.0, 21.0, 21.0, 21.0]
    )
    assert_equal(g.lookup("b").as_floats(), [6.0, 15.0])
    var seed = Expr["2 3 reshape 1.0 2 3 4 5 6"].value()
    var unchanged = ArrayGrad["times x"].pullback(env, seed)
    assert_equal(unchanged.lookup("x").as_floats(), seed.as_floats())
    var scaled = ArrayGrad["x times 2.0"].pullback(env, seed)
    assert_equal(
        scaled.lookup("x").as_floats(), [2.0, 4.0, 6.0, 8.0, 10.0, 12.0]
    )
    with assert_raises(contains="seed"):
        _ = ArrayGrad["x times 2.0"].gradient(env)
    with assert_raises(contains="undefined name"):
        _ = ArrayGrad["square missing"].gradient(env)
    env.assign("x", Noun(List[Float64]([0., 0.])))
    var tanh = ArrayGrad["numpy.sum numpy.tanh x"].gradient(env)
    assert_equal(tanh.lookup("x").as_floats(), [1., 1.])
    env.assign("x", Noun(1))
    with assert_raises(contains="Float64"):
        _ = ArrayGrad["square x"].gradient(env)

    # The shared scalar contributes once per output, even when there are none.
    env.assign("x", Noun(3.0))
    env.assign("b", Noun.from_owned_float64(List[Float64]()))
    var empty = ArrayGrad["numpy.sum (x plus b)"].gradient(env)
    assert_equal(empty.lookup("x").as_float(), 0.0)
    assert_equal(empty.lookup("b").length(), 0)

    env.assign("b", Noun(4.0))
    var shared = ArrayGrad["(x times x) minus (x times b)"].gradient(env)
    assert_equal(shared.lookup("x").as_float(), 2.0)
    assert_equal(shared.lookup("b").as_float(), -3.0)
