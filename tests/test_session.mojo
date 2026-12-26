"""Borrow named operands inside a call and keep returned nouns independent."""
from std.collections import List
from std.testing import assert_equal, assert_raises

from mojj import Noun
from mojj._session import Session, assign_phrase, evaluate


def test_session() raises:
    var env = Session()
    with assert_raises(contains="undefined name: missing"):
        _ = evaluate["sum missing"](env)
    env.assign("data", Noun(List[Float64]([2., 3.])))
    env.assign("offset", Noun(1.))
    var snapshot = evaluate["data"](env)
    var identity = evaluate["identity data"](env)
    snapshot.float_values[0] = -5.
    identity.float_values[1] = -7.
    assert_equal(evaluate["sum of (times reflex) data"](env).as_float(), 13.)
    assert_equal(evaluate["data minus offset"](env).as_floats(), [1., 2.])
    assert_equal(evaluate["data plus data"](env).as_floats(), [4., 6.])
    assert_equal(evaluate["(sum data) minus offset"](env).as_float(), 4.)
    assert_equal(evaluate["offset minus sum data"](env).as_float(), -4.)
    with assert_raises(contains="undefined name: leftMissing"):
        _ = evaluate["leftMissing plus rightMissing"](env)
    with assert_raises(contains="undefined name: leftMissing"):
        _ = evaluate["(1 plus leftMissing) minus rightMissing"](env)
    with assert_raises(contains="undefined name: rightMissing"):
        _ = evaluate["data plus rightMissing"](env)
    _ = assign_phrase["sum data"](env, "data")
    assert_equal(evaluate["data"](env).as_float(), 5.)
    assert_equal(snapshot.as_floats(), [-5., 3.])
    assert_equal(identity.as_floats(), [2., -7.])
    env.forget("data")
    with assert_raises(contains="undefined name: data"):
        _ = evaluate["tally data"](env)


def main() raises:
    test_session()
