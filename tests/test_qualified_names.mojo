"""Exact scientific names retain operations, source names and J grammar."""
from std.collections import List
from std.testing import assert_equal, assert_true, assert_raises
from mojj import Expr, Noun, numpy_sum, scipy_special_entr
from mojj.nouns import NounDType
from mojj._syntax import Kind, parse
from mojj.numpy_unary import UnaryRegistry
from mojj._session import Session, evaluate, validate_name


def test_qualified_names() raises:
    var matrix = Noun(List[Float64]([1., 2., 3., 4., 5., 6.])).with_shape([2, 3])
    var got = Expr["numpy.sum axis 0"].monad(matrix)
    assert_true(got.dtype == NounDType.FLOAT64)
    assert_equal(got.dims(), List[Int]([3]))
    assert_equal(got.as_floats(), List[Float64]([5., 7., 9.]))
    assert_equal(got.as_floats(), numpy_sum(matrix, 0).as_floats())
    assert_equal(Expr["numpy.sum"].monad(matrix).as_float(), 21.)
    assert_equal(Expr["numpy.sum axis _1"].monad(matrix).as_floats(), List[Float64]([6., 15.]))
    var probabilities = Noun(List[Float64]([0.125, 0.25, 0.625]))
    var entropy = Expr["numpy.sum of scipy.special.entr"].monad(probabilities)
    assert_equal(entropy.as_float(), numpy_sum(scipy_special_entr(probabilities)).as_float())
    assert_true(entropy.dtype == NounDType.FLOAT64)
    assert_equal(Expr["numpy.sum axis 0"].describe(), "numpy.sum axis 0")
    assert_equal(Expr["scipy.special.entr"].describe(), "scipy.special.entr")
    assert_equal(Expr["numpy.sum of scipy.special.entr"].describe(), "compose_all(numpy.sum, scipy.special.entr)")
    assert_equal(UnaryRegistry.index("scipy.special.entr"), UnaryRegistry.index("scipy_special_entr"))
    var ast = parse("scipy.special.entr")
    assert_equal(ast.name_at(0), "scipy.special.entr")
    assert_true(ast.nodes[ast.root].kind == Kind.SCIENTIFIC_UNARY)
    for source in List[String]([
        "numpy.missing", "numpy.sum.extra", "scipy.special.entr.extra",
        "scipy.special.log.expit", "numpy.abs", "numpy.arcsinh", "numpy.amin",
        "numpy.concatenate", "scipy.sparse.csr.matvec",
    ]):
        for session in [False, True]:
            var bad = parse("  " + source, session=session)
            assert_equal(bad.error, "Mojj syntax at byte 2: unknown qualified word '" + source + "'")
    var env = Session()
    env.assign("numpy", Noun(99))
    env.assign("scipy", Noun(88))
    env.assign("A", matrix.copy())
    assert_equal(evaluate["numpy.sum axis 0 A"](env).as_floats(), got.as_floats())
    assert_equal(evaluate["numpy"](env).as_int(), 99)
    env.assign("numpy_sum", Noun(7))
    env.assign("scipy_special_entr", probabilities.copy())
    assert_equal(evaluate["numpy_sum"](env).as_int(), 7)
    assert_equal(evaluate["numpy.sum scipy_special_entr"](env).as_float(), 1.)
    assert_equal(Expr["modifier numpy_sum f is f of f\nincrement numpy_sum"].apply(2.), 4.)
    assert_equal(Expr["modifier twice scipy_special_entr is scipy_special_entr of scipy_special_entr\nincrement twice"].apply(2.), 4.)
    assert_equal(Expr["modifier numpy_sum f is f of f\nnumpy.sum"].monad(matrix).as_float(), 21.)
    assert_equal(Expr["numpy.square derivative"].describe(), "scalar_derivative(2&*)")
    assert_equal(Expr["numpy.positive derivative"].describe(), "scalar_derivative(1)")
    with assert_raises():
        validate_name("numpy.sum")
    for qualified in List[String](["numpy.sum", "numpy.custom", "scipy.special.entr"]):
        var declaration = parse("modifier " + qualified + " f is f\n1")
        assert_equal(declaration.error, "Mojj syntax at byte 9: qualified definitions are reserved: '" + qualified + "'")
    var parameter = parse("modifier local numpy.custom is numpy.custom\n1")
    assert_equal(parameter.error, "Mojj syntax at byte 15: modifier parameter must be a simple name: 'numpy.custom'")
    assert_true(parse("numpy .sum", session=True).error != "")
    assert_true(parse("numpy. sum", session=True).error != "")
    assert_true(parse("numpy . sum", session=True).error != "")
    assert_true(parse("numpy.take.along.axis", session=True).error != "")
    assert_equal(Expr["i. 2 3"].value().dims(), List[Int]([2, 3]))
    assert_equal(Expr["o. 1"].value().as_float(), Expr["circle 1"].value().as_float())
    assert_equal(Expr[".5"].value().as_float(), 0.5)
    assert_equal(Expr["numpy.sum.5"].value().as_float(), 0.5)
    assert_equal(Expr["1 2 3 (+/ . *) 4 5 6"].value().as_int(), 32)
    assert_equal(Expr["1 2 3(+/ . *)4 5 6"].value().as_int(), 32)
    assert_equal(Expr["+/i.3"].value().as_int(), 3)
    with assert_raises(contains="Dot monad is unsupported"):
        _ = Expr["(+/ . *)i.2"].value()
    with assert_raises():
        _ = Expr["numpy.sum axis 2"].monad(matrix)
    with assert_raises():
        _ = Expr["scipy.special.entr"].monad(Noun(1))


def main() raises:
    test_qualified_names()
    print("PASS qualified scientific names")
