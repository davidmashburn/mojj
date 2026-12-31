"""A rank-two fragment. Expressions map an output offset k to one input atom."""
from collections import Counter
from dataclasses import dataclass
from fractions import Fraction
from functools import reduce
from math import floor, prod
import operator


class Unknown(ValueError):
    """The trial cannot justify a map for this input."""


OPERATORS = {"+": operator.add, "-": operator.sub, "*": operator.mul,
             "/": Fraction, "%": operator.mod, "min": min, "floor": floor, "neg": operator.neg}


@dataclass(frozen=True)
class Expr:
    op: str
    args: tuple = ()

    def __str__(self):
        if not self.args:
            return self.op
        if self.op == "neg":
            return f"-{self.args[0]}"
        if self.op in ("min", "floor", "read"):
            return f"{self.op}({', '.join(map(str, self.args))})"
        left, right = self.args
        return f"({left} {self.op} {right})"

    def replace_site(self, expr):
        if self == K:
            return expr
        return Expr(self.op, tuple(a.replace_site(expr) for a in self.args))

    def reads_data(self):
        return self.op == "read" or any(a.reads_data() for a in self.args)

    def value(self, rows, cols, site=None):
        if self == K:
            assert site is not None
            return site
        if self == R:
            return rows
        if self == C:
            return cols
        if not self.args:
            return int(self.op)
        values = [a.value(rows, cols, site) for a in self.args]
        result = OPERATORS[self.op](*values)
        if isinstance(result, int) and not -(2**63) <= result < 2**63:
            raise OverflowError(str(self))
        return result


R, C, K = map(Expr, ("R", "C", "k"))


def volume(shape):
    return reduce(lambda a, b: Expr("*", (a, b)), shape)


@dataclass(frozen=True)
class Array:
    shape: tuple
    atom: Expr


SOURCE = Array((R, C), Expr("read", (K,)))


@dataclass
class Prediction:
    data: Array
    checks: list

    def specialize(self, rows, cols):
        validate((rows, cols))
        # Scalar computations remain eager even when no element will be visited.
        for expr in self.checks:
            expr.value(rows, cols)
        dims = tuple(d.value(rows, cols) for d in self.data.shape)
        validate(dims)
        if self.data.atom.op != "read":
            raise Unknown("result is not a direct source selection")
        index, = self.data.atom.args
        count = prod(dims)
        if count > 4096:
            raise Unknown("outside this trial's enumeration budget")
        offsets = [index.value(rows, cols, k) for k in range(count)]
        if any(type(j) is not int or not 0 <= j < rows * cols for j in offsets):
            raise Unknown("unproved source offset")
        return dims, offsets


def validate(dims):
    if (not dims or any(type(d) is not int or not 0 <= d < 2**63 for d in dims)
            or prod(dims) >= 2**63):
        raise Unknown("invalid dimensions")


def lift(op, args, checks):
    arrays = [v for v in args if isinstance(v, Array)]
    expr = Expr(op, tuple(x.atom if isinstance(x, Array) else x for x in args))
    if not arrays:
        checks.append(expr)
        return expr
    if any(v.shape != arrays[0].shape for v in arrays):
        raise Unknown("different iteration domains")
    return Array(arrays[0].shape, expr)


def signed_iota(axes):
    # Decode each mixed-radix digit, reflect the negative axes and re-encode.
    shape = tuple(a.args[0] if a.op == "neg" else a for a in axes)
    terms = []
    for j, (axis, size) in enumerate(zip(axes, shape)):
        digit = K
        if j + 1 < len(axes):
            stride = volume(shape[j+1:])
            digit = Expr("floor", (Expr("/", (K, stride)),))
        if j:
            digit = Expr("%", (digit, size))
        if axis.op == "neg":
            digit = Expr("-", (Expr("-", (size, Expr("1"))), digit))
        if j + 1 < len(axes):
            digit = Expr("*", (digit, stride))
        terms.append(digit)
    return Array(shape, reduce(lambda a, b: Expr("+", (a, b)), terms))


def primitive(kind, args, checks):
    x = args[0]
    if len(args) == 1:
        if kind == "SHAPE_RESHAPE":
            return x.shape
        if kind == "TALLY":
            return x.shape[0]
        if kind == "MINUS":
            return lift("neg", args, checks)
        if kind == "IOTA" and isinstance(x, tuple):
            return signed_iota(x)
        if kind == "IOTA" and isinstance(x, Expr) and not x.reads_data():
            return Array((x,), K)
        if kind == "RAVEL_APPEND":
            return Array((volume(x.shape),), x.atom)
        if kind == "FLOOR_MIN":
            return lift("floor", args, checks)
        if isinstance(x, tuple):  # Small concrete list of symbolic dimensions.
            if kind == "DROP":
                return x[1:]
            if kind == "HEAD":
                return x[0]
            if kind == "TAIL":
                return x[-1]
            if kind == "REVERSE_ROTATE":
                return x[::-1]
    else:
        y = args[1]
        if kind == "RAVEL_APPEND" and isinstance(y, tuple):
            return (x,) + y
        if kind == "GATHER":
            if not isinstance(x, Array) or x.atom.reads_data():
                raise Unknown("data-dependent gather")
            if len(y.shape) != 1:
                raise Unknown("only flat gathers")
            return Array(x.shape, y.atom.replace_site(x.atom))
        if kind == "SHAPE_RESHAPE":
            if not isinstance(x, tuple) or volume(x) != volume(y.shape):
                raise Unknown("reshape may cycle or truncate")
            return Array(x, y.atom)
        if kind == "MAGNITUDE_RESIDUE":
            return lift("%", (y, x), checks)
        ops = {"PLUS": "+", "MINUS": "-", "TIMES": "*", "DIVIDE": "/", "FLOOR_MIN": "min"}
        if kind in ops:
            return lift(ops[kind], args, checks)
    raise Unknown(f"unsupported {kind}/{len(args)}")


def interpret(program, source=None):
    if source is None:
        source = Prediction(SOURCE, [])
    env = {"source": source.data}
    checks = source.checks.copy()

    def visit(index, *args):
        kind, a, b, c, word = nodes[index]
        if kind == "NAME":
            return env[word]
        if kind == "LITERAL":
            return Expr(word)
        if kind == "MONAD":
            return visit(a, visit(b))
        if kind == "DYAD":
            return visit(a, visit(b), visit(c))
        if kind == "COMPOSE":
            return visit(a, visit(b, *args))
        if kind == "FORK":
            return visit(b, visit(a, *args), visit(c, *args))
        if kind == "INSERT" and len(args[0]) == 2:
            return visit(a, *args[0])
        if kind == "CONSTANT":
            return visit(a)
        return primitive(kind, args, checks)

    for target, (root, nodes) in program:
        env[target] = visit(root)
    data = env["derived"]
    # Limit subsequent substitution and formatting of composed results.
    def bound(expr, depth):
        if depth > 32:
            raise Unknown("expression depth")
        for arg in expr.args:
            bound(arg, depth + 1)
    for expr in [*data.shape, data.atom, *checks]:
        bound(expr, 1)
    return Prediction(data, checks)


def display(data):
    """Name the longest repeated nonleaf and preserve operand order."""
    def walk(expr):
        yield expr
        for arg in expr.args:
            yield from walk(arg)

    counts = Counter(walk(data.atom))
    shared = max((e for e, n in counts.items() if n > 1 and e.args),
                 key=lambda e: len(str(e)), default=None)
    prec = {"+": 1, "-": 1, "*": 2, "%": 2, "/": 2}

    def write(expr, outer=0, substitute=True):
        if substitute and expr == shared:
            return "u"
        if not expr.args:
            return expr.op
        if expr.op in prec:
            p = prec[expr.op]
            a, b = expr.args
            text = f"{write(a, p)} {expr.op} {write(b, p + 1)}"
            return f"({text})" if p < outer else text
        if expr.op == "read":
            return f"A[{write(expr.args[0])}]"
        return f"{expr.op}({', '.join(map(write, expr.args))})"

    prefix = f"u = {write(shared, substitute=False)}, " if shared else ""
    return "[" + ", ".join(map(write, data.shape)) + "]  " + prefix + write(data.atom)
