"""Prepare phrases on rank-one Float64 data with the Mojj parser."""

from mojj._syntax import Kind, Node, Part, Syntax, parse
from mojj._optimizer import _is_mean, _is_sum, _mapped_sum
from mojj.core import Compose, Identity, Negate, ScalarOp, Square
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
    comptime STREAM = Self(12)
    comptime IDENTITY = Self(13)
    comptime MEAN = Self(14)
    comptime VECTOR = Self(15)


# The parser permits 64 syntax nodes. A fork contributes at most three
# instructions of its own, and every other supported node contributes fewer.
comptime MAX_PROGRAM = 1 + 3 * 64  # Optional vector-result prefix.


def unsupported(tree: Syntax, node: Node, role: String) -> Error:
    var token = tree.name_at(node.position)
    if token == "" and node.position < tree.source.byte_length():
        token = chr(tree.byte(node.position))
    return Error("Mojj prepare at byte " + String(node.position) + ": '" + token
                 + "' is unsupported as " + role + " in a prepared phrase")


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


def prepare_phrase(source: String) raises -> List[UInt8]:
    from array_runtime import ArrayStep, emit_array

    var tree = parse(source, session=True)
    if tree.error != "":
        raise Error(tree.error)
    if tree.part != Part.VERB:
        if tree.nodes[tree.root].kind == Kind.NAME:
            raise Error("Mojj prepare expects a scientific operation in a named noun sentence")
        var program: List[UInt8] = [ArrayStep.PROGRAM.code]
        emit_array(tree, tree.root, program)
        return program^
    var steps = List[UInt8]()
    if not emit(tree, tree.root, False, steps):
        steps.insert(0, Step.VECTOR.code)
        return steps^
    # Select kernels by parsed operators, shared with compile-time Expr.
    # All other validated trees retain their ordinary stack program.
    var fold = tree.root
    var root = tree.nodes[fold]
    var mapping = Step.IDENTITY
    if root.kind == Kind.COMPOSE:
        var inner = tree.nodes[root.b].kind
        if inner == Kind.SQUARE:
            mapping = Step.SQUARE
        elif inner == Kind.MINUS:
            mapping = Step.NEGATE
        else:
            return steps^
        fold = root.a
    if _is_sum(tree, fold):
        return [Step.STREAM.code, mapping.code, Step.SUM.code]
    if _is_mean(tree, fold):
        return [Step.STREAM.code, mapping.code, Step.MEAN.code]
    return steps^


def evaluate_program(
    program: Pointer[UInt8, ImmutAnyOrigin], size: Int,
    src: Optional[Pointer[Float64, ImmutAnyOrigin]], count: Int,
) raises -> Noun:
    var stack = List[Noun]()
    var values = List[Float64](capacity=count)
    for i in range(count):
        values.append(src.value()[unsafe_offset=i])
    stack.append(Noun.from_owned_float64(values^))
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
    return stack.pop()


def _reduce[Op: ScalarOp](
    fold: Step, src: Optional[Pointer[Float64, ImmutAnyOrigin]], count: Int,
) raises -> Float64:
    if fold != Step.SUM and fold != Step.MEAN:
        raise Error("invalid prepared reduction")
    var total = Float64(0)
    if count:
        total = _mapped_sum[Op](src.value(), count)
    if fold == Step.MEAN:
        return total / Float64(count)
    return total


def evaluate_buffer(
    program: Pointer[UInt8, ImmutAnyOrigin], size: Int,
    src: Optional[Pointer[Float64, ImmutAnyOrigin]], count: Int,
) raises -> Float64:
    var first = Step(program[])
    if first == Step.COUNT and size == 1:
        return Float64(count)
    if first == Step.STREAM:
        if size != 3:
            raise Error("invalid prepared reduction length")
        var mapping = Step(program[unsafe_offset=1])
        var fold = Step(program[unsafe_offset=2])
        if mapping == Step.IDENTITY:
            return _reduce[Identity](fold, src, count)
        if mapping == Step.SQUARE:
            return _reduce[Square](fold, src, count)
        if mapping == Step.NEGATE:
            return _reduce[Negate](fold, src, count)
        raise Error("invalid prepared map")
    return evaluate_program(program, size, src, count).as_float()


def _map[Op: ScalarOp](
    src: Pointer[Float64, ImmutAnyOrigin], dst: Pointer[Float64, MutAnyOrigin], count: Int,
):
    comptime width = 4
    var end = count - count % width
    for i in range(0, end, width):
        var chunk = src.unsafe_load[width=width](i)
        comptime for lane in range(width):
            chunk[lane] = Op.apply(chunk[lane])
        dst.unsafe_store[width=width](i, chunk)
    for i in range(end, count):
        dst[unsafe_offset=i] = Op.apply(src[unsafe_offset=i])


def _map_pair[Inner: ScalarOp](
    outer: Step, src: Pointer[Float64, ImmutAnyOrigin],
    dst: Pointer[Float64, MutAnyOrigin], count: Int,
):
    if outer == Step.IDENTITY:
        _map[Inner](src, dst, count)
    elif outer == Step.SQUARE:
        _map[Compose[Square, Inner]](src, dst, count)
    else:
        _map[Compose[Negate, Inner]](src, dst, count)


def evaluate_vector(
    program: Pointer[UInt8, ImmutAnyOrigin], size: Int,
    src: Optional[Pointer[Float64, ImmutAnyOrigin]], count: Int,
    dst: Optional[Pointer[Float64, MutAnyOrigin]],
) raises:
    if size < 1:
        raise Error("empty prepared vector program")
    var unary = True
    for i in range(size):
        var op = Step(program[unsafe_offset=i])
        if op != Step.SQUARE and op != Step.NEGATE:
            unary = False
            break
    if unary:
        if not count:
            return
        # Fuse adjacent maps. Longer chains reuse the destination for each pair.
        var source = src.value()
        for i in range(0, size, 2):
            var inner = Step(program[unsafe_offset=i])
            var outer = Step.IDENTITY
            if i + 1 < size:
                outer = Step(program[unsafe_offset=i + 1])
            if inner == Step.SQUARE:
                _map_pair[Square](outer, source, dst.value(), count)
            else:
                _map_pair[Negate](outer, source, dst.value(), count)
            source = dst.value()
        return
    var result = evaluate_program(program, size, src, count)
    if not result.is_vector() or not result.is_float64() or result.length() != count:
        raise Error("invalid prepared vector result")
    for i in range(count):
        dst.value()[unsafe_offset=i] = result.float_values[i]
