"""Private benchmark ABI. run() accepts only nodes and root from prepare()."""

from mojj._syntax import Kind, Part, parse
from mojj.nouns import Noun
from mojj.verbs import Divide, Insert, Plus, Squared, Tally


# Each parsed node occupies four machine words in caller-owned storage.
comptime Nodes = Pointer[Int, ImmutAnyOrigin]


def execute(ast: Nodes, idx: Int, y: Noun) raises -> Noun:
    var offset = 4 * idx
    var kind = Kind(ast[unsafe_offset=offset])
    var a = ast[unsafe_offset=offset + 1]
    var b = ast[unsafe_offset=offset + 2]
    var c = ast[unsafe_offset=offset + 3]
    if kind == Kind.FORK and Kind(ast[unsafe_offset=4 * b]) == Kind.DIVIDE:
        return Divide.dyad(execute(ast, a, y), execute(ast, c, y))
    if kind == Kind.COMPOSE:
        return execute(ast, a, execute(ast, b, y))
    if kind == Kind.INSERT and Kind(ast[unsafe_offset=4 * a]) == Kind.PLUS:
        return Insert[Plus].monad(y)
    if kind == Kind.TALLY:
        return Tally.monad(y)
    if kind == Kind.SQUARE:
        return Squared.monad(y)
    raise Error("verb outside trial subset")


@export
def prepare(source: Pointer[UInt8, ImmutAnyOrigin], n: Int,
            nodes: Pointer[Int, MutAnyOrigin], capacity: Int) abi("C") -> Int:
    var phrase = String()
    for i in range(n):
        phrase += String(chr(Int(source[unsafe_offset=i])))
    var ast = parse(phrase)
    if ast.error != "" or ast.part != Part.VERB or len(ast.nodes) > capacity // 4:
        return -1
    for i in range(len(ast.nodes)):
        var node = ast.nodes[i]
        nodes[unsafe_offset=4 * i] = node.kind.code
        nodes[unsafe_offset=4 * i + 1] = node.a
        nodes[unsafe_offset=4 * i + 2] = node.b
        nodes[unsafe_offset=4 * i + 3] = node.c
    return ast.root


@export
def run(nodes: Nodes, root: Int, src: Pointer[Float64, ImmutAnyOrigin], n: Int, output: Pointer[Float64, MutAnyOrigin]) abi("C") -> Int32:
    try:
        var values = List[Float64](capacity=n)
        for i in range(n):
            values.append(src[unsafe_offset=i])
        output[] = execute(nodes, root, Noun.from_owned_float64(values^)).as_float()
        return 0
    except:
        return 1
