"""Point-free symbolic calculus over real coordinates, isolated from ordinary Expr."""
from ._syntax import Syntax, Kind, Part, Term, WordRole, NumberKind
from ._transforms import (
    _bounded, _taylor, _difference, _prefix, _limit, _BOTH, _LEFT, _RIGHT, _MAX_ORDER,
)
from ._formula import Formula, _Value, _Op, _MAX_DIM, _ZERO, _ONE, _MAX_DEPTH


comptime _DERIVATIVE = "derivative"
comptime _PARTIAL = "partial"
comptime _INTEGRAL = "integral"
comptime _GRADIENT = "gradient"
comptime _HESSIAN = "hessian"
comptime _JACOBIAN = "jacobian"
comptime _DIVERGENCE = "divergence"
comptime _CURL = "curl"
comptime _COLLECT = "collect"
comptime _MAX_CALLS = 4096


comptime _INTEGRATE = "integrate"
comptime _TAYLOR = "taylor"
comptime _DIFFERENCE = "difference"
comptime _ANTIDIFFERENCE = "antidifference"
comptime _SUMMATION = "summation"
comptime _LIMIT = "limit"
comptime _RECIPROCAL = "reciprocal"


def _extended(word: String) -> Bool:
    return (
        word == _INTEGRATE or word == _TAYLOR or word == _DIFFERENCE
        or word == _ANTIDIFFERENCE or word == _SUMMATION or word == _LIMIT
    )


struct _Options(Copyable):
    var position: Int
    var axis: Int
    var order: Int
    var side: Int
    var values: List[Float64]

    def __init__(out self, position: Int):
        self.position = position
        self.axis = -1
        self.order = 0
        self.side = _BOTH
        self.values = []


def _take(s: Syntax, mut i: Int, word: String) -> Bool:
    if i < len(s.tokens) and s.nodes[s.tokens[i].node].kind == Kind.NAME and (
        s.name_at(s.tokens[i].position) == word
    ):
        i += 1
        return True
    return False


def _noun(s: Syntax, mut i: Int) raises -> Int:
    if i == len(s.tokens) or s.nodes[s.tokens[i].node].kind != Kind.LITERAL:
        raise Error("expected numeric modifier argument")
    i += 1
    return s.tokens[i-1].node


def _options(s: Syntax, word: String, position: Int, mut i: Int) raises -> _Options:
    var options = _Options(position)
    if word == _INTEGRATE and _take(s, i, "axis"):
        options.axis = _index(s, _noun(s, i))
        if not _take(s, i, "from"):
            raise Error("expected from after integration axis")
        options.values.append(_literal(s, _noun(s, i)))
        if not _take(s, i, "to"):
            raise Error("expected to after lower bound")
        options.values.append(_literal(s, _noun(s, i)))
    elif word == _INTEGRATE or word == _SUMMATION:
        if word == _SUMMATION and (
            i == len(s.tokens) or s.nodes[s.tokens[i].node].kind != Kind.LITERAL
        ):
            return options^
        var pair = s.nodes[_noun(s, i)]
        if pair.b != 2:
            raise Error("expected two bounds")
        for j in range(pair.a, pair.a + pair.b):
            if word == _SUMMATION and s.numbers[j].kind == NumberKind.REAL:
                raise Error("summation needs integer bounds")
            options.values.append(_numeric(s, j))
        if word == _SUMMATION and options.values[0] > options.values[1]:
            raise Error("summation requires ordered bounds")
    elif word == _TAYLOR:
        options.order = _index(s, _noun(s, i))
        if options.order > _MAX_ORDER:
            raise Error("Taylor degree exceeds 12")
        if _take(s, i, "around"):
            var center = s.nodes[_noun(s, i)]
            for j in range(center.a, center.a + center.b):
                options.values.append(_numeric(s, j))
    elif word == _LIMIT:
        options.values.append(_literal(s, _noun(s, i)))
        if _take(s, i, "fromLeft"):
            options.side = _LEFT
        elif _take(s, i, "fromRight"):
            options.side = _RIGHT
    return options^


def _modifier(word: String) -> Bool:
    return (
        word == _DERIVATIVE or word == _PARTIAL or word == _INTEGRAL
        or word == _GRADIENT or word == _HESSIAN or word == _JACOBIAN
        or word == _DIVERGENCE or word == _CURL or _extended(word)
    )


def _literal(s: Syntax, index: Int) raises -> Float64:
    var n = s.nodes[index]
    if n.kind != Kind.LITERAL or n.b != 1:
        raise Error("expected a scalar literal")
    return _numeric(s, n.a)


def _numeric(s: Syntax, index: Int) raises -> Float64:
    var value = s.numbers[index]
    if value.kind != NumberKind.REAL and (
        value.integer > 9007199254740991 or value.integer < -9007199254740991
    ):
        raise Error("integer outside the supported exact Float64 range")
    return value.real


def _index(s: Syntax, index: Int) raises -> Int:
    _ = _literal(s, index)
    var n = s.numbers[s.nodes[index].a]
    if n.kind == NumberKind.REAL or n.integer < 0:
        raise Error("expected a nonnegative integer coordinate")
    return n.integer


def _slots(dim: Int) -> List[Int]:
    var args = List[Int]()
    for i in range(dim):
        args.append(i)
    return args^


@fieldwise_init
struct _Definition:
    var name: String
    var arity: Int
    var syntax: Syntax
    var options: List[_Options]


struct _Program:
    var entries: List[_Definition]

    def __init__(out self):
        self.entries = []

    def lookup(self, name: String) -> Int:
        for i in range(len(self.entries)):
            if self.entries[i].name == name:
                return i
        return -1

    def check_name(self, name: String) raises:
        var probe = Syntax(name)
        probe.tokenize(True)
        if (
            probe.error or len(probe.tokens) != 2 or probe.name_at(0) != name
            or probe.nodes[probe.tokens[1].node].kind != Kind.NAME
            or name == "symbolic" or name == "is" or name == _COLLECT or _modifier(name)
            or name == _RECIPROCAL or name == "C" or (probe.byte(0) == 67 and 48 <= probe.byte(1) <= 57)
        ):
            raise Error("invalid or reserved calculus name: " + name)
        if self.lookup(name) >= 0:
            raise Error("duplicate calculus definition: " + name)

    def parse_verb(self, source: String, mut options: List[_Options]) raises -> Syntax:
        var s = Syntax(source)
        # Use the native lexer and train reductions. Only declared names become
        # verbs. Never reinterpret a misspelled word as an unknown function.
        s.tokenize(True)
        if s.error:
            raise Error(s.error)
        var tokens = List[Term]()
        var i = 0
        while i < len(s.tokens):
            var t = s.tokens[i]
            i += 1
            if t.kind == Kind.DERIVATIVE or s.nodes[t.node].kind == Kind.NAME:
                var word = s.name_at(t.position)
                if word == _COLLECT:
                    t = Term(Part.CONJUNCTION, t.position, kind=Kind.COLLECT)
                elif _modifier(word):
                    t = Term(Part.ADVERB, t.position, kind=Kind.FORMAL)
                    if _extended(word):
                        options.append(_options(s, word, t.position, i))
                    elif word == _PARTIAL or word == _INTEGRAL:
                        if i < len(s.tokens) and s.tokens[i].part == Part.NOUN and (
                            s.nodes[s.tokens[i].node].kind == Kind.LITERAL
                        ):
                            t.node = s.tokens[i].node
                            _ = _index(s, t.node)
                            i += 1
                        elif word == _PARTIAL:
                            raise Error("partial requires a coordinate")
                elif word == _RECIPROCAL or self.lookup(word) >= 0:
                    t.part = Part.VERB
                else:
                    raise Error("undeclared calculus verb: " + word)
            tokens.append(t)
        s.tokens = tokens^
        s.finish()
        if s.error:
            raise Error(s.error)
        if s.part != Part.VERB:
            raise Error("expected a point-free verb, use --at for coordinates")
        return s^

    def read(mut self, source: String) raises:
        if source.byte_length() > 16384:
            raise Error("calculus program exceeds 16384 bytes")
        var queried = False
        for line in source.splitlines():
            var fields = line.split()
            if not fields:
                continue
            if queried:
                raise Error("expected one final calculus query")
            if line.byte_length() > 512:
                raise Error("calculus line exceeds 512 ASCII bytes")
            for byte in line.as_bytes():
                if byte > 127 or (byte < 32 and byte != 9):
                    raise Error("expected printable ASCII syntax")
            if len(self.entries) >= 64:
                raise Error("calculus definition limit exceeded")
            var options = List[_Options]()
            if fields[0] == "symbolic":
                if len(fields) != 2 and len(fields) != 3:
                    raise Error("expected symbolic NAME [ARITY]")
                var name = String(fields[1])
                self.check_name(name)
                var arity = Int(fields[2]) if len(fields) == 3 else 1
                if arity < 1 or arity > _MAX_DIM:
                    raise Error("symbolic arity must be between 1 and 16")
                self.entries.append(_Definition(name^, arity, Syntax(""), []))
            elif len(fields) >= 2 and fields[1] == "is":
                var name = String(fields[0])
                self.check_name(name)
                var words = List[String]()
                for i in range(2, len(fields)):
                    words.append(String(fields[i]))
                var body = self.parse_verb(" ".join(words), options)
                self.entries.append(_Definition(name^, 0, body^, options^))
            else:
                var body = self.parse_verb(String(line), options)
                self.entries.append(_Definition("", 0, body^, options^))
                queried = True
        if not queried:
            raise Error("missing calculus query")

    def local_limit(self, mut f: Formula, entry: Int, index: Int,
                    options: _Options, depth: Int) raises -> Int:
        # Keep a variable denominator local to this query. No division node
        # is created at a possible hole, even when the quotient has a name.
        if depth > _MAX_DEPTH:
            raise Error("calculus expansion limit exceeded")
        ref s = self.entries[entry].syntax
        var n = s.nodes[index]
        var a = _ONE
        var b = _ONE
        if n.kind == Kind.NAME:
            var name = s.name_at(n.position)
            if name == _RECIPROCAL:
                b = 0
            else:
                var j = self.lookup(name)
                if j >= 0 and not self.entries[j].arity:
                    return self.local_limit(f, j, self.entries[j].syntax.root, options, depth + 1)
                a = self.apply(f, entry, index, [0], depth + 1).single()
        elif n.kind == Kind.FORK and s.nodes[n.b].kind == Kind.DIVIDE:
            a = self.apply(f, entry, n.a, [0], depth + 1).single()
            b = self.apply(f, entry, n.c, [0], depth + 1).single()
        else:
            a = self.apply(f, entry, index, [0], depth + 1).single()
        return _limit(f, a, b, options.values[0], options.side)

    def extended(self, mut f: Formula, entry: Int, operand: Int, word: String,
                 options: _Options, args: List[Int], depth: Int, key: String,
                 terminal: Bool) raises -> Int:
        var dim = len(args)
        var axis = options.axis
        if axis >= 0:
            if dim == _MAX_DIM or axis > dim:
                raise Error("integration axis outside input dimension")
            var integrand = self.apply(f, entry, operand, _slots(dim + 1), depth + 1).single()
            var bounded = _bounded(f, integrand, axis, options.values)
            var mapping = args.copy()
            mapping.insert(axis, _ZERO)
            return f._replace(bounded, mapping)
        if word != _TAYLOR and dim != 1:
            raise Error(word + " requires one coordinate")
        if word == _LIMIT:
            var limit = self.local_limit(f, entry, operand, options, depth + 1)
            if f._outcome and not terminal:
                raise Error("only finite limits can be composed")
            return limit
        var slots = _slots(dim)
        var root = self.apply(f, entry, operand, slots, depth + 1).single()
        var result: Int
        if word == _TAYLOR:
            result = _taylor(f, root, dim, options.order, options.values)
        elif word == _INTEGRATE:
            result = _bounded(f, root, 0, options.values)
        elif word == _DIFFERENCE:
            result = _difference(f, root)
        else:
            result = _prefix(f, root, options.values)
            if word == _ANTIDIFFERENCE:
                result = f._family(result, 0, 1, key)
        return result if args == slots else f._replace(result, args)

    def apply(self, mut f: Formula, entry: Int, index: Int, args: List[Int],
              depth: Int = 0, terminal: Bool = False) raises -> _Value:
        f._calls += 1
        if depth > _MAX_DEPTH or f._calls > _MAX_CALLS:
            raise Error("calculus expansion limit exceeded")
        ref s = self.entries[entry].syntax
        var n = s.nodes[index]
        var k = n.kind
        var dim = len(args)
        var word = s.name_at(n.position)
        if k == Kind.NAME:
            if word == _RECIPROCAL:
                raise Error("reciprocal requires a limit query")
            var j = self.lookup(word)
            if j < 0:
                raise Error("undeclared calculus verb: " + word)
            ref d = self.entries[j]
            if d.arity:
                if dim != d.arity:
                    raise Error(word + " expects " + String(d.arity) + " coordinates")
                return _Value.scalar(f._emit(_Op.CALL, args.copy(), word))
            return self.apply(f, j, d.syntax.root, args, depth + 1, terminal)
        if k == Kind.FORMAL:
            var key = String(entry) + "/" + String(index) + "/" + String(dim)
            if _extended(word):
                for options in self.entries[entry].options:
                    if options.position == n.position:
                        return _Value.scalar(self.extended(
                            f, entry, n.a, word, options, args, depth, key, terminal
                        ))
                raise Error("missing calculus modifier options")
            # Derive in the operand's own coordinates *before* substitution.
            # (square derivative) of sin and (square of sin) derivative differ.
            var slots = _slots(dim)
            var value = self.apply(f, entry, n.a, slots, depth + 1)
            var axis = _index(s, n.b) if n.b else -1
            var result = _transform(f, word, value, dim, axis, key)
            if args != slots:
                var memo = List[Int](length=len(f._nodes), fill=-1)
                for i in range(len(result.items)):
                    result.items[i] = f._substitute(result.items[i], args, memo)
            return result^
        if k == Kind.COLLECT:
            var l = self.apply(f, entry, n.a, args, depth + 1)
            var r = self.apply(f, entry, n.b, args, depth + 1)
            return _join(
                l^, r^, s.nodes[n.a].kind == Kind.COLLECT, s.nodes[n.b].kind == Kind.COLLECT
            )
        if k == Kind.COMPOSE or k == Kind.ATOP:
            # Recognize the existing point-free spelling for a prefix sum.
            if dim == 1 and k == Kind.COMPOSE:
                var outer = s.nodes[n.a]
                var inner_node = s.nodes[n.b]
                var reduction = n.a
                var element = -1
                if outer.kind == Kind.COMPOSE and inner_node.kind == Kind.IOTA:
                    reduction = outer.a
                    element = outer.b
                elif inner_node.kind == Kind.COMPOSE and s.nodes[inner_node.b].kind == Kind.IOTA:
                    element = inner_node.a
                if (
                    element >= 0 and s.nodes[reduction].kind == Kind.INSERT
                    and s.nodes[s.nodes[reduction].a].kind == Kind.PLUS
                ):
                    var summand = self.apply(f, entry, element, [0], depth + 1).single()
                    var prefix = _prefix(f, summand, [])
                    return _Value.scalar(f._replace(prefix, args))
            var inner = self.apply(f, entry, n.b, args, depth + 1)
            if k == Kind.ATOP and inner.shape:
                raise Error("use of for vector composition")
            if len(inner.shape) > 1:
                raise Error("composition needs a scalar or coordinate vector")
            return self.apply(f, entry, n.a, inner.items, depth + 1)
        if k == Kind.FORK:
            var a = self.apply(f, entry, n.a, args, depth + 1).single()
            var b = self.apply(f, entry, n.c, args, depth + 1).single()
            return self.apply(f, entry, n.b, [a, b], depth + 1)
        if k == Kind.HOOK and dim <= 2:
            var b = self.apply(f, entry, n.b, [args[dim-1]], depth + 1).single()
            return self.apply(f, entry, n.a, [args[0], b], depth + 1)
        if k == Kind.REFLEX and dim <= 2:
            return self.apply(f, entry, n.a, [args[dim-1], args[0]], depth + 1)
        if k == Kind.CONSTANT:
            return _Value.scalar(f._constant(_literal(s, n.a)))
        if k == Kind.BIND_LEFT and s.nodes[n.b].kind == Kind.GATHER:
            var axis = _index(s, n.a)
            if axis >= dim:
                raise Error("gather coordinate outside input")
            return _Value.scalar(args[axis])
        if dim == 1:
            if k == Kind.BIND_LEFT and s.nodes[n.b].kind == Kind.CIRCLE:
                var selector = _index(s, n.a)
                if selector == 1 or selector == 2:
                    return _Value.scalar(f._emit(_Op.SIN if selector == 1 else _Op.COS, args.copy()))
            if k == Kind.BIND_LEFT:
                var a = f._constant(_literal(s, n.a))
                return self.apply(f, entry, n.b, [a, args[0]], depth + 1)
            if k == Kind.BIND_RIGHT:
                var b = f._constant(_literal(s, n.b))
                return self.apply(f, entry, n.a, [args[0], b], depth + 1)
        if (dim == 1 and n.bad_monad) or (dim == 2 and n.bad_dyad):
            raise Error("wrong number of arguments for " + word)
        if dim <= 2 and (k == Kind.LEFT or k == Kind.RIGHT):
            return _Value.scalar(args[0] if k == Kind.LEFT else args[dim-1])
        if dim == 1:
            var x = args[0]
            if k == Kind.PLUS or (k == Kind.TIMES and n.role == WordRole.MULTIPLY):
                return _Value.scalar(x)
            if k == Kind.MINUS:
                return _Value.scalar(f._binary(_Op.SUB, _ZERO, x))
            if k == Kind.DOUBLE:
                return _Value.scalar(f._binary(_Op.ADD, x, x))
            if k == Kind.SQUARE:
                return _Value.scalar(f._binary(_Op.MUL, x, x))
            if k == Kind.MATCH_HALVE:
                var two = f._constant(2.0)
                return _Value.scalar(f._binary(_Op.DIV, x, two))
            if k == Kind.GREATER_EQUAL or k == Kind.LESS_EQUAL:
                var op = _Op.ADD if k == Kind.GREATER_EQUAL else _Op.SUB
                return _Value.scalar(f._binary(op, x, _ONE))
        elif dim == 2:
            if k == Kind.PLUS:
                return _Value.scalar(f._binary(_Op.ADD, args[0], args[1]))
            if k == Kind.MINUS:
                return _Value.scalar(f._binary(_Op.SUB, args[0], args[1]))
            if k == Kind.TIMES:
                return _Value.scalar(f._binary(_Op.MUL, args[0], args[1]))
            if k == Kind.DIVIDE:
                return _Value.scalar(f._binary(_Op.DIV, args[0], args[1]))
        raise Error("unsupported calculus verb at byte " + String(n.position) + " in " + s.source)


def _join(var l: _Value, var r: _Value, extend_left: Bool, extend_right: Bool) raises -> _Value:
    # Only adjacent collect nodes share an axis. A named or derived vector
    # supplies a complete row, even if its definition also uses collect.
    var shape = l.shape.copy()
    var count = 1
    if extend_left:
        count = shape.pop(0)
    var other = 1
    if extend_right:
        other = r.shape.pop(0)
    if shape != r.shape:
        raise Error("collect requires equal component shapes")
    if len(shape) > 1 or count + other > _MAX_DIM:
        raise Error("collect supports up to 16 scalar or vector components")
    var result_shape: List[Int] = [count + other]
    result_shape.extend(shape^)
    l.items.extend(r.items.copy())
    l.shape = result_shape^
    return l^


def _transform(mut f: Formula, word: String, value: _Value, dim: Int,
               var axis: Int, key: String) raises -> _Value:
    var cells = List[Int]()
    if word == _DERIVATIVE or word == _PARTIAL or word == _INTEGRAL:
        if axis < 0:
            if dim != 1:
                raise Error("specify a coordinate for a multivariate partial or integral")
            axis = 0
        if axis >= dim:
            raise Error("coordinate outside input dimension")
        if word == _INTEGRAL:
            return _Value.scalar(f._integral(value.single(), axis, dim, key))
        for i in value.items:
            cells.append(f._partial(i, axis))
        return _Value(cells^, value.shape.copy())
    if word == _GRADIENT or word == _HESSIAN:
        var root = value.single()
        for i in range(dim):
            var d = f._partial(root, i)
            if word == _GRADIENT:
                cells.append(d)
            else:
                for j in range(dim):
                    cells.append(f._partial(d, j))
        if word == _GRADIENT:
            return _Value(cells^, [dim])
        return _Value(cells^, [dim, dim])
    if len(value.shape) != 1:
        raise Error(word + " requires a vector result")
    if word == _JACOBIAN:
        for i in value.items:
            for j in range(dim):
                cells.append(f._partial(i, j))
        return _Value(cells^, [len(value.items), dim])
    if len(value.items) != dim:
        raise Error(word + " requires one component per coordinate")
    if word == _DIVERGENCE:
        var total = _ZERO
        for i in range(dim):
            var d = f._partial(value.items[i], i)
            total = f._binary(_Op.ADD, total, d)
        return _Value.scalar(total)
    if word == _CURL and dim == 3:
        for i in range(3):
            var j = (i + 1) % 3
            var k = (i + 2) % 3
            var a = f._partial(value.items[k], j)
            var b = f._partial(value.items[j], k)
            cells.append(f._binary(_Op.SUB, a, b))
        return _Value(cells^, [3])
    raise Error("curl requires three coordinates")


def calculus(source: String, dim: Int = 1) raises -> Formula:
    """Compile definitions and a final verb to a reusable real formula."""
    var f = Formula(dim)
    var p = _Program()
    p.read(source)
    var query = len(p.entries) - 1
    f._result = p.apply(f, query, p.entries[query].syntax.root, _slots(dim), terminal=True)
    return f^
