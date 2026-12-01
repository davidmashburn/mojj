"""Prepare scalar reductions on rank-one Float64 data with the Mojj parser."""

from mojj._syntax import Kind, Node, Part, Syntax, parse
from mojj.nouns import Noun
from mojj.verbs import Divide, Insert, Minus, Plus, Squared, Tally, Times


struct Step(ImplicitlyCopyable, Equatable):
    var code: UInt8

    def __init__(out self, code: UInt8):
        self.code = code

    def __eq__(self, other: Self) -> Bool:
        return self.code == other.code

    def __ne__(self, other: Self) -> Bool:
        return self.code != other.code

    comptime DUP = Self(1)
    comptime SWAP = Self(2)
    comptime SQUARE = Self(3)
    comptime NEGATE = Self(4)
    comptime COUNT = Self(5)
    comptime SUM = Self(6)
    comptime PRODUCT = Self(7)
    comptime ADD = Self(8)
    comptime SUBTRACT = Self(9)
    comptime MULTIPLY = Self(10)
    comptime DIVIDE = Self(11)


# The parser permits 64 syntax nodes. A fork contributes at most three
# instructions of its own, and every other supported node contributes fewer.
comptime MAX_PROGRAM = 3 * 64


def unsupported(tree: Syntax, node: Node, role: String) -> Error:
    var token = tree.name_at(node.position)
    if token == "" and node.position < tree.source.byte_length():
        token = chr(tree.byte(node.position))
    return Error("Mojj prepare at byte " + String(node.position) + ": '" + token
                 + "' is unsupported as " + role + " in a prepared reduction")


def binary_step(tree: Syntax, index: Int) raises -> Step:
    var node = tree.nodes[index]
    if node.kind == Kind.PLUS:
        return Step.ADD
    if node.kind == Kind.MINUS:
        return Step.SUBTRACT
    if node.kind == Kind.TIMES:
        return Step.MULTIPLY
    if node.kind == Kind.DIVIDE:
        return Step.DIVIDE
    raise unsupported(tree, node, "a dyad")


def emit(tree: Syntax, index: Int, scalar: Bool, mut steps: List[UInt8]) raises -> Bool:
    """Emit a whole-noun monad and infer whether its result is an atom."""
    var node = tree.nodes[index]
    if node.kind == Kind.COMPOSE:
        var inner_scalar = emit(tree, node.b, scalar, steps)
        return emit(tree, node.a, inner_scalar, steps)
    if node.kind == Kind.FORK:
        steps.append(Step.DUP.code)
        var left_scalar = emit(tree, node.a, scalar, steps)
        steps.append(Step.SWAP.code)
        var right_scalar = emit(tree, node.c, scalar, steps)
        steps.append(binary_step(tree, node.b).code)
        return left_scalar and right_scalar
    if node.kind == Kind.HOOK:
        steps.append(Step.DUP.code)
        var right_scalar = emit(tree, node.b, scalar, steps)
        steps.append(binary_step(tree, node.a).code)
        return scalar and right_scalar
    if node.kind == Kind.INSERT:
        var op = tree.nodes[node.a]
        if op.kind == Kind.PLUS:
            steps.append(Step.SUM.code)
        elif op.kind == Kind.TIMES:
            steps.append(Step.PRODUCT.code)
        else:
            raise unsupported(tree, op, "an insertion operand")
        return True
    if node.kind == Kind.TALLY:
        steps.append(Step.COUNT.code)
        return True
    if node.kind == Kind.SQUARE:
        steps.append(Step.SQUARE.code)
        return scalar
    if node.kind == Kind.MINUS:
        steps.append(Step.NEGATE.code)
        return scalar
    raise unsupported(tree, node, "a monad")


def prepare_reduction(source: String) raises -> List[UInt8]:
    var tree = parse(source)
    if tree.error != "":
        raise Error(tree.error)
    if tree.part != Part.VERB:
        raise Error("Mojj prepare expects a verb; the source is a noun sentence")
    var steps = List[UInt8]()
    if not emit(tree, tree.root, False, steps):
        raise Error("Mojj prepare expects a scalar result for a vector input")
    return steps^


def evaluate_program(
    program: Pointer[UInt8, ImmutAnyOrigin], size: Int, var y: Noun
) raises -> Float64:
    var stack = List[Noun]()
    stack.append(y^)
    for i in range(size):
        var op = Step(program[unsafe_offset=i])
        if not len(stack):
            raise Error("invalid prepared program: missing operand")
        var right = stack.pop()
        if op == Step.DUP:
            stack.append(right.copy())
            stack.append(right^)
        elif op == Step.SQUARE:
            stack.append(Squared.monad(right))
        elif op == Step.NEGATE:
            stack.append(Minus.monad(right))
        elif op == Step.COUNT:
            stack.append(Tally.monad(right))
        elif op == Step.SUM:
            stack.append(Insert[Plus].monad(right))
        elif op == Step.PRODUCT:
            stack.append(Insert[Times].monad(right))
        else:
            if not len(stack):
                raise Error("invalid prepared program: missing dyadic operand")
            var left = stack.pop()
            if op == Step.SWAP:
                stack.append(right^)
                stack.append(left^)
            elif op == Step.ADD:
                stack.append(Plus.dyad(left, right))
            elif op == Step.SUBTRACT:
                stack.append(Minus.dyad(left, right))
            elif op == Step.MULTIPLY:
                stack.append(Times.dyad(left, right))
            elif op == Step.DIVIDE:
                stack.append(Divide.dyad(left, right))
            else:
                raise Error("invalid prepared program: unknown instruction")
    if len(stack) != 1:
        raise Error("invalid prepared program: expected one result")
    return stack.pop().as_float()
