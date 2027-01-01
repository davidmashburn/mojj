"""A bounded scalar expression graph shared by inspection and evaluation."""
from std.math import isfinite, sin, cos
from .nouns import Noun
from ._rational import _Rat


comptime _MAX_DIM = 16
comptime _ZERO = _MAX_DIM
comptime _ONE = _ZERO + 1
comptime _MAX_TERMS = 4096
comptime _MAX_DEPTH = 96
comptime _MAX_DEGREE = 32
comptime _MAX_TEXT = 32768


@fieldwise_init
struct _Op(ImplicitlyCopyable, Equatable):
    var code: Int

    comptime NUMBER = Self(0)
    comptime INPUT = Self(1)
    comptime ADD = Self(2)
    comptime SUB = Self(3)
    comptime MUL = Self(4)
    comptime DIV = Self(5)
    comptime SIN = Self(6)
    comptime COS = Self(7)
    comptime CALL = Self(8)

    def __eq__(self, other: Self) -> Bool:
        return self.code == other.code

    def __ne__(self, other: Self) -> Bool:
        return self.code != other.code


@fieldwise_init
struct _Term(Copyable):
    var op: _Op
    var args: List[Int]
    var name: String
    var number: Float64
    var depth: Int
    var exact: Optional[_Rat]


struct _Value(Copyable):
    var items: List[Int]
    var shape: List[Int]

    def __init__(out self, var items: List[Int], var shape: List[Int]):
        self.items = items^
        self.shape = shape^

    @staticmethod
    def scalar(i: Int) -> Self:
        return Self([i], [])

    def single(self) raises -> Int:
        if self.shape or len(self.items) != 1:
            raise Error("expected a scalar result")
        return self.items[0]


def _label(index: Int) -> String:
    if index == 0:
        return "x"
    if index == 1:
        return "y"
    if index == 2:
        return "z"
    return "x" + String(index)


def _number(n: Float64) -> String:
    if abs(n) <= 9007199254740991.0 and Float64(Int(n)) == n:
        return String(Int(n))
    return String(n)


struct Formula:
    """Real-valued scalar, vector or matrix over ordered coordinate slots."""
    var _nodes: List[_Term]
    var _result: _Value
    var _dim: Int
    var _calls: Int
    var _outcome: String
    var _families: List[String]

    def __init__(out self, dim: Int) raises:
        if dim < 1 or dim > _MAX_DIM:
            raise Error("expected 1 to 16 coordinates")
        self._dim = dim
        self._calls = 0
        self._nodes = []
        self._outcome = ""
        self._families = []
        self._result = _Value.scalar(_ZERO)
        # A composed verb can have more local coordinates than the query.
        # Keep every possible input slot distinct from constants and terms.
        for i in range(_MAX_DIM):
            self._nodes.append(_Term(_Op.INPUT, [], _label(i), 0.0, 0, None))
        # The first two nodes after the inputs are canonical zero and one.
        for i in range(2):
            self._nodes.append(_Term(_Op.NUMBER, [], "", Float64(i), 0, _Rat(i)))

    def _constant(mut self, n: Float64) raises -> Int:
        if not isfinite(n):
            raise Error("expected a finite real constant")
        if n == 0 or n == 1:
            return _ZERO + Int(n)
        if abs(n) <= 9007199254740991.0 and Float64(Int(n)) == n:
            return self._fraction(_Rat(Int(n)))
        return self._emit(_Op.NUMBER, [], "", n)

    def _fraction(mut self, q: _Rat) raises -> Int:
        if q.den == 1 and (q.num == 0 or q.num == 1):
            return _ZERO + q.num
        return self._emit(_Op.NUMBER, [], q.describe(), q.real(), q.copy())

    def _emit(mut self, op: _Op, var args: List[Int], var name: String = "",
              n: Float64 = 0.0, var exact: Optional[_Rat] = None) raises -> Int:
        if (op == _Op.SIN or op == _Op.COS) and args[0] == _ZERO:
            return _ZERO if op == _Op.SIN else _ONE
        if len(self._nodes) >= _MAX_TERMS:
            raise Error("calculus term limit exceeded")
        var depth = 0
        for a in args:
            depth = max(depth, self._nodes[a].depth + 1)
        if depth > _MAX_DEPTH:
            raise Error("calculus depth limit exceeded")
        self._nodes.append(_Term(op, args^, name^, n, depth, exact^))
        return len(self._nodes) - 1

    def _binary(mut self, op: _Op, a: Int, b: Int) raises -> Int:
        if op == _Op.ADD and a == _ZERO:
            return b
        if (op == _Op.ADD or op == _Op.SUB) and b == _ZERO:
            return a
        if op == _Op.MUL:
            if a == _ZERO or b == _ZERO:
                return _ZERO
            if a == _ONE:
                return b
            if b == _ONE:
                return a
        if op == _Op.DIV:
            if self._nodes[b].op != _Op.NUMBER or b == _ZERO:
                raise Error("division requires a nonzero numeric constant")
            if a == _ZERO or b == _ONE:
                return a
            if a == b:
                return _ONE
        if Bool(self._nodes[a].exact) and Bool(self._nodes[b].exact):
            var l = self._nodes[a].exact.value().copy()
            var r = self._nodes[b].exact.value().copy()
            if op == _Op.ADD:
                return self._fraction(l.add(r))
            if op == _Op.SUB:
                return self._fraction(l.sub(r))
            if op == _Op.MUL:
                return self._fraction(l.mul(r))
            return self._fraction(l.div(r))
        return self._emit(op, [a, b])

    def _diff(mut self, i: Int, axis: Int, mut memo: List[Int]) raises -> Int:
        if memo[i] >= 0:
            return memo[i]
        var node = self._nodes[i].copy()
        var op = node.op
        var result = _ZERO
        if op == _Op.INPUT:
            result += Int(i == axis)
        elif op == _Op.CALL:
            # Keep mixed derivatives ordered. No symmetry assumption is needed.
            for j in range(len(node.args)):
                var d = self._diff(node.args[j], axis, memo)
                if d == _ZERO:
                    continue
                var name = node.name + "'"
                if len(node.args) > 1:
                    name = "D" + String(j) + "(" + node.name + ")"
                var outer = self._emit(_Op.CALL, node.args.copy(), name^)
                var term = self._binary(_Op.MUL, outer, d)
                result = self._binary(_Op.ADD, result, term)
        elif op != _Op.NUMBER:
            var a = node.args[0]
            var da = self._diff(a, axis, memo)
            if op == _Op.SIN or op == _Op.COS:
                var slope = self._emit(_Op.COS if op == _Op.SIN else _Op.SIN, [a])
                if op == _Op.COS:
                    slope = self._binary(_Op.SUB, _ZERO, slope)
                result = self._binary(_Op.MUL, slope, da)
            else:
                var b = node.args[1]
                var db = self._diff(b, axis, memo)
                if op == _Op.MUL:
                    var l = self._binary(_Op.MUL, da, b)
                    var r = self._binary(_Op.MUL, a, db)
                    result = self._binary(_Op.ADD, l, r)
                elif op == _Op.DIV:
                    result = self._binary(_Op.DIV, da, b)
                else:
                    result = self._binary(op, da, db)
        memo[i] = result
        return result

    def _partial(mut self, i: Int, axis: Int) raises -> Int:
        var memo = List[Int](length=i + 1, fill=-1)
        return self._diff(i, axis, memo)

    def _substitute(mut self, i: Int, args: List[Int], mut memo: List[Int]) raises -> Int:
        if memo[i] >= 0:
            return memo[i]
        var node = self._nodes[i].copy()
        var result = i
        if node.op == _Op.INPUT:
            if i >= len(args):
                raise Error("unbound local coordinate")
            result = args[i]
        elif node.args:
            var children = List[Int]()
            for child in node.args:
                children.append(self._substitute(child, args, memo))
            if children != node.args:
                if node.op in (_Op.ADD, _Op.SUB, _Op.MUL, _Op.DIV):
                    result = self._binary(node.op, children[0], children[1])
                else:
                    result = self._emit(node.op, children^, node.name)
        memo[i] = result
        return result

    def _replace(mut self, i: Int, args: List[Int]) raises -> Int:
        var memo = List[Int](length=i + 1, fill=-1)
        return self._substitute(i, args, memo)

    def _coefficients(mut self, i: Int, axis: Int, mut memo: List[List[Int]]) raises -> List[Int]:
        # Coefficients can be arbitrary expressions independent of this axis.
        if memo[i]:
            return memo[i].copy()
        var node = self._nodes[i].copy()
        var out_terms: List[Int] = [i]
        if i == axis:
            out_terms = [_ZERO, _ONE]
        elif node.args:
            var parts = List[List[Int]]()
            var depends = False
            for child in node.args:
                var coeff = self._coefficients(child, axis, memo)
                depends = depends or len(coeff) > 1
                parts.append(coeff^)
            if depends:
                var op = node.op
                if op == _Op.CALL or op == _Op.SIN or op == _Op.COS:
                    raise Error("transform requires a polynomial in the selected coordinate")
                var m = len(parts[0])
                var n = len(parts[1])
                var size = m + n - 1 if op == _Op.MUL else max(m, n)
                if size > _MAX_DEGREE + 1:
                    raise Error("polynomial exceeds degree 32")
                out_terms = List[Int](length=size, fill=_ZERO)
                for j in range(m):
                    if op == _Op.MUL:
                        for k in range(n):
                            var term = self._binary(op, parts[0][j], parts[1][k])
                            out_terms[j+k] = self._binary(_Op.ADD, out_terms[j+k], term)
                    elif op == _Op.DIV:
                        out_terms[j] = self._binary(op, parts[0][j], parts[1][0])
                    else:
                        out_terms[j] = parts[0][j]
                if op == _Op.ADD or op == _Op.SUB:
                    for k in range(n):
                        out_terms[k] = self._binary(op, out_terms[k], parts[1][k])
        memo[i] = out_terms.copy()
        return out_terms^

    def _poly(mut self, i: Int, axis: Int) raises -> List[Int]:
        var memo = List[List[Int]](length=i + 1, fill=List[Int]())
        return self._coefficients(i, axis, memo)

    def _integral(mut self, i: Int, axis: Int, dim: Int, key: String) raises -> Int:
        var coefficients = self._poly(i, axis)
        var result = _ZERO
        var power = axis
        for j in range(len(coefficients)):
            if j:
                power = self._binary(_Op.MUL, power, axis)
            if coefficients[j] != _ZERO:
                var numerator = self._binary(_Op.MUL, coefficients[j], power)
                var denominator = self._constant(Float64(j + 1))
                var term = self._binary(_Op.DIV, numerator, denominator)
                result = self._binary(_Op.ADD, result, term)
        return self._family(result, axis, dim, key)

    def _family(mut self, result: Int, axis: Int, dim: Int, key: String) raises -> Int:
        var args = List[Int]()
        for j in range(dim):
            if j != axis:
                args.append(j)
        var slot = 0
        while slot < len(self._families) and self._families[slot] != key:
            slot += 1
        if slot == len(self._families):
            self._families.append(key)
        var name = "C" if slot == 0 else "C" + String(slot + 1)
        var constant = self._emit(_Op.CALL, args^, name^)
        return self._binary(_Op.ADD, result, constant)

    def _needed(self) -> List[Bool]:
        var needed = List[Bool](length=len(self._nodes), fill=False)
        for root in self._result.items:
            needed[root] = True
        for i in range(len(self._nodes) - 1, -1, -1):
            if needed[i]:
                for child in self._nodes[i].args:
                    needed[child] = True
        return needed^

    def at(self, point: List[Float64]) raises -> Noun:
        """Evaluate only reachable terms. A differentiated-away C needs no value."""
        if self._outcome:
            raise Error("limit has no finite value: " + self._outcome)
        if len(point) != self._dim:
            raise Error("wrong number of coordinates")
        for x in point:
            if not isfinite(x):
                raise Error("coordinates must be finite")
        var needed = self._needed()
        var values = List[Float64](length=len(self._nodes), fill=0.0)
        for i in range(len(self._nodes)):
            if not needed[i]:
                continue
            ref node = self._nodes[i]
            var op = node.op
            if op == _Op.CALL:
                raise Error("unresolved symbolic function or constant: " + node.name)
            if op == _Op.INPUT:
                if i >= len(point):
                    raise Error("unbound input coordinate")
                values[i] = point[i]
            elif op == _Op.NUMBER:
                values[i] = node.number
            else:
                var a = values[node.args[0]]
                if op == _Op.SIN:
                    values[i] = sin(a)
                elif op == _Op.COS:
                    values[i] = cos(a)
                else:
                    var b = values[node.args[1]]
                    if op == _Op.ADD:
                        values[i] = a + b
                    elif op == _Op.SUB:
                        values[i] = a - b
                    elif op == _Op.MUL:
                        values[i] = a * b
                    else:
                        values[i] = a / b
            if not isfinite(values[i]):
                raise Error("nonfinite calculus result")
        if not self._result.shape:
            return Noun(values[self._result.single()])
        var output = List[Float64]()
        for j in self._result.items:
            output.append(values[j])
        return Noun(output^).with_shape(self._result.shape.copy())

    def _format(self, values: List[String]) raises -> String:
        ref shape = self._result.shape
        if not shape:
            return values[0]
        if len(shape) == 1:
            return "[" + ", ".join(values) + "]"
        var rows = List[String]()
        for i in range(shape[0]):
            var cells = List[String]()
            for j in range(shape[1]):
                cells.append(values[i * shape[1] + j])
            rows.append("[" + ", ".join(cells) + "]")
        return "[" + ", ".join(rows) + "]"

    def display_at(self, point: List[Float64]) raises -> String:
        var value = self.at(point)
        if value.is_scalar():
            return String(value.as_float())
        var cells = List[String]()
        for n in value.as_floats():
            cells.append(String(n))
        return self._format(cells)

    def describe(self) raises -> String:
        if self._outcome:
            return self._outcome
        var needed = self._needed()
        var rendered = List[String](length=len(self._nodes), fill=String())
        var total = 0
        for i in range(len(self._nodes)):
            if not needed[i]:
                continue
            ref node = self._nodes[i]
            var op = node.op
            var text = node.name
            if op == _Op.NUMBER:
                text = node.name if node.name else _number(node.number)
            elif op == _Op.CALL or op == _Op.SIN or op == _Op.COS:
                if op == _Op.SIN:
                    text = "sin"
                elif op == _Op.COS:
                    text = "cos"
                if node.args:
                    var parts = List[String]()
                    for child in node.args:
                        parts.append(rendered[child])
                    text += "(" + ", ".join(parts) + ")"
            elif op != _Op.INPUT:
                var sign = " + "
                if op == _Op.SUB:
                    sign = " - "
                elif op == _Op.MUL:
                    sign = " * "
                elif op == _Op.DIV:
                    sign = " / "
                text = "(" + rendered[node.args[0]] + sign + rendered[node.args[1]] + ")"
            total += text.byte_length()
            if total > _MAX_TEXT:
                raise Error("calculus display limit exceeded")
            rendered[i] = text^
        var cells = List[String]()
        for root in self._result.items:
            cells.append(rendered[root])
        return self._format(cells)
