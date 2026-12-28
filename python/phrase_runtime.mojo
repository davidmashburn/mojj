"""Prepare phrases on rank-one Float64 data with the Mojj parser."""

from mojj._scientific_names import scientific_name
from mojj._syntax import Kind, Node, Part, Syntax, WordRole, parse
from mojj._optimizer import _fold_map, _is_mean, _is_sum, _mapped_sum, _mapped_value
from mojj._float64 import _rounded_intermediate
from mojj.core import Identity, Negate, ScalarOp, Square
from mojj.nouns import Noun
from mojj.circle import Circle
from mojj.numpy_unary import UnaryRegistry
from mojj.predicates import GreaterEqual, LessEqual
from std.memory import bitcast
from mojj.verbs import Divide, Doubled, Insert, Minus, Plus, Squared, Tally, Times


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
    # A leading 16 selects the named-array interpreter.
    comptime SCALAR = Self(64)
    comptime CONSTANT = Self(65)
    comptime CIRCLE = Self(66)
    comptime SCIENTIFIC_UNARY = Self(67)
    comptime CHECK_SCALAR = Self(68)
    comptime DOUBLE = Self(69)
    comptime INCREMENT = Self(70)
    comptime DECREMENT = Self(71)
    comptime SIGN = Self(72)
    comptime TIMES_ONE = Self(73)


# Bound bytecode separately: symbolic differentiation retains shared AST nodes,
# while the stack program can visit a shared node more than once.
comptime MAX_PROGRAM = 1 + 3 * 64  # Optional vector-result prefix.


struct _Double(ScalarOp):
    @staticmethod
    def apply(value: Float64) -> Float64:
        return _mapped_value[Kind.DOUBLE.code](value)

    @staticmethod
    def describe() -> String:
        return "double"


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


def emit(
    tree: Syntax, index: Int, scalar: Bool, mut steps: List[UInt8], scalar_program: Bool = False,
) raises -> Bool:
    """Emit a whole-noun monad and infer whether its result is an atom."""
    var node = tree.nodes[index]
    if len(steps) >= MAX_PROGRAM:
        raise Error("prepared phrase exceeds the bounded instruction budget")
    if node.kind == Kind.DERIVATIVE:
        steps.append(Step.CHECK_SCALAR.code)
        _ = emit(tree, node.a, True, steps, True)
        return True
    if not scalar_program:
        var mapping = _fold_map(tree, index)
        if mapping == Kind.SQUARE or mapping == Kind.DOUBLE:
            steps.append((Step.SQUARE if mapping == Kind.SQUARE else Step.DOUBLE).code)
            return scalar
    if node.kind == Kind.TIMES:
        steps.append((Step.TIMES_ONE if node.role == WordRole.MULTIPLY else Step.SIGN).code)
        return scalar
    if scalar_program and (node.kind == Kind.RIGHT or node.kind == Kind.LEFT or node.kind == Kind.PLUS):
        steps.append(Step.IDENTITY.code)
        return scalar
    if scalar_program and node.kind == Kind.DOUBLE:
        steps.append(Step.DOUBLE.code)
        return scalar
    if scalar_program and (node.kind == Kind.GREATER_EQUAL or node.kind == Kind.LESS_EQUAL):
        steps.append((Step.INCREMENT if node.kind == Kind.GREATER_EQUAL else Step.DECREMENT).code)
        return scalar
    if scalar_program and node.kind == Kind.CONSTANT:
        var noun = tree.nodes[node.a]
        if noun.kind != Kind.LITERAL or noun.b != 1:
            raise unsupported(tree, noun, "a scalar constant")
        steps.append(Step.CONSTANT.code)
        var bits = bitcast[DType.uint64](tree.numbers[noun.a].real)
        for byte in range(8):
            steps.append(UInt8((bits >> UInt64(byte * 8)) & 255))
        return True
    if scalar_program and (node.kind == Kind.BIND_LEFT or node.kind == Kind.BIND_RIGHT):
        var noun = tree.nodes[node.a if node.kind == Kind.BIND_LEFT else node.b]
        var operator = tree.nodes[node.b if node.kind == Kind.BIND_LEFT else node.a]
        if noun.kind != Kind.LITERAL or noun.b != 1:
            raise unsupported(tree, noun, "a scalar binding")
        if operator.kind == Kind.CIRCLE and node.kind == Kind.BIND_LEFT:
            var selector = tree.numbers[noun.a].real
            if selector == 1 or selector == 2 or selector == 7:
                steps.append(Step.CIRCLE.code)
                steps.append(UInt8(selector))
                return scalar
            raise unsupported(tree, operator, "a circular selector")
        steps.append(Step.DUP.code)
        steps.append(Step.CONSTANT.code)
        var bits = bitcast[DType.uint64](tree.numbers[noun.a].real)
        for byte in range(8):
            steps.append(UInt8((bits >> UInt64(byte * 8)) & 255))
        if node.kind == Kind.BIND_LEFT:
            steps.append(Step.SWAP.code)
        steps.append(binary_step(tree, node.b if node.kind == Kind.BIND_LEFT else node.a).code)
        return scalar
    if scalar_program and node.kind == Kind.SCIENTIFIC_UNARY:
        steps.append(Step.SCIENTIFIC_UNARY.code)
        steps.append(UInt8(UnaryRegistry.index(scientific_name(tree.name_at(node.position)))))
        return scalar
    if node.kind == Kind.COMPOSE or (scalar_program and (node.kind == Kind.ATOP or node.kind == Kind.BOND_VERBS)):
        var inner_scalar = emit(tree, node.b, scalar, steps, scalar_program)
        return emit(tree, node.a, inner_scalar, steps, scalar_program)
    if node.kind == Kind.FORK:
        steps.append(Step.DUP.code)
        var left_scalar = emit(tree, node.a, scalar, steps, scalar_program)
        steps.append(Step.SWAP.code)
        var right_scalar = emit(tree, node.c, scalar, steps, scalar_program)
        steps.append(binary_step(tree, node.b).code)
        return left_scalar and right_scalar
    if node.kind == Kind.HOOK:
        steps.append(Step.DUP.code)
        var right_scalar = emit(tree, node.b, scalar, steps, scalar_program)
        steps.append(binary_step(tree, node.a).code)
        return scalar and right_scalar
    if scalar_program and node.kind == Kind.REFLEX:
        steps.append(Step.DUP.code)
        steps.append(binary_step(tree, node.a).code)
        return scalar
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


def contains_derivative(tree: Syntax, index: Int) -> Bool:
    """Inspect the reachable verb, excluding unused authored definitions."""
    # Children precede parents. A modifier may reuse a child on both
    # sides, so classify each node once and consult only the root.
    var found = List[Bool](length=index + 1, fill=False)
    for i in range(1, index + 1):
        var node = tree.nodes[i]
        if node.kind == Kind.DERIVATIVE:
            found[i] = True
        elif node.kind == Kind.FORK:
            found[i] = found[node.a] or found[node.c]
        elif node.kind in (Kind.COMPOSE, Kind.ATOP, Kind.BOND_VERBS, Kind.HOOK):
            found[i] = found[node.a] or found[node.b]
        elif node.kind == Kind.BIND_LEFT:
            found[i] = found[node.b]
        elif node.kind in (Kind.BIND_RIGHT, Kind.REFLEX, Kind.INSERT):
            found[i] = found[node.a]
    return found[index]


def prepare_phrase(source: String, array_capacity: Int = MAX_PROGRAM) raises -> List[UInt8]:
    from array_runtime import ArrayStep, emit_array

    var tree = parse(source, session=True)
    if tree.error != "":
        raise Error(tree.error)
    if tree.part != Part.VERB:
        if tree.nodes[tree.root].kind == Kind.NAME:
            raise Error("Mojj prepare expects a scientific operation in a named noun sentence")
        var program: List[UInt8] = [ArrayStep.PROGRAM.code]
        emit_array(tree, tree.root, program, array_capacity)
        return program^
    tree.check_argument(tree.nodes[tree.root].bad_monad)
    if tree.error != "":
        raise Error(tree.error)
    var steps = List[UInt8]()
    if contains_derivative(tree, tree.root):
        steps.append(Step.SCALAR.code)
        _ = emit(tree, tree.root, True, steps, True)
        if len(steps) > MAX_PROGRAM:
            raise Error("prepared phrase exceeds the bounded instruction budget")
        return steps^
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
        var shared_map = _fold_map(tree, root.b)
        if shared_map == Kind.SQUARE:
            mapping = Step.SQUARE
        elif shared_map == Kind.DOUBLE:
            mapping = Step.DOUBLE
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
    src: Optional[Pointer[Float64, ImmutAnyOrigin]], count: Int, scalar: Bool = False,
) raises -> Noun:
    var stack = List[Noun]()
    var values = List[Float64](capacity=count)
    for i in range(count):
        values.append(src.value()[unsafe_offset=i])
    if scalar:
        if count != 1:
            raise Error("prepared scalar phrase requires exactly one scalar value")
        stack.append(Noun(values[0]))
    else:
        stack.append(Noun.from_owned_float64(values^))
    var i = 0
    while i < size:
        var op = Step(program[unsafe_offset=i])
        i += 1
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
        elif op == Step.IDENTITY:
            stack.append(right^)
        elif op == Step.SIGN:
            stack.append(Times.monad(right))
        elif op == Step.TIMES_ONE:
            stack.append(Times.dyad(Noun(1), right))
        elif op == Step.DOUBLE:
            stack.append(Doubled.monad(right))
        elif op == Step.INCREMENT:
            stack.append(GreaterEqual.monad(right))
        elif op == Step.DECREMENT:
            stack.append(LessEqual.monad(right))
        elif op == Step.COUNT:
            stack.append(Tally.monad(right))
        elif op == Step.SUM:
            stack.append(Insert[Plus].monad(right))
        elif op == Step.PRODUCT:
            stack.append(Insert[Times].monad(right))
        elif op == Step.CONSTANT:
            if i + 8 > size:
                raise Error("invalid prepared program: truncated constant")
            var bits = UInt64(0)
            for byte in range(8):
                bits |= UInt64(program[unsafe_offset=i + byte]) << UInt64(byte * 8)
            i += 8
            stack.append(Noun(bitcast[DType.float64](bits)))
        elif op == Step.CHECK_SCALAR:
            if not right.is_scalar():
                raise Error("derivative requires a scalar argument")
            stack.append(Noun(right.as_float()))
        elif op == Step.CIRCLE:
            if i >= size:
                raise Error("invalid prepared program: missing circle selector")
            var selector = Int(program[unsafe_offset=i])
            i += 1
            stack.append(Circle.dyad(Noun(selector), right))
        elif op == Step.SCIENTIFIC_UNARY:
            if i >= size:
                raise Error("invalid prepared program: missing unary operation")
            var unary = Int(program[unsafe_offset=i])
            i += 1
            stack.append(UnaryRegistry.run(unary, right))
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
    if first == Step.SCALAR:
        return evaluate_program(program.unsafe_offset(1), size - 1, src, count, True).as_float()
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
        if mapping == Step.DOUBLE:
            return _reduce[_Double](fold, src, count)
        if mapping == Step.NEGATE:
            return _reduce[Negate](fold, src, count)
        raise Error("invalid prepared map")
    return evaluate_program(program, size, src, count).as_float()


def _map[Inner: ScalarOp, Outer: ScalarOp = Identity](
    src: Pointer[Float64, ImmutAnyOrigin], dst: Pointer[Float64, MutAnyOrigin], count: Int,
):
    comptime width = 4
    var end = count - count % width
    for i in range(0, end, width):
        var chunk = src.unsafe_load[width=width](i)
        comptime for lane in range(width):
            # Preserve the NaN sign of each intermediate, as separate Expr
            # maps do. Otherwise the compiler can fold (-x) * (-x) to x * x.
            chunk[lane] = Outer.apply(_rounded_intermediate(Inner.apply(chunk[lane])))
        dst.unsafe_store[width=width](i, chunk)
    for i in range(end, count):
        dst[unsafe_offset=i] = Outer.apply(_rounded_intermediate(Inner.apply(src[unsafe_offset=i])))


def _map_pair[Inner: ScalarOp](
    outer: Step, src: Pointer[Float64, ImmutAnyOrigin],
    dst: Pointer[Float64, MutAnyOrigin], count: Int,
):
    if outer == Step.IDENTITY:
        _map[Inner](src, dst, count)
    elif outer == Step.SQUARE:
        _map[Inner, Square](src, dst, count)
    elif outer == Step.DOUBLE:
        _map[Inner, _Double](src, dst, count)
    else:
        _map[Inner, Negate](src, dst, count)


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
        if op != Step.SQUARE and op != Step.NEGATE and op != Step.DOUBLE:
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
            elif inner == Step.DOUBLE:
                _map_pair[_Double](outer, source, dst.value(), count)
            else:
                _map_pair[Negate](outer, source, dst.value(), count)
            source = dst.value()
        return
    var result = evaluate_program(program, size, src, count)
    if not result.is_vector() or not result.is_float64() or result.length() != count:
        raise Error("invalid prepared vector result")
    for i in range(count):
        dst.value()[unsafe_offset=i] = result.float_values[i]
