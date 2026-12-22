"""Re-encode a parsed subset and compare the mapped-reduction recognizer."""

from std.math import inf, isnan
from std.memory import bitcast
from std.sys import size_of
from std.testing import assert_equal, assert_true
from std.utils import Variant
from mojj import Expr
from mojj._syntax import Kind, Node, Syntax, parse
from mojj._optimizer import _mapped_reduction, _is_map
from mojj.verbs import ComposeAll, Fork, Insert, Plus, Divide, Tally, Squared
from mojj.nouns import Noun


@fieldwise_init
struct Insertion(ImplicitlyCopyable):
    var verb: Int


@fieldwise_init
struct Composition(ImplicitlyCopyable):
    var outer: Int
    var inner: Int


@fieldwise_init
struct Train(ImplicitlyCopyable):
    var left: Int
    var center: Int
    var right: Int


comptime Payload = Variant[Kind, Insertion, Composition, Train]


@fieldwise_init
struct TypedNode(Copyable, Movable):
    var position: Int
    var depth: Int
    var payload: Payload


def encode(n: Node) raises -> Payload:
    if n.kind == Kind.INSERT:
        return Payload(Insertion(n.a))
    if n.kind == Kind.COMPOSE:
        return Payload(Composition(n.a, n.b))
    if n.kind == Kind.FORK:
        return Payload(Train(n.a, n.b, n.c))
    if n.a or n.b or n.c or n.kind == Kind.LITERAL:
        raise Error("outside the trial grammar")
    return Payload(n.kind)


def decode(n: TypedNode) -> Node:
    var node = Node(Kind.RIGHT, n.position, depth=n.depth)
    ref p = n.payload
    if p.isa[Insertion]():
        node.kind = Kind.INSERT
        node.a = p[Insertion].verb
    elif p.isa[Composition]():
        node.kind = Kind.COMPOSE
        node.a = p[Composition].outer
        node.b = p[Composition].inner
    elif p.isa[Train]():
        node.kind = Kind.FORK
        node.a = p[Train].left
        node.b = p[Train].center
        node.c = p[Train].right
    else:
        node.kind = p[Kind]
    return node


def convert(ast: Syntax) raises -> List[TypedNode]:
    if ast.error:
        raise Error(ast.error)
    var arena = List[TypedNode](capacity=len(ast.nodes))
    for n in ast.nodes:
        arena.append(TypedNode(n.position, n.depth, encode(n)))
    return arena^


def primitive(n: TypedNode, kind: Kind) -> Bool:
    return n.payload.isa[Kind]() and n.payload[Kind] == kind


def is_sum(nodes: List[TypedNode], i: Int) -> Bool:
    ref p = nodes[i].payload
    return p.isa[Insertion]() and primitive(nodes[p[Insertion].verb], Kind.PLUS)


def mapped(nodes: List[TypedNode], i: Int) -> Bool:
    ref p = nodes[i].payload
    if not p.isa[Composition]():
        return False
    ref inner = nodes[p[Composition].inner].payload
    if not inner.isa[Kind]() or not _is_map(inner[Kind]):
        return False
    var outer = p[Composition].outer
    if is_sum(nodes, outer):
        return True
    ref op = nodes[outer].payload
    if not op.isa[Train]():
        return False
    ref t = op[Train]
    return is_sum(nodes, t.left) and primitive(nodes[t.center], Kind.DIVIDE) and primitive(nodes[t.right], Kind.TALLY)


def check(source: String, expected: Bool) raises:
    var ast = parse(source)
    var arena = convert(ast)
    assert_equal(len(arena), len(ast.nodes))
    for i in range(len(arena)):
        var n = decode(arena[i])
        ref original = ast.nodes[i]
        assert_true(n.kind == original.kind)
        assert_equal(n.position, original.position)
        assert_equal(n.depth, original.depth)
        assert_equal(n.a, original.a)
        assert_equal(n.b, original.b)
        assert_equal(n.c, original.c)
        assert_equal(mapped(arena, i), _mapped_reduction(ast, i))
    assert_equal(mapped(arena, ast.root), expected)


def reject(source: String, expected: String) raises:
    try:
        _ = convert(parse(source))
    except e:
        assert_equal(String(e), expected)
        return
    raise Error("unexpected acceptance")


def main() raises:
    check("square", False)
    check("square plus double", False)
    check("plus insert", False)
    check("mean of square", True)
    check("plus insert of square", True)
    check("minus insert of square", False)
    check("mean of double", False)
    check("square of mean", False)
    check("square of " * 16 + "square", False)
    reject("mean of", "Mojj syntax at byte 0: incomplete or unsupported J phrase")
    reject("square of " * 17 + "square", "Mojj syntax at byte 167: expression nesting exceeds 16 levels")
    reject("minus square", "outside the trial grammar")
    assert_equal(Expr["square"].describe(), "*:")
    assert_equal(Expr["square plus double"].describe(), "fork(*:, +, +:)")
    assert_equal(Expr["plus insert"].describe(), "insert(+)")
    comptime MeanSquare = ComposeAll[Fork[Insert[Plus], Divide, Tally], Squared]
    assert_equal(Expr["mean of square"].describe(), "compose_all(fork(insert(+), %, #), *:)")
    assert_equal(MeanSquare.describe(), Expr["mean of square"].describe())
    var infinity = inf[DType.float64]()
    var payload = bitcast[DType.float64](UInt64(0xfff8000000000042))
    for data in [List[Float64](), List[Float64]([-0.0]), List[Float64]([1., 2., 3., 4.]),
                 List[Float64]([4., 3., 2., 1.]), List[Float64]([1.0e8, -1., 1., -1.]),
                 List[Float64]([infinity, -infinity]), List[Float64]([payload, 1.])]:
        var actual = Expr["mean of square"].reduce(data)
        var reference = MeanSquare.monad(Noun(data)).as_float()
        if len(data) == 0:
            assert_true(isnan(actual) and isnan(reference))
        else:
            assert_equal(bitcast[DType.uint64](actual), bitcast[DType.uint64](reference))
    print("node bytes (compact, typed):", size_of[Node](), size_of[TypedNode]())
