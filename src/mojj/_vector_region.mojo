"""Compile whole-result Float64 pointwise pipelines and vector differences."""

from ._optimizer import _Syntax
from ._syntax import Kind, MAX_AST_NODES, NumberKind, Syntax
from ._float64 import _rounded_intermediate, _rounded_product
from ._numpy_layout import _validate_float64
from .nouns import Noun
from .numpy_unary import (
    UnaryRegistry, _Registry, _WordCos, _WordExp, _WordExpit, _WordExpm1, _WordLog,
    _WordLog1p, _WordSin, _WordTanh, _WordCbrt, _WordNumpyI0,
)
from .scipy_special import _WordScipyCbrt, _WordScipyI0, _WordScipyLog1p
from .verbs import Divide, Minus, Plus


def _collect(ast: Syntax, index: Int, mut stages: List[Int]) -> Bool:
    # Each expanded stage generates a scalar kernel. A modifier can
    # share both children, doubling that work with just one AST node.
    if len(stages) >= MAX_AST_NODES:
        return False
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
        if op != Kind.PLUS:
            if op not in (
                Kind.NUMPY_ADD, Kind.NUMPY_SUBTRACT, Kind.NUMPY_MULTIPLY, Kind.NUMPY_DIVIDE
            ):
                return False
            if ast.numbers[lit.a].kind != NumberKind.REAL:
                return False
    elif n.kind != Kind.SCIENTIFIC_UNARY:
        return False
    stages.append(index)
    return True


def _stages(ast: Syntax, index: Int) -> List[Int]:
    var stages = List[Int]()
    if not _collect(ast, index, stages):
        return List[Int]()
    return stages^


# Scalar kernels for which repeated evaluation lost to rolling reuse in the
# public phrase trials. Newly registered unary words keep the pull schedule.
comptime _RollingWords = _Registry[
    _WordCos, _WordExp, _WordExpit, _WordExpm1, _WordLog, _WordLog1p, _WordSin, _WordTanh,
    _WordCbrt, _WordScipyCbrt, _WordNumpyI0, _WordScipyI0, _WordScipyLog1p,
]


def _should_roll(ast: Syntax, stages: List[Int]) -> Bool:
    var reused = False
    for index in stages:
        var n = ast.nodes[index]
        if n.kind == Kind.SCIENTIFIC_UNARY and _RollingWords.index(ast.name_at(n.position)) >= 0:
            reused = True
        if reused and (n.kind == Kind.NUMPY_DIFF or n.kind == Kind.FORK):
            return True
    return False


def _difference_count(ast: Syntax, stages: List[Int]) -> Int:
    var count = 0
    for index in stages:
        var kind = ast.nodes[index].kind
        if kind == Kind.NUMPY_DIFF or kind == Kind.FORK:
            count += 1
    return count


struct _VectorRegion[source: StringSlice[ImmStaticOrigin], node: Int, session: Bool]:
    # Passing the tree as a type parameter embeds its storage in linker symbols.
    comptime ast = _Syntax[Self.source, Self.session].lowered
    comptime stages = _stages(Self.ast, Self.node)
    comptime differences = _difference_count(Self.ast, Self.stages)
    # Keep ordinary unary calls on their native map. Bound pull recomputation
    # and rolling state to two differences; deeper compositions split naturally.
    comptime supported = (
        len(Self.stages) > 0 and Self.differences <= 2
        and Self.ast.nodes[Self.node].kind != Kind.SCIENTIFIC_UNARY
    )
    comptime uses_rolling = Self.differences > 0 and _should_roll(Self.ast, Self.stages)

    @staticmethod
    def accepts(y: Noun) -> Bool:
        if not Self.supported or not y.is_float64():
            return False
        if y.is_vector():
            return len(y._dimensions) == 0 and len(y.int_values) == 0 and len(y.bool_values) == 0
        comptime if Self.differences == 0 and len(Self.stages) >= 2:
            # Let the first eager word report its own error on a malformed noun.
            try:
                _validate_float64(y)
                return True
            except:
                pass
        return False

    @staticmethod
    @always_inline
    def point[stage: Int](inner: Float64) raises -> Float64:
        comptime n = Self.ast.nodes[Self.stages[stage]]
        comptime if n.kind == Kind.SCIENTIFIC_UNARY:
            comptime index = UnaryRegistry.index(Self.ast.name_at(n.position))
            # A folded unary composition can change a NaN's sign. For example,
            # glibc cos preserves its argument's NaN sign in cos(abs(x)).
            comptime if stage > 0:
                return UnaryRegistry.words[index].float64_monad(_rounded_intermediate(inner))
            else:
                return UnaryRegistry.words[index].float64_monad(inner)
        else:
            comptime left = n.kind == Kind.BIND_LEFT
            comptime literal = Self.ast.nodes[n.a if left else n.b]
            comptime number = Self.ast.numbers[literal.a]
            comptime value = number.real if number.kind == NumberKind.REAL else Float64(number.integer)
            comptime op = Self.ast.nodes[n.b if left else n.a].kind
            # An identity folded to its input (or a sign flip) can preserve
            # an sNaN that the actual eager arithmetic would have quieted.
            comptime identity = (
                (op in (Kind.PLUS, Kind.NUMPY_ADD, Kind.NUMPY_SUBTRACT) and value == 0.0)
                or (op in (Kind.NUMPY_MULTIPLY, Kind.NUMPY_DIVIDE) and abs(value) == 1.0)
            )
            var operand = _rounded_intermediate(value) if identity else value
            var x = operand if left else inner
            var y = inner if left else operand
            comptime if op == Kind.NUMPY_MULTIPLY:
                return _rounded_product(x, y)
            else:
                comptime Op = (
                    Minus if op == Kind.NUMPY_SUBTRACT else
                    Divide if op == Kind.NUMPY_DIVIDE else Plus
                )
                return Op.float64_dyad(x, y)

    @staticmethod
    @always_inline
    def map_atom(var value: Float64) raises -> Float64:
        comptime for stage in range(len(Self.stages)):
            value = Self.point[stage](value)
        return value

    @staticmethod
    @always_inline
    def element[count: Int](values: List[Float64], i: Int) raises -> Float64:
        comptime if count == 0:
            return values[i]
        else:
            comptime n = Self.ast.nodes[Self.stages[count - 1]]
            comptime if n.kind == Kind.NUMPY_DIFF or n.kind == Kind.FORK:
                return Self.element[count - 1](values, i + 1) - Self.element[count - 1](values, i)
            else:
                return Self.point[count - 1](Self.element[count - 1](values, i))

    @staticmethod
    @always_inline
    def push[stage: Int, slot: Int](
        value: Float64, i: Int, mut previous: SIMD[DType.float64, 2],
    ) raises -> Float64:
        # Each difference remembers its previous input. On its first input it
        # only initializes that slot; later stages have no value to consume yet.
        comptime if stage == len(Self.stages):
            return value
        else:
            comptime n = Self.ast.nodes[Self.stages[stage]]
            comptime if n.kind == Kind.NUMPY_DIFF or n.kind == Kind.FORK:
                var before = previous[slot]
                previous[slot] = value
                if i == slot:
                    return 0.0
                return Self.push[stage + 1, slot + 1](value - before, i, previous)
            else:
                return Self.push[stage + 1, slot](Self.point[stage](value), i, previous)

    @staticmethod
    def rolling(y: Noun) raises -> Noun:
        var size = max(0, len(y.float_values) - Self.differences)
        var result = List[Float64](length=size, fill=0.0)
        if size:
            var previous = SIMD[DType.float64, 2](0.0)
            for i in range(len(y.float_values)):
                var value = Self.push[0, 0](y.float_values[i], i, previous)
                if i >= Self.differences:
                    result[i - Self.differences] = value
        return Noun.from_owned_float64(result^)

    @staticmethod
    def pull(y: Noun) raises -> Noun:
        comptime if Self.differences == 0:
            if y.is_scalar():
                return Noun(Self.map_atom(y.float_value))
        var length = max(0, len(y.float_values) - Self.differences)
        var result = List[Float64](length=length, fill=0.0)
        comptime if Self.differences == 0:
            # Both buffers span exactly length atoms. Each stage maps one atom.
            var source = y.float_values.unsafe_ptr()
            var target = result.unsafe_ptr()
            for i in range(length):
                target[unsafe_offset=i] = Self.map_atom(source[unsafe_offset=i])
        else:
            for i in range(length):
                result[i] = Self.element[len(Self.stages)](y.float_values, i)
        var out = Noun.from_owned_float64(result^)
        comptime if Self.differences == 0:
            if y.rank > 1:
                out.set_shape(y._dimensions)
        return out^

    @staticmethod
    def run(y: Noun) raises -> Noun:
        comptime if Self.uses_rolling:
            return Self.rolling(y)
        else:
            return Self.pull(y)
