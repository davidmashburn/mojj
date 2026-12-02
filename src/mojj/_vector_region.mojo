"""Extract strict Float64 vector pipelines from whole-result composition."""

from ._syntax import Kind, NumberKind, Syntax
from .nouns import Noun


def _collect(ast: Syntax, index: Int, mut stages: List[Int]) -> Bool:
    var n = ast.nodes[index]
    if n.kind == Kind.COMPOSE:
        return _collect(ast, n.b, stages) and _collect(ast, n.a, stages)
    if n.kind == Kind.NUMPY_DIFF:
        if n.a != 0 and ast.numbers[ast.nodes[n.a].a].integer not in (-1, 0):
            return False
    elif n.kind == Kind.FORK:
        if not (
            ast.nodes[n.a].kind == Kind.DROP and ast.nodes[n.b].kind == Kind.MINUS
            and ast.nodes[n.c].kind == Kind.CURTAIL
        ):
            return False
    elif n.kind == Kind.BIND_LEFT or n.kind == Kind.BIND_RIGHT:
        var left = n.kind == Kind.BIND_LEFT
        var lit = ast.nodes[n.a if left else n.b]
        var op = ast.nodes[n.b if left else n.a].kind
        if lit.kind != Kind.LITERAL or lit.b != 1:
            return False
        if op != Kind.PLUS and op != Kind.NUMPY_ADD:
            return False
        if op == Kind.NUMPY_ADD and ast.numbers[lit.a].kind != NumberKind.REAL:
            return False
    else:
        return False
    stages.append(index)
    return True


def _stages(ast: Syntax, index: Int) -> List[Int]:
    var stages = List[Int]()
    if not _collect(ast, index, stages):
        return List[Int]()
    return stages^


def _difference_count(ast: Syntax, stages: List[Int]) -> Int:
    var count = 0
    for index in stages:
        var kind = ast.nodes[index].kind
        if kind == Kind.NUMPY_DIFF or kind == Kind.FORK:
            count += 1
    return count


struct _VectorRegion[ast: Syntax, node: Int]:
    comptime stages = _stages(Self.ast, Self.node)
    comptime differences = _difference_count(Self.ast, Self.stages)
    # Each nested difference doubles the number of source reads per output.
    comptime supported = len(Self.stages) > 0 and Self.differences <= 2

    @staticmethod
    def accepts(y: Noun) -> Bool:
        return (
            Self.supported and y.is_vector() and y.is_float64()
            and len(y._dimensions) == 0 and len(y.int_values) == 0
            and len(y.bool_values) == 0
        )

    @staticmethod
    @always_inline
    def element[count: Int](values: List[Float64], i: Int) -> Float64:
        comptime if count == 0:
            return values[i]
        else:
            comptime n = Self.ast.nodes[Self.stages[count - 1]]
            comptime if n.kind == Kind.NUMPY_DIFF or n.kind == Kind.FORK:
                return Self.element[count - 1](values, i + 1) - Self.element[count - 1](values, i)
            else:
                comptime left = n.kind == Kind.BIND_LEFT
                comptime literal = Self.ast.nodes[n.a if left else n.b]
                comptime number = Self.ast.numbers[literal.a]
                comptime value = number.real if number.kind == NumberKind.REAL else Float64(number.integer)
                comptime if left:
                    return value + Self.element[count - 1](values, i)
                else:
                    return Self.element[count - 1](values, i) + value

    @staticmethod
    def run(y: Noun) -> Noun:
        var length = max(0, len(y.float_values) - Self.differences)
        var result = List[Float64](length=length, fill=0.0)
        for i in range(length):
            result[i] = Self.element[len(Self.stages)](y.float_values, i)
        return Noun.from_owned_float64(result^)
