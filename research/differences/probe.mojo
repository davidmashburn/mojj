from mojj import Noun
from mojj._session import Session, evaluate
from mojj.nouns import NounDType
from std.testing import assert_equal, assert_raises, assert_true

# PROGRAMS


def same(x: Noun, y: Noun) raises:
    assert_true(x.dtype == y.dtype)
    assert_equal(x.dims(), y.dims())
    if x.dtype == NounDType.INT:
        assert_equal(x.as_ints(), y.as_ints())
    else:
        assert_equal(x.as_floats(), y.as_floats())


def check[opt: Bool](x: Noun, var start: Noun, expected: Noun) raises:
    var env = Session()
    env.assign("samples", x.copy())
    same(evaluate[ROUND, opt](env), x)
    env.assign("deltas", evaluate[STEPS, opt](env))
    env.assign("start", start^)
    same(evaluate[RESTORE, opt](env), expected)
    same(evaluate[BACK, opt](env), env.lookup("deltas"))


def run[opt: Bool]() raises:
    var env = Session()
    var sample = evaluate[SAMPLES](env)
    env.assign("samples", sample.copy())
    same(evaluate[STEPS, opt](env), evaluate["3.0 _2.0 4.0"](env))
    same(evaluate[SHIFTED, opt](env), evaluate["7.0 10.0 8.0 12.0"](env))
    check[opt](sample, Noun(7.0), evaluate["7.0 10.0 8.0 12.0"](env))
    var matrix = evaluate["3 2 reshape 1 10 4 8 2 11"](env)
    check[opt](matrix, evaluate["7 4"](env), evaluate["3 2 reshape 7 4 10 2 8 5"](env))
    check[opt](matrix, Noun(7), evaluate["3 2 reshape 7 7 10 5 8 8"](env))
    check[opt](evaluate["1 reshape 2"](env), Noun(7), evaluate["1 reshape 7"](env))
    check[opt](evaluate["1 2 reshape 2"](env), Noun(7), evaluate["1 2 reshape 7"](env))
    var narrow = evaluate["2 0 reshape 2"](env)
    check[opt](narrow, evaluate["0 reshape 2"](env), narrow)

    env.assign("samples", evaluate["0 reshape 2"](env))
    same(evaluate[STEPS, opt](env), env.lookup("samples"))
    same(evaluate[ROUND, opt](env), Noun(List[Int]([0])))
    env.assign("samples", evaluate["0 2 reshape 2"](env))
    same(evaluate[STEPS, opt](env), env.lookup("samples"))
    same(evaluate[ROUND, opt](env), Noun(List[Int]([0, 0])).with_shape([1, 2]))

    env.assign("samples", Noun(List[Float64]([1e16, 0.0, 1.0])))
    same(evaluate[ROUND, opt](env), Noun(List[Float64]([1e16, 0.0, 0.0])))
    same(evaluate[FROM_LEFT, opt](env), env.lookup("samples"))
    env.assign("deltas", evaluate[STEPS, opt](env))
    same(env.lookup("deltas"), Noun(List[Float64]([-1e16, 1.0])))
    env.assign("start", Noun(1e16))
    same(evaluate[BACK, opt](env), Noun(List[Float64]([-1e16, 0.0])))
    env.assign("samples", Noun(List[Float64]([1e16, 1.0])))
    same(evaluate[FROM_LEFT, opt](env), Noun(List[Float64]([1e16, 0.0])))

    env.assign("samples", Noun(List[Int]([-1, 0, Int.MAX])))
    same(evaluate[STEPS, opt](env), Noun(List[Int]([1, Int.MAX])))
    with assert_raises(contains="Int overflow in addition"):
        _ = evaluate[ROUND, opt](env)
    same(evaluate[FROM_LEFT, opt](env), env.lookup("samples"))
    print("PASS differences, optimize =", opt)


def main() raises:
    run[False]()
    run[True]()
