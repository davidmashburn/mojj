"""Explicit, bounded Int64 polynomial extraction trial; no evaluation rewrites.

Import CheckedPolynomial from this module. Coefficients are ascending powers,
nonempty, and canonical (zero is [0]). Limits apply to intermediate expansion,
so extraction can reject an intermediate that later cancellation would remove.
"""

from ._float64 import _rounded_product
from ._syntax import Kind, NumberKind, Part, Syntax, WordRole, parse
from ._verb_base import _checked_add, _checked_mul, _checked_sub
from .nouns import Noun
from .strings import Expr

comptime MAX_DEGREE = 64
comptime MAX_COEFFICIENT_BUDGET = 65536
comptime DEFAULT_DEGREE = 32
comptime DEFAULT_COEFFICIENT_BUDGET = 4096


def _location(ast: Syntax, position: Int) -> String:
    var token = ast.name_at(position)
    if token == "" and ast.byte(position) >= 0:
        token = String(chr(ast.byte(position)))
    return "polynomial at byte " + String(position) + " ('" + token + "'): "


def _trim(mut coefficients: List[Int]):
    while len(coefficients) > 1 and coefficients[len(coefficients) - 1] == 0:
        _ = coefficients.pop()


struct _Expansion:
    var ast: Syntax
    var variable: String
    var max_degree: Int
    var remaining: Int

    def __init__(out self, var ast: Syntax, variable: String, degree: Int, budget: Int):
        self.ast = ast^
        self.variable = variable
        self.max_degree = degree
        self.remaining = budget

    def reserve(mut self, count: Int, position: Int) raises:
        # Bound both each allocation and total coefficient slots constructed,
        # including copies, before allocating. AST size/depth are parser-bounded.
        if count > self.max_degree + 1:
            raise Error(_location(self.ast, position) + "degree limit exceeded")
        if count > self.remaining:
            raise Error(_location(self.ast, position) + "coefficient allocation budget exceeded")
        self.remaining -= count

    def constant(mut self, value: Int, position: Int) raises -> List[Int]:
        self.reserve(1, position)
        return List[Int]([value])

    def identity(mut self, position: Int) raises -> List[Int]:
        self.reserve(2, position)
        return List[Int]([0, 1])

    def unsupported(self, index: Int) raises:
        raise Error(_location(self.ast, self.ast.nodes[index].position) + "unsupported scalar word or role")

    def noun(mut self, index: Int, allow_variable: Bool = True) raises -> List[Int]:
        var node = self.ast.nodes[index]
        if node.kind == Kind.NAME:
            # Derived-verb noun operands follow ordinary Mojj's literal-only
            # rule. Their free names are not the verb's implicit input.
            if not allow_variable:
                raise Error(_location(self.ast, node.position) + "free name in a verb operand; requires an integer constant")
            if self.ast.name_at(node.position) != self.variable:
                raise Error(_location(self.ast, node.position) + "additional variable; expected '" + self.variable + "'")
            return self.identity(node.position)
        if node.kind == Kind.LITERAL:
            if node.b != 1:
                raise Error(_location(self.ast, node.position) + "requires a scalar integer constant")
            var number = self.ast.numbers[node.a]
            if number.kind == NumberKind.REAL:
                raise Error(_location(self.ast, node.position) + "requires an integer constant")
            return self.constant(number.integer, node.position)
        if node.kind == Kind.MONAD:
            var argument = self.noun(node.b, allow_variable)
            return self.monad(node.a, argument)
        if node.kind == Kind.DYAD:
            var left = self.noun(node.b, allow_variable)
            var right = self.noun(node.c, allow_variable)
            return self.binary(node.a, left, right)
        self.unsupported(index)
        return List[Int]()

    def binary(mut self, index: Int, left: List[Int], right: List[Int]) raises -> List[Int]:
        var node = self.ast.nodes[index]
        var context = _location(self.ast, node.position)
        if node.kind == Kind.PLUS or node.kind == Kind.MINUS:
            var count = max(len(left), len(right))
            self.reserve(count, node.position)
            var result = List[Int](length=count, fill=0)
            for degree in range(count):
                var a = left[degree] if degree < len(left) else 0
                var b = right[degree] if degree < len(right) else 0
                if node.kind == Kind.PLUS:
                    result[degree] = _checked_add(a, b, context + "coefficient addition")
                else:
                    result[degree] = _checked_sub(a, b, context + "coefficient subtraction")
            _trim(result)
            return result^
        if node.kind == Kind.TIMES:
            return self.multiply(left, right, node.position)
        self.unsupported(index)
        return List[Int]()

    def multiply(mut self, left: List[Int], right: List[Int], position: Int) raises -> List[Int]:
        if (len(left) == 1 and left[0] == 0) or (len(right) == 1 and right[0] == 0):
            return self.constant(0, position)
        # Canonical inputs make the output degree known before convolution.
        var count = len(left) + len(right) - 1
        self.reserve(count, position)
        var context = _location(self.ast, position)
        var result = List[Int](length=count, fill=0)
        for a in range(len(left)):
            for b in range(len(right)):
                var product = _checked_mul(left[a], right[b], context + "coefficient multiplication")
                result[a + b] = _checked_add(result[a + b], product, context + "convolution accumulation")
        _trim(result)
        return result^

    def monad(mut self, index: Int, argument: List[Int]) raises -> List[Int]:
        var node = self.ast.nodes[index]
        var kind = node.kind
        if kind == Kind.RIGHT or kind == Kind.LEFT or kind == Kind.PLUS or node.role == WordRole.MULTIPLY:
            self.reserve(len(argument), node.position)
            return argument.copy()
        if kind == Kind.LITERAL or kind == Kind.CONSTANT:
            return self.noun(node.a if kind == Kind.CONSTANT else index, False)
        if kind == Kind.MINUS:
            var zero = self.constant(0, node.position)
            return self.binary(index, zero, argument)
        if kind == Kind.SQUARE:
            return self.multiply(argument, argument, node.position)
        if kind == Kind.COMPOSE or kind == Kind.ATOP or kind == Kind.BOND_VERBS:
            var inner = self.monad(node.b, argument)
            return self.monad(node.a, inner)
        if kind == Kind.FORK:
            var left = self.monad(node.a, argument)
            var right = self.monad(node.c, argument)
            return self.binary(node.b, left, right)
        if kind == Kind.HOOK:
            var right = self.monad(node.b, argument)
            return self.binary(node.a, argument, right)
        if kind == Kind.REFLEX:
            return self.binary(node.a, argument, argument)
        if kind == Kind.BIND_LEFT:
            var left = self.noun(node.a, False)
            return self.binary(node.b, left, argument)
        if kind == Kind.BIND_RIGHT:
            var right = self.noun(node.b, False)
            return self.binary(node.a, argument, right)
        self.unsupported(index)
        return List[Int]()


struct CheckedPolynomial:
    """A reusable checked coefficient vector extracted explicitly from a phrase.

    No automatic rewriting, additional syntax, session lookup, or Float64
    coefficients. Int is Int64 on the supported platforms. Float64 Horner uses
    separately rounded multiply/add; integer Horner checks every intermediate.
    """

    var _coefficients: List[Int]
    var _source: String
    var _position: Int

    def __init__(out self, source: String, variable: String = "x", max_degree: Int = DEFAULT_DEGREE, coefficient_budget: Int = DEFAULT_COEFFICIENT_BUDGET) raises:
        if max_degree < 0 or max_degree > MAX_DEGREE:
            raise Error("polynomial max_degree must be between 0 and " + String(MAX_DEGREE))
        if coefficient_budget < 1 or coefficient_budget > MAX_COEFFICIENT_BUDGET:
            raise Error("polynomial coefficient_budget must be between 1 and " + String(MAX_COEFFICIENT_BUDGET))
        var ast = parse(source, True)
        if ast.error != "":
            raise Error(ast.error)
        if ast.part == Part.VERB:
            ast.check_argument(ast.nodes[ast.root].bad_monad)
            if ast.error != "":
                raise Error(ast.error)
        var variable_ast = parse(variable, True)
        if variable_ast.error != "" or variable_ast.nodes[variable_ast.root].kind != Kind.NAME:
            raise Error("polynomial variable must be an unreserved scalar name")
        var root = ast.root
        var part = ast.part
        self._source = source
        self._position = ast.nodes[root].position
        var expansion = _Expansion(ast^, variable, max_degree, coefficient_budget)
        if part == Part.VERB and expansion.ast.nodes[root].kind == Kind.CONSTANT:
            self._coefficients = expansion.noun(expansion.ast.nodes[root].a, False)
        elif part == Part.VERB:
            var argument = expansion.identity(self._position)
            self._coefficients = expansion.monad(root, argument)
        else:
            self._coefficients = expansion.noun(root)

    def coefficients(self) -> List[Int]:
        """Return an independent copy, preserving this object's invariant."""
        return self._coefficients.copy()

    def source(self) -> String:
        return self._source

    def __init__(out self, *, var _canonical: List[Int], source: String, position: Int) raises:
        # Internal result construction still enforces the vector invariant.
        if len(_canonical) == 0 or len(_canonical) > MAX_DEGREE + 1:
            raise Error("polynomial coefficient vector must have 1..65 entries")
        _trim(_canonical)
        self._coefficients = _canonical^
        self._source = source
        self._position = position

    def derivative(self) raises -> Self:
        var coefficients: List[Int]
        if len(self._coefficients) == 1:
            coefficients = List[Int]([0])
        else:
            # Read aloud: drop the constant, multiply by the remaining degrees.
            # Existing integer array multiplication checks coefficient overflow.
            try:
                var derived = Expr["behead times (behead of iota of tally)"].monad(Noun(self._coefficients))
                coefficients = derived.as_ints()
            except error:
                raise Error("polynomial derivative at byte " + String(self._position) + ": " + String(error))
        return Self(_canonical=coefficients^, source=self._source, position=self._position)

    def evaluate_int(self, x: Int) raises -> Int:
        var value = self._coefficients[len(self._coefficients) - 1]
        for degree in range(len(self._coefficients) - 2, -1, -1):
            value = _checked_add(_checked_mul(value, x, "polynomial integer Horner"), self._coefficients[degree], "polynomial integer Horner")
        return value

    def evaluate(self, x: Float64) -> Float64:
        var value = Float64(self._coefficients[len(self._coefficients) - 1])
        for degree in range(len(self._coefficients) - 2, -1, -1):
            value = _rounded_product(value, x) + Float64(self._coefficients[degree])
        return value
