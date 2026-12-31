"""Point-free symbolic calculus over real coordinates, isolated from ordinary Expr."""
from ._syntax import Syntax, Kind, Part, Term, WordRole, NumberKind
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


def _modifier(word: String) -> Bool:
    return (
        word == _DERIVATIVE or word == _PARTIAL or word == _INTEGRAL
        or word == _GRADIENT or word == _HESSIAN or word == _JACOBIAN
        or word == _DIVERGENCE or word == _CURL
    )


def _literal(s: Syntax, index: Int) raises -> Float64:
    var n = s.nodes[index]
    if n.kind != Kind.LITERAL or n.b != 1:
        raise Error("expected a scalar literal")
    var value = s.numbers[n.a]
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
            or name == "C" or (probe.byte(0) == 67 and 48 <= probe.byte(1) <= 57)
        ):
            raise Error("invalid or reserved calculus name: " + name)
        if self.lookup(name) >= 0:
            raise Error("duplicate calculus definition: " + name)

    def parse_verb(self, source: String) raises -> Syntax:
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
                    if word == _PARTIAL or word == _INTEGRAL:
                        if i < len(s.tokens) and s.tokens[i].part == Part.NOUN and (
                            s.nodes[s.tokens[i].node].kind == Kind.LITERAL
                        ):
                            t.node = s.tokens[i].node
                            _ = _index(s, t.node)
                            i += 1
                        elif word == _PARTIAL:
                            raise Error("partial requires a coordinate")
                elif self.lookup(word) >= 0:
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
            if fields[0] == "symbolic":
                if len(fields) != 2 and len(fields) != 3:
                    raise Error("expected symbolic NAME [ARITY]")
                var name = String(fields[1])
                self.check_name(name)
                var arity = Int(fields[2]) if len(fields) == 3 else 1
                if arity < 1 or arity > _MAX_DIM:
                    raise Error("symbolic arity must be between 1 and 16")
                self.entries.append(_Definition(name^, arity, Syntax("")))
            elif len(fields) >= 2 and fields[1] == "is":
                var name = String(fields[0])
                self.check_name(name)
                var words = List[String]()
                for i in range(2, len(fields)):
                    words.append(String(fields[i]))
                var body = self.parse_verb(" ".join(words))
                self.entries.append(_Definition(name^, 0, body^))
            else:
                var body = self.parse_verb(String(line))
                self.entries.append(_Definition("", 0, body^))
                queried = True
        if not queried:
            raise Error("missing calculus query")

    def apply(self, mut f: Formula, entry: Int, index: Int, args: List[Int],
              depth: Int = 0) raises -> _Value:
        f._calls += 1
        if depth > _MAX_DEPTH or f._calls > _MAX_CALLS:
            raise Error("calculus expansion limit exceeded")
        ref s = self.entries[entry].syntax
        var n = s.nodes[index]
        var k = n.kind
        var dim = len(args)
        var word = s.name_at(n.position)
        if k == Kind.NAME:
            var j = self.lookup(word)
            if j < 0:
                raise Error("undeclared calculus verb: " + word)
            ref d = self.entries[j]
            if d.arity:
                if dim != d.arity:
                    raise Error(word + " expects " + String(d.arity) + " coordinates")
                return _Value.scalar(f._emit(_Op.CALL, args.copy(), word))
            return self.apply(f, j, d.syntax.root, args, depth + 1)
        if k == Kind.FORMAL:
            # Derive in the operand's own coordinates *before* substitution.
            # (square derivative) of sin and (square of sin) derivative differ.
            var slots = _slots(dim)
            var value = self.apply(f, entry, n.a, slots, depth + 1)
            var axis = _index(s, n.b) if n.b else -1
            var key = String(entry) + "/" + String(index) + "/" + String(dim)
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
    f._result = p.apply(f, query, p.entries[query].syntax.root, _slots(dim))
    return f^
