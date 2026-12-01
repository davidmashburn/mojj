"""Public dense operations through typed, phrase, and session entry points."""
from std.testing import assert_equal, assert_raises

from mojj import Expr, Noun, diagonal, matmul, matmul_native, solve
from mojj._session import Session, evaluate
from mojj._syntax import Kind
from mojj.strings import _Syntax


def main() raises:
    var a = Noun(List[Float64]([0., 2., 1., 1.])).with_shape([2, 2])
    var b = Noun(List[Float64]([1., 2., 3., 4.])).with_shape([2, 2])
    var rhs = Noun(List[Float64]([4., 3.]))
    var env = Session()
    env.assign("a", a.copy())
    env.assign("b", b.copy())
    env.assign("rhs", rhs.copy())

    var expected = List[Float64]([6., 8., 4., 6.])
    assert_equal(matmul(a, b).as_floats(), expected)
    assert_equal(matmul_native(a, b).as_floats(), expected)
    assert_equal(evaluate["a matmul b"](env).as_floats(), expected)
    assert_equal(Expr["matmul"].dyad(a, b).dims(), [2, 2])
    assert_equal(solve(a, rhs).as_floats(), [1., 2.])
    assert_equal(evaluate["a solve rhs"](env).as_floats(), [1., 2.])
    assert_equal(diagonal(a).as_floats(), [0., 1.])
    assert_equal(Expr["diagonal"].monad(b).as_floats(), [1., 4.])

    assert_equal(
        Expr["diagonal 1 dot 2"].describe(),
        "monad(diagonal, dyad(insert(+) . *, 1, 2))",
    )
    assert_equal(Expr["diagonal of dot"].dyad(a, b).as_floats(), [6., 6.])
    # Check the actual lowering as well as its numerical answer.
    comptime syntax = _Syntax["diagonal a +/ . * b", True]
    comptime original = syntax.ast.nodes[syntax.ast.root]
    comptime lowered = syntax.lowered.nodes[syntax.lowered.root]
    comptime assert original.kind == Kind.MONAD
    comptime assert lowered.kind == Kind.DYAD
    comptime assert syntax.lowered.nodes[lowered.a].kind == Kind.COMPOSE
    assert_equal(evaluate["diagonal a +/ . * b"](env).as_floats(), [6., 6.])
    assert_equal(evaluate["diagonal a dot b"](env).as_floats(), [6., 6.])
    comptime scientific = _Syntax["diagonal a matmul b", True].lowered
    comptime assert scientific.nodes[scientific.root].kind == Kind.MONAD

    # A different consumer still sees the full product.
    assert_equal(evaluate["shape a dot b"](env).as_ints(), [2, 2])
    assert_equal(evaluate["diagonal a matmul b"](env).as_floats(), [6., 6.])
    var cancel = Noun(List[Float64]([1e16, -1e16, 1.])).with_shape([1, 3])
    var ones = Noun(List[Float64]([1., 1., 1.])).with_shape([3, 1])
    env.assign("a", cancel.copy())
    env.assign("b", ones.copy())
    assert_equal(evaluate["diagonal a dot b"](env).as_floats(), [0.])
    assert_equal(evaluate["a dot b"](env).as_floats(), [0.])
    _ = cancel._dimensions.pop()
    env.assign("a", cancel.copy())
    with assert_raises(contains="rank does not match"):
        _ = evaluate["diagonal a dot b"](env)
    with assert_raises(contains="requires two arguments"):
        _ = Expr["solve"].monad(a)
    with assert_raises(contains="requires one argument"):
        _ = Expr["diagonal"].dyad(a, b)
