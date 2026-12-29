"""Noun bindings for the CLI's persistent Mojo REPL."""
from ._syntax import Kind, Part, Syntax, parse
from .strings import _Syntax, _Value, _Verb
from .nouns import Noun, NounDType


struct Session:
    var names: List[String]
    var values: List[Noun]

    def __init__(out self):
        self.names = List[String]()
        self.values = List[Noun]()

    def borrow(self, name: String) raises -> ref[self.values[0]] Noun:
        """Lend an input until the current application returns."""
        for i in range(len(self.names)):
            if self.names[i] == name:
                return self.values[i]
        raise Error("undefined name: " + name)

    def lookup(self, name: String) raises -> Noun:
        return self.borrow(name).copy()

    def assign(mut self, name: String, var value: Noun) raises:
        validate_name(name)
        for i in range(len(self.names)):
            if self.names[i] == name:
                self.values[i] = value^
                return
        self.names.append(name)
        self.values.append(value^)

    def forget(mut self, name: String):
        for i in range(len(self.names)):
            if self.names[i] == name:
                _ = self.names.pop(i)
                _ = self.values.pop(i)
                break


def validate_name(name: String) raises:
    var ast = parse(name, True)
    if ast.error != "" or ast.nodes[ast.root].kind != Kind.NAME:
        raise Error("reserved or invalid name: " + name)


def validate_modifier[source: StringLiteral](env: Session, name: String) raises:
    comptime ast = _Syntax[source, True].ast
    comptime assert ast.error == "", ast.error
    comptime assert ast.part == Part.VERB, "expected a verb modifier declaration"
    validate_name(name)
    for i in range(len(env.names)):
        if env.names[i] == name:
            raise Error("name already bound: " + name)


def captures_noun(ast: Syntax) -> Bool:
    """Derived verbs may bind literals but cannot close over a session noun."""
    for node in ast.nodes:
        if node.kind == Kind.NAME:
            return True
    return False


def assign_phrase[source: StringLiteral](mut env: Session, name: String) raises -> Bool:
    comptime ast = _Syntax[source, True].ast
    comptime assert ast.error == "", ast.error
    comptime if ast.part == Part.VERB:
        validate_name(name)
        comptime if captures_noun(ast):
            raise Error("session names in a derived verb require a literal operand")
        env.forget(name)
        return True
    else:
        var value = evaluate[source](env)
        env.assign(name, value^)
        return False


struct _Read[source: StringLiteral, node: Int, optimize: Bool = True]:
    comptime ast = (
        _Syntax[Self.source, True].lowered if Self.optimize
        else _Syntax[Self.source, True].ast
    )
    comptime current = Self.ast.nodes[Self.node]

    @staticmethod
    def value(env: Session) raises -> Noun:
        comptime n = Self.current
        comptime if n.kind == Kind.NAME:
            # The result escapes this read and must survive reassignment.
            return env.lookup(comptime (Self.ast.name_at(n.position)))
        elif n.kind == Kind.MONAD or n.kind == Kind.DYAD:
            # Resolve the first operand before the second, even on lookup failure.
            comptime first = Self.ast.nodes[n.b]
            comptime if first.kind == Kind.NAME:
                return Self._apply(env, env.borrow(comptime (Self.ast.name_at(first.position))))
            else:
                return Self._apply(env, _Read[Self.source, n.b, Self.optimize].value(env))
        else:
            return _Value[Self.source, Self.node, True, Self.optimize].value()

    @staticmethod
    def _apply(env: Session, first: Noun) raises -> Noun:
        comptime n = Self.current
        comptime V = _Verb[Self.source, n.a, True, Self.optimize]
        comptime if n.kind == Kind.MONAD:
            return V.monad(first)
        else:
            comptime second = Self.ast.nodes[n.c]
            comptime if second.kind == Kind.NAME:
                return V.dyad(first, env.borrow(comptime (Self.ast.name_at(second.position))))
            else:
                return V.dyad(first, _Read[Self.source, n.c, Self.optimize].value(env))


def evaluate[source: StringLiteral, optimize: Bool = True](env: Session) raises -> Noun:
    """Read current bindings. Disable optimization to execute the written tree."""
    comptime ast = _Syntax[source, True].ast
    comptime assert ast.error == "", ast.error
    comptime assert ast.part == Part.NOUN, "expected a noun sentence"
    return _Read[source, ast.root, optimize].value(env)


def display(n: Noun, var prefix: String = "") raises:
    """Format before printing so REPL diagnostics cannot split the tag from the value."""
    if n.rank > 1:
        prefix += "shape " + String(n.dims()) + " "
    if n.dtype == NounDType.INT:
        prefix += String(n.as_int()) if n.is_scalar() else String(n.as_ints())
    elif n.dtype == NounDType.FLOAT64:
        prefix += String(n.as_float()) if n.is_scalar() else String(n.as_floats())
    elif n.is_scalar():
        prefix += String(n.as_bool())
    else:
        prefix += String(n.as_bools())
    print(prefix)
