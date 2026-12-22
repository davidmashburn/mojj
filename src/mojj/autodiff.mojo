"""Reverse-mode differentiation of a fixed Float64 array sentence."""

from ._session import Session as Bindings, evaluate
from ._scientific_names import scientific_name
from ._syntax import Kind, Part, WordRole
from .nouns import Noun
from ._noun_storage import _validate_owned
from .numpy_reductions import numpy_sum
from .strings import Expr, _Syntax, _Value, _Verb


comptime _UnaryBackward = def(Noun, Noun) raises thin -> Noun


def _prefix_gradient(var g: Noun, operand: Noun) raises -> Noun:
    # Atomic dyads extend an operand over missing trailing axes.
    while g.rank > operand.rank:
        g = numpy_sum(g, g.rank - 1)
    return g^


def _fill_like(x: Noun, value: Float64) raises -> Noun:
    if x.is_scalar():
        return Noun(value)
    var result = Noun.from_owned_float64(
        List[Float64](length=x.length(), fill=value)
    )
    result.set_shape(x.dims())
    return result^


struct _Node[
    source: StringLiteral, index: Int,
    logsumexp_axis1_backward: Optional[_UnaryBackward],
]:
    comptime ast = _Syntax[Self.source, True].ast
    comptime n = Self.ast.nodes[Self.index]
    comptime op = Self.ast.nodes[
        Self.n.a
    ] if Self.n.kind == Kind.MONAD or Self.n.kind == Kind.DYAD else Self.n
    comptime Y = _Node[Self.source, Self.n.b, Self.logsumexp_axis1_backward]
    comptime Z = _Node[Self.source, Self.n.c, Self.logsumexp_axis1_backward]

    @staticmethod
    def forward(env: Bindings, mut values: List[Noun]) raises:
        comptime n = Self.n
        comptime if n.kind == Kind.NAME:
            comptime name = Self.ast.name_at(n.position)
            values[Self.index] = env.lookup(name)
            if not values[Self.index].is_float64():
                raise Error(
                    "array gradient requires a Float64 binding: " + name
                )
        elif n.kind == Kind.LITERAL:
            values[Self.index] = _Value[Self.source, Self.index, True].value()
        elif n.kind == Kind.MONAD:
            Self.Y.forward(env, values)
            values[Self.index] = _Verb[Self.source, n.a, True].monad(
                values[n.b]
            )
        elif n.kind == Kind.DYAD:
            Self.Y.forward(env, values)
            Self.Z.forward(env, values)
            values[Self.index] = _Verb[Self.source, n.a, True].dyad(
                values[n.b], values[n.c]
            )
        else:
            comptime assert False, "array gradient expects a noun sentence"

    @staticmethod
    def reverse(values: List[Noun], g: Noun, mut gradients: Bindings) raises:
        comptime n = Self.n
        comptime op = Self.op
        comptime if n.kind == Kind.NAME:
            comptime name = Self.ast.name_at(n.position)
            for i in range(len(gradients.names)):
                if gradients.names[i] == name:
                    gradients.values[i] = Expr["plus"].dyad(
                        gradients.values[i], g
                    )
                    return
            gradients.names.append(name)
            gradients.values.append(g.copy())
        elif n.kind == Kind.MONAD:
            comptime if op.role == WordRole.MULTIPLY:
                Self.Y.reverse(values, g, gradients)
            elif op.kind == Kind.MATCH_HALVE:
                Self.Y.reverse(values, Expr["halve"].monad(g), gradients)
            elif op.kind == Kind.SQUARE:
                Self.Y.reverse(
                    values, Expr["times double"].dyad(g, values[n.b]), gradients
                )
            elif op.kind == Kind.SCIENTIFIC_UNARY and scientific_name(
                Self.ast.name_at(op.position)
            ) == "numpy_tanh":
                Self.Y.reverse(
                    values,
                    Expr["times (complement of square)"].dyad(
                        g, values[Self.index]
                    ),
                    gradients,
                )
            elif op.kind == Kind.NUMPY_SUM and op.a == 0:
                Self.Y.reverse(
                    values, _fill_like(values[n.b], g.as_float()), gradients
                )
            elif (
                Self.logsumexp_axis1_backward
                and op.kind == Kind.SCIPY_SPECIAL_LOGSUMEXP
                and _Verb[Self.source, n.a, True].has_axis
                and _Verb[Self.source, n.a, True].axis == 1
            ):
                var input_gradient = Self.logsumexp_axis1_backward.value()(
                    values[n.b], g
                )
                _validate_owned(input_gradient)
                if not input_gradient.is_float64() or not input_gradient.same_shape(
                    values[n.b]
                ):
                    raise Error(
                        "supplied array backward rule must return Float64 with"
                        " the input shape"
                    )
                Self.Y.reverse(values, input_gradient, gradients)
            else:
                comptime assert False, (
                    "no array gradient rule for monad at byte "
                    + String(op.position)
                    + " in "
                    + Self.ast.source
                )
        elif n.kind == Kind.DYAD:
            ref x = values[n.b]
            ref y = values[n.c]
            comptime if op.kind == Kind.MATMUL:
                Self.Y.reverse(
                    values,
                    Expr["matmul"].dyad(g, Expr["transpose"].monad(y)),
                    gradients,
                )
                Self.Z.reverse(
                    values,
                    Expr["matmul"].dyad(Expr["transpose"].monad(x), g),
                    gradients,
                )
            elif (
                op.kind == Kind.RANK
                and Self.ast.nodes[op.a].kind == Kind.PLUS
                and Self.ast.rank_value(op.b, 1) == 1
                and Self.ast.rank_value(op.b, 2) == 1
            ):
                if x.rank != 2 or y.rank != 1 or x.axis_length(1) != y.length():
                    raise Error(
                        "array gradient of plus rank 1 requires a matrix and a"
                        " shared row bias"
                    )
                Self.Y.reverse(values, g, gradients)
                Self.Z.reverse(values, numpy_sum(g, 0), gradients)
            elif op.kind == Kind.PLUS or op.kind == Kind.MINUS:
                Self.Y.reverse(values, _prefix_gradient(g.copy(), x), gradients)
                var right = _prefix_gradient(g.copy(), y)
                comptime if op.kind == Kind.MINUS:
                    right = Expr["minus"].monad(right)
                Self.Z.reverse(values, right, gradients)
            elif op.kind == Kind.TIMES:
                Self.Y.reverse(
                    values,
                    _prefix_gradient(Expr["times"].dyad(g, y), x),
                    gradients,
                )
                Self.Z.reverse(
                    values,
                    _prefix_gradient(Expr["times"].dyad(g, x), y),
                    gradients,
                )
            else:
                comptime assert False, (
                    "no array gradient rule for dyad at byte "
                    + String(op.position)
                    + " in "
                    + Self.ast.source
                )
        # A literal contributes no named input gradient.


struct ArrayGrad[
    source: StringLiteral,
    logsumexp_axis1_backward: Optional[_UnaryBackward] = None,
]:
    """Compile a reverse pass from one noun sentence with named Float64 inputs.
    """

    comptime ast = _Syntax[Self.source, True].ast
    comptime Root = _Node[Self.source, Self.ast.root, Self.logsumexp_axis1_backward]

    @staticmethod
    def _run(env: Bindings, seed: Noun) raises -> Bindings:
        comptime assert Self.ast.error == "", Self.ast.error
        comptime assert (
            Self.ast.part == Part.NOUN
        ), "array gradient expects a noun sentence"
        var values = List[Noun]()
        for _ in range(comptime (len(Self.ast.nodes))):
            values.append(Noun(0))
        Self.Root.forward(env, values)
        if not seed.is_float64() or not seed.same_shape(values[Self.ast.root]):
            raise Error(
                "array gradient seed must be Float64 and match the result shape"
            )
        var gradients = Bindings()
        Self.Root.reverse(values, seed, gradients)
        return gradients^

    @staticmethod
    def value(env: Bindings) raises -> Noun:
        """Evaluate the original sentence with the given input values."""
        return evaluate[Self.source](env)

    @staticmethod
    def gradient(env: Bindings) raises -> Bindings:
        """Differentiate a scalar result with respect to each referenced input.
        """
        return Self._run(env, Noun(1.0))

    @staticmethod
    def pullback(env: Bindings, seed: Noun) raises -> Bindings:
        """Apply the transposed Jacobian to an output-shaped seed."""
        return Self._run(env, seed)
