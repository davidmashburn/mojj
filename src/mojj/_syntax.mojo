"""Bounded J parse-table subset for compilation and source inspection.

English words retain their argument contracts alongside shared kernels. Reductions build syntax nodes;
no user noun sentence is executed by the parser.
"""
from std.collections import List
from std.math import inf, isinf, round
from std.memory import bitcast

from ._axis_reductions import reduction_index
from .numpy_unary import UnaryRegistry
from ._predicate_words import predicate_index
from ._scientific_dyad_words import dyad_index
from ._scientific_names import scientific_name
from .modifiers import MAX_REPEAT_COUNT
from .predicates import tolerant_equal


comptime MAX_AST_NODES = 64
comptime MAX_AST_DEPTH = 16


struct Part(ImplicitlyCopyable, Equatable):
    var code: Int

    def __init__(out self, code: Int):
        self.code = code

    comptime MARK = Self(0)
    comptime VERB = Self(1)
    comptime NOUN = Self(2)
    comptime ADVERB = Self(3)
    comptime CONJUNCTION = Self(4)
    comptime OPEN = Self(5)
    comptime CLOSE = Self(6)

    def __eq__(self, other: Self) -> Bool:
        return self.code == other.code

    def __ne__(self, other: Self) -> Bool:
        return not self == other


struct Kind(ImplicitlyCopyable, Equatable):
    var code: Int

    def __init__(out self, code: Int):
        self.code = code

    # Opt-in calculus syntax has its own evaluator and no Expr dispatch slots.
    comptime FORMAL = Self(-1)
    comptime COLLECT = Self(-2)
    comptime RIGHT = Self(0)
    comptime LEFT = Self(1)
    comptime PLUS = Self(2)
    comptime MINUS = Self(3)
    comptime TIMES = Self(4)
    comptime DIVIDE = Self(5)
    comptime SQUARE = Self(6)
    comptime DOUBLE = Self(7)
    comptime SQRT = Self(8)
    comptime TALLY = Self(9)
    comptime CAP = Self(10)
    comptime LITERAL = Self(11)
    comptime INSERT = Self(12)
    comptime COMPOSE = Self(13)
    comptime ATOP = Self(14)
    comptime BIND = Self(15)
    comptime HOOK = Self(16)
    comptime FORK = Self(17)
    comptime BIND_LEFT = Self(18)
    comptime BIND_RIGHT = Self(19)
    comptime CONSTANT = Self(20)
    comptime MONAD = Self(21)
    comptime DYAD = Self(22)
    comptime EQUAL = Self(23)
    comptime UNEQUAL = Self(24)
    comptime LESS = Self(25)
    comptime GREATER = Self(26)
    comptime LESS_EQUAL = Self(27)
    comptime GREATER_EQUAL = Self(28)
    comptime MATCH_HALVE = Self(29)
    comptime COMPLEMENT = Self(30)
    comptime OR = Self(31)
    comptime AND = Self(32)
    comptime FLOOR_MIN = Self(33)
    comptime CEILING_MAX = Self(34)
    comptime MAGNITUDE_RESIDUE = Self(35)
    comptime POWER = Self(36)
    comptime LOGARITHM = Self(37)
    comptime CIRCLE = Self(38)
    comptime BOND_VERBS = Self(39)
    comptime REFLEX = Self(40)
    comptime SHAPE_RESHAPE = Self(41)
    comptime IOTA = Self(42)
    comptime RAVEL_APPEND = Self(43)
    comptime STITCH = Self(44)
    comptime LAMINATE = Self(45)
    comptime GATHER = Self(46)
    comptime HEAD = Self(47)
    comptime TAIL = Self(48)
    comptime DROP = Self(49)
    comptime CURTAIL = Self(50)
    comptime REVERSE_ROTATE = Self(51)
    comptime TRANSPOSE = Self(52)
    comptime RANK = Self(53)
    comptime PREFIX = Self(54)
    comptime SUFFIX = Self(55)
    comptime DOT = Self(56)
    comptime REPEAT = Self(57)
    comptime NAME = Self(58)  # Session noun reference
    comptime DIAGONAL = Self(59)
    comptime MATMUL = Self(60)
    comptime SOLVE = Self(61)
    comptime NUMPY_ADD = Self(62)
    comptime NUMPY_DIFF = Self(63)
    comptime NUMPY_SUM = Self(64)
    comptime NUMPY_SUBTRACT = Self(65)
    comptime NUMPY_MULTIPLY = Self(66)
    comptime NUMPY_DIVIDE = Self(67)
    comptime NUMPY_CUMSUM = Self(68)
    comptime NUMPY_CUMPROD = Self(69)
    comptime SCIENTIFIC_UNARY = Self(70)
    comptime NUMPY_MEAN = Self(71)
    comptime NUMPY_PROD = Self(72)

    comptime NUMPY_VAR = Self(73)
    comptime NUMPY_STD = Self(74)
    comptime NUMPY_MIN = Self(75)
    comptime NUMPY_MAX = Self(76)
    comptime SCIENTIFIC_REDUCTION = Self(77)
    comptime SCIENTIFIC_PREDICATE = Self(78)
    comptime NUMPY_FLIP = Self(79)
    comptime SCIENTIFIC_DYAD = Self(80)
    comptime NUMPY_SORT = Self(81)
    comptime NUMPY_ARGSORT = Self(82)
    comptime NUMPY_AVERAGE = Self(83)
    comptime SCIPY_SPECIAL_LOGSUMEXP = Self(84)
    comptime SCIPY_SPECIAL_SOFTMAX = Self(85)
    comptime SCIPY_SPECIAL_LOG_SOFTMAX = Self(86)
    comptime NUMPY_CONVOLVE = Self(87)
    comptime NUMPY_CORRELATE = Self(88)
    comptime NUMPY_GRADIENT = Self(89)
    comptime NUMPY_SEARCHSORTED = Self(90)
    comptime NUMPY_FLIPUD = Self(91)
    comptime NUMPY_FLIPLR = Self(92)
    comptime NUMPY_TRANSPOSE = Self(93)
    comptime NUMPY_TAKE = Self(94)
    comptime SCIPY_INTEGRATE_SIMPSON = Self(95)
    comptime SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID = Self(96)
    comptime NUMPY_TAKE_ALONG_AXIS = Self(97)
    comptime NUMPY_TRAPEZOID = Self(98)
    comptime SCIPY_INTEGRATE_TRAPEZOID = Self(99)
    comptime FLOOD = Self(100)
    # Internal to authored modifier templates; never present in the result AST.
    comptime MODIFIER_PARAMETER = Self(101)
    comptime AUTHORED_MODIFIER = Self(102)
    comptime DERIVATIVE = Self(103)

    def is_statistic(self) -> Bool:
        return (
            self == Self.NUMPY_VAR or self == Self.NUMPY_STD
            or self == Self.NUMPY_MIN or self == Self.NUMPY_MAX
        )

    def accepts_axis(self) -> Bool:
        return self == Self.SCIENTIFIC_REDUCTION or _AxisRegistry.contains(self)

    def axis_name(self) -> String:
        if self == Self.NUMPY_DIFF:
            return "numpy_diff"
        if self == Self.NUMPY_SUM:
            return "numpy_sum"
        if self == Self.NUMPY_CUMSUM:
            return "numpy_cumsum"
        if self == Self.NUMPY_CUMPROD:
            return "numpy_cumprod"
        if self == Self.NUMPY_MEAN:
            return "numpy_mean"
        if self == Self.NUMPY_PROD:
            return "numpy_prod"
        if self == Self.NUMPY_MIN:
            return "numpy_min"
        if self == Self.NUMPY_MAX:
            return "numpy_max"
        if self == Self.NUMPY_VAR:
            return "numpy_var"
        if self == Self.NUMPY_STD:
            return "numpy_std"
        if self == Self.NUMPY_FLIP:
            return "numpy_flip"
        if self == Self.NUMPY_SORT:
            return "numpy_sort"
        if self == Self.NUMPY_ARGSORT:
            return "numpy_argsort"
        if self == Self.NUMPY_TAKE_ALONG_AXIS:
            return "numpy_take_along_axis"
        if self == Self.NUMPY_AVERAGE:
            return "numpy_average"
        if self == Self.SCIPY_SPECIAL_LOGSUMEXP:
            return "scipy_special_logsumexp"
        if self == Self.SCIPY_SPECIAL_SOFTMAX:
            return "scipy_special_softmax"
        if self == Self.SCIPY_SPECIAL_LOG_SOFTMAX:
            return "scipy_special_log_softmax"
        if self == Self.SCIPY_INTEGRATE_SIMPSON:
            return "scipy_integrate_simpson"
        if self == Self.SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID:
            return "scipy_integrate_cumulative_trapezoid"
        if self == Self.NUMPY_TRAPEZOID:
            return "numpy_trapezoid"
        if self == Self.SCIPY_INTEGRATE_TRAPEZOID:
            return "scipy_integrate_trapezoid"
        return ""

    def __eq__(self, other: Self) -> Bool:
        return self.code == other.code

    def __ne__(self, other: Self) -> Bool:
        return not self == other


struct _AxisWords[*kinds: Kind]:
    @staticmethod
    def lookup(word: String) -> Optional[Kind]:
        comptime for i in range(len(Self.kinds)):
            comptime kind = Self.kinds[i]
            if word == kind.axis_name():
                return kind
        return None

    @staticmethod
    def contains(kind: Kind) -> Bool:
        comptime for i in range(len(Self.kinds)):
            if kind == Self.kinds[i]:
                return True
        return False


comptime _AxisRegistry = _AxisWords[
    Kind.NUMPY_DIFF, Kind.NUMPY_SUM, Kind.NUMPY_CUMSUM, Kind.NUMPY_CUMPROD,
    Kind.NUMPY_MEAN, Kind.NUMPY_PROD, Kind.NUMPY_VAR, Kind.NUMPY_STD,
    Kind.NUMPY_MIN, Kind.NUMPY_MAX, Kind.NUMPY_FLIP,
    Kind.NUMPY_SORT, Kind.NUMPY_ARGSORT, Kind.NUMPY_TAKE_ALONG_AXIS, Kind.NUMPY_AVERAGE,
    Kind.SCIPY_SPECIAL_LOGSUMEXP,
    Kind.SCIPY_SPECIAL_SOFTMAX,
    Kind.SCIPY_SPECIAL_LOG_SOFTMAX,
    Kind.SCIPY_INTEGRATE_SIMPSON,
    Kind.SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID,
    Kind.NUMPY_TRAPEZOID,
    Kind.SCIPY_INTEGRATE_TRAPEZOID,
]


struct NumberKind(ImplicitlyCopyable, Equatable):
    var code: Int

    def __init__(out self, code: Int):
        self.code = code

    comptime BOOLEAN = Self(0)
    comptime INTEGER = Self(1)
    comptime REAL = Self(2)

    def __eq__(self, other: Self) -> Bool:
        return self.code == other.code

    def __ne__(self, other: Self) -> Bool:
        return not self == other


struct Number(ImplicitlyCopyable):
    var kind: NumberKind
    var integer: Int
    var real: Float64

    def __init__(out self, kind: NumberKind, integer: Int, real: Float64):
        self.kind = kind
        self.integer = integer
        self.real = real


struct WordRole(ImplicitlyCopyable, Equatable):
    """How an English spelling specializes its underlying J primitive."""
    var code: Int

    def __init__(out self, code: Int):
        self.code = code

    comptime SHARED = Self(0)
    comptime UNARY = Self(1)
    comptime BINARY = Self(2)
    comptime MULTIPLY = Self(3)

    def __eq__(self, other: Self) -> Bool:
        return self.code == other.code

    def __ne__(self, other: Self) -> Bool:
        return self.code != other.code


struct Node(ImplicitlyCopyable):
    var kind: Kind
    var position: Int
    var a: Int
    var b: Int
    var c: Int
    var depth: Int
    var role: WordRole
    # Index of an incompatible leaf for each possible call, or zero.
    var bad_monad: Int
    var bad_dyad: Int

    def __init__(out self, kind: Kind, position: Int, a: Int = 0, b: Int = 0, c: Int = 0, depth: Int = 0):
        self.kind = kind
        self.position = position
        self.a = a
        self.b = b
        self.c = c
        self.depth = depth
        self.role = WordRole.SHARED
        self.bad_monad = 0
        self.bad_dyad = 0


struct Term(ImplicitlyCopyable):
    var part: Part
    var node: Int
    var kind: Kind
    var position: Int
    var modifier: Int

    # Written extent, tracked only when explaining a phrase. position stays
    # anchored at the operator for diagnostics, even after a reduction.
    var start: Int
    var end: Int

    def __init__(out self, part: Part, position: Int = 0, node: Int = 0, kind: Kind = Kind.RIGHT):
        self.part = part
        self.node = node
        self.kind = kind
        self.position = position
        self.modifier = -1
        self.start = position
        self.end = position


struct GroupKind(ImplicitlyCopyable, Equatable):
    var code: Int

    def __init__(out self, code: Int):
        self.code = code

    comptime MONAD = Self(0)
    comptime DYAD = Self(1)
    comptime HOOK = Self(2)
    comptime FORK = Self(3)
    comptime DERIVED_VERB = Self(4)

    def __eq__(self, other: Self) -> Bool:
        return self.code == other.code


struct WrittenGroup(ImplicitlyCopyable):
    var kind: GroupKind
    var start: Int
    var end: Int

    def __init__(out self, kind: GroupKind, start: Int, end: Int):
        self.kind = kind
        self.start = start
        self.end = end


@fieldwise_init
struct _DerivedDefinition(ImplicitlyCopyable):
    var word: StringSlice[ImmStaticOrigin]
    var phrase: StringSlice[ImmStaticOrigin]


# Built-in definitions in dependency order. Use shared spellings here:
# English tally and times would specialize # and * differently.
comptime _DERIVED_DEFINITIONS = List[_DerivedDefinition]([
    _DerivedDefinition("sum", "plus insert"),
    _DerivedDefinition("mean", "sum divide #"),
    _DerivedDefinition("sin", "1 bind circle"),
    _DerivedDefinition("cos", "2 bind circle"),
    _DerivedDefinition("dot", "sum . *"),
])


def derived_definition(word: String) -> String:
    """Return the ordinary phrase for a built-in derived word, or empty."""
    comptime for slot in range(len(_DERIVED_DEFINITIONS)):
        comptime entry = _DERIVED_DEFINITIONS[slot]
        if word == entry.word:
            return String(entry.phrase)
    return ""


struct _AuthoredModifier:
    var name: String
    var nodes: List[Node]
    var numbers: List[Number]
    var root: Int

    def __init__(
        out self, var name: String, var nodes: List[Node],
        var numbers: List[Number], root: Int,
    ):
        self.name = name^
        self.nodes = nodes^
        self.numbers = numbers^
        self.root = root


def _digit(ch: Int) -> Bool:
    return ch >= 48 and ch <= 57


# Decimal limbs let compile-time Expr and runtime inspection use the same exact
# arithmetic. A phrase holds at most 512 bytes, so the mantissa is bounded.
comptime _DECIMAL_BASE = 1_000_000_000


def _scale_decimal(mut limbs: List[Int], factor: Int):
    var carry = 0
    for i in range(len(limbs)):
        var product = limbs[i] * factor + carry
        limbs[i] = product % _DECIMAL_BASE
        carry = product // _DECIMAL_BASE
    if carry:
        limbs.append(carry)


def _decimal_float64(
    source: String, start: Int, end: Int, var power: Int
) -> Float64:
    """Round an unsigned mantissa times 10**power to nearest, ties to even."""
    var limbs = List[Int]()
    var limb = 0
    var place = 1
    var digits = 0
    var significant = 0
    for i in range(end - 1, start - 1, -1):
        var ch = Int(source.as_bytes()[i])
        if ch == 46:
            continue
        var digit = ch - 48
        digits += 1
        if digit:
            significant = digits
        limb += digit * place
        place *= 10
        if place == _DECIMAL_BASE:
            limbs.append(limb)
            limb = 0
            place = 1
    if limb:
        limbs.append(limb)
    var order = significant - 1 + power
    if not significant or order < -324:
        return 0.0
    if order > 308:
        return inf[DType.float64]()

    # 217706/65536 approximates log2(10) to 0.000002. At every allowed
    # decimal order, the scaled integer fits in Int64 and carries a guard
    # bit beyond Float64 precision. Subnormals need only units of 2**-1075.
    var shift = min(1075, 55 - ((order * 217706) >> 16))
    # Divide by 2**k exactly as 5**k * 10**-k. Both chunk factors fit
    # in one limb, so each limb product and its carry fit in Int64.
    var remaining = abs(shift)
    while remaining:
        if shift >= 0:
            var chunk = min(remaining, 29)
            _scale_decimal(limbs, 1 << chunk)
            remaining -= chunk
        else:
            var chunk = min(remaining, 12)
            _scale_decimal(limbs, 5 ** chunk)
            power -= chunk
            remaining -= chunk

    # Align the decimal point to a limb boundary. Only the presence of a
    # nonzero fractional tail matters once the guard bit is available.
    var fractional_limbs = -(power // 9)
    _scale_decimal(limbs, 10 ** (power % 9))
    var whole = 0
    var sticky = False
    for i in range(len(limbs) - 1, -1, -1):
        if i >= fractional_limbs:
            whole = whole * _DECIMAL_BASE + limbs[i]
        elif limbs[i]:
            sticky = True
    for _ in range(-fractional_limbs):
        whole *= _DECIMAL_BASE

    var guard = False
    while whole >= 1 << 53 or shift > 1074:
        sticky = sticky or guard
        guard = Bool(whole & 1)
        whole >>= 1
        shift -= 1
    if guard and (sticky or Bool(whole & 1)):
        whole += 1
    if whole == 1 << 53:
        whole >>= 1
        shift -= 1
    if whole < 1 << 52:
        return bitcast[DType.float64](UInt64(whole))
    var biased = 1075 - shift
    if biased >= 2047:
        return inf[DType.float64]()
    return bitcast[DType.float64](UInt64((biased << 52) + whole - (1 << 52)))


def _letter(ch: Int) -> Bool:
    return (ch >= 65 and ch <= 90) or (ch >= 97 and ch <= 122)


def _space(ch: Int) -> Bool:
    return ch == 32 or ch == 9 or ch == 10 or ch == 13


def _vn(part: Part) -> Bool:
    return part == Part.VERB or part == Part.NOUN


def _edge(part: Part) -> Bool:
    return part == Part.MARK or part == Part.OPEN


def _edge_avn(part: Part) -> Bool:
    return _edge(part) or _vn(part) or part == Part.ADVERB


struct Syntax:
    var source: String
    var position: Int
    var nodes: List[Node]
    var numbers: List[Number]
    var tokens: List[Term]
    var stack: List[Term]
    var groups: List[WrittenGroup]
    var trace: Bool
    var root: Int
    var part: Part
    var error: String
    var modifiers: List[_AuthoredModifier]
    var limit: Int
    var parameter: String
    var parameter_used: Bool
    var body_modifier: String
    var unavailable_modifiers: List[String]

    def __init__(out self, var source: String, trace: Bool = False):
        self.source = source^
        self.position = 0
        self.nodes = [Node(Kind.RIGHT, 0)]
        self.numbers = List[Number]()
        self.tokens = [Term(Part.MARK)]
        self.stack = [Term(Part.MARK), Term(Part.MARK), Term(Part.MARK), Term(Part.MARK)]
        self.groups = List[WrittenGroup]()
        self.trace = trace
        self.root = 0
        self.part = Part.VERB
        self.error = ""
        self.modifiers = List[_AuthoredModifier]()
        self.limit = self.source.byte_length()
        self.parameter = ""
        self.parameter_used = False
        self.body_modifier = ""
        self.unavailable_modifiers = List[String]()

    def name_at(self, var i: Int) -> String:
        var name = String()
        while _letter(self.byte(i)) or _digit(self.byte(i)) or self.byte(i) == 95:
            name += String(chr(self.byte(i)))
            i += 1
        # Only the library roots extend an ordinary identifier. i., o.,
        # decimal literals and the dot conjunction keep their existing lexer.
        if name == "numpy" or name == "scipy":
            while self.byte(i) == 46 and _letter(self.byte(i + 1)):
                name += "."
                i += 1
                while _letter(self.byte(i)) or _digit(self.byte(i)) or self.byte(i) == 95:
                    name += String(chr(self.byte(i)))
                    i += 1
        return name

    def byte(self, index: Int) -> Int:
        if index < 0 or index >= self.limit:
            return -1
        return Int(self.source.as_bytes()[index])

    def skip(mut self):
        while _space(self.byte(self.position)):
            self.position += 1

    def fail(mut self, position: Int, message: String):
        if self.error == "":
            self.error = "Mojj syntax at byte " + String(position) + ": " + message

    def modifier_index(self, name: String) -> Int:
        for index in range(len(self.modifiers)):
            if self.modifiers[index].name == name:
                return index
        return -1

    def reserved_name(self, name: String) -> Bool:
        if (
            name == "modifier" or name == "is" or name == "axis"
            or name == "group" or name == "end"
        ):
            return True
        var probe = Syntax(name)
        probe.tokenize(False)
        return probe.error == ""

    def declaration_word(mut self) -> String:
        while self.byte(self.position) == 32 or self.byte(self.position) == 9:
            self.position += 1
        if not _letter(self.byte(self.position)):
            return ""
        var word = self.name_at(self.position)
        self.position += word.byte_length()
        return word

    def declarations(mut self):
        self.skip()
        while self.error == "" and self.name_at(self.position) == "modifier":
            var start = self.position
            if len(self.modifiers) >= 8:
                self.fail(start, "at most 8 authored modifiers are supported")
                return
            self.position += 8
            var name = self.declaration_word()
            var name_start = self.position - name.byte_length()
            var parameter = self.declaration_word()
            var parameter_start = self.position - parameter.byte_length()
            var keyword = self.declaration_word()
            if name == "" or parameter == "" or keyword != "is":
                self.fail(start, "expected 'modifier NAME PARAMETER is VERB'")
                return
            if name.find(".") >= 0:
                self.fail(name_start, "qualified definitions are reserved: '" + name + "'")
                return
            if parameter.find(".") >= 0:
                self.fail(parameter_start, "modifier parameter must be a simple name: '" + parameter + "'")
                return
            if self.reserved_name(name):
                self.fail(start, "modifier name collides with a built-in or reserved word")
                return
            if self.modifier_index(name) >= 0:
                self.fail(start, "duplicate modifier declaration '" + name + "'")
                return
            if name == parameter or self.reserved_name(parameter):
                self.fail(start, "modifier parameter must be a distinct unbound name")
                return
            var body_end = self.position
            while self.byte(body_end) != -1 and self.byte(body_end) != 10 and self.byte(body_end) != 13:
                body_end += 1
            var body = Syntax(self.source)
            body.position = self.position
            body.limit = body_end
            body.parameter = parameter
            body.body_modifier = name
            for index in range(len(self.modifiers)):
                body.unavailable_modifiers.append(self.modifiers[index].name)
            body.tokenize(False)
            body.finish()
            if body.error != "":
                self.error = body.error
                return
            if body.part != Part.VERB:
                self.fail(start, "modifier body must produce a verb")
                return
            if not body.parameter_used:
                self.fail(start, "modifier body must use its verb parameter")
                return
            var root = body.root
            self.modifiers.append(
                _AuthoredModifier(name^, body.nodes.copy(), body.numbers.copy(), root)
            )
            self.position = body_end
            self.skip()

    def instantiate(mut self, modifier: Int, operand: Int) -> Int:
        # Template children precede their parents. Map each template node once;
        # every parameter occurrence reuses the existing operand node.
        var number_offset = len(self.numbers)
        for index in range(len(self.modifiers[modifier].numbers)):
            self.numbers.append(self.modifiers[modifier].numbers[index])
        var mapped = List[Int]()
        mapped.append(0)
        for index in range(1, len(self.modifiers[modifier].nodes)):
            var node = self.modifiers[modifier].nodes[index]
            if node.kind == Kind.MODIFIER_PARAMETER:
                mapped.append(operand)
            elif node.kind == Kind.DERIVATIVE:
                # A template's operand is a verb parameter until substitution.
                mapped.append(self.derivative(mapped[node.a], node.position))
            elif node.kind == Kind.LITERAL:
                mapped.append(self.add(
                    node.kind, node.position, node.a + number_offset, node.b, node.c
                ))
            else:
                mapped.append(self.add(
                    node.kind, node.position,
                    mapped[node.a], mapped[node.b], mapped[node.c], node.role,
                ))
        return mapped[self.modifiers[modifier].root]

    def argument_error(self, bad: Int) -> String:
        var leaf = self.nodes[bad]
        var count = "one argument" if leaf.role == WordRole.UNARY else "two arguments"
        return "'" + self.name_at(leaf.position) + "' takes " + count

    def check_argument(mut self, bad: Int):
        if bad != 0:
            self.fail(self.nodes[bad].position, self.argument_error(bad))

    def add(
        mut self, kind: Kind, position: Int, a: Int = 0, b: Int = 0, c: Int = 0,
        role: WordRole = WordRole.SHARED,
    ) -> Int:
        if self.error != "":
            return 0
        if len(self.nodes) > MAX_AST_NODES:  # Index zero is the sentinel.
            self.fail(position, "expression exceeds " + String(MAX_AST_NODES) + " AST nodes")
            return 0
        var depth = 0
        if kind != Kind.LITERAL:
            depth = max(self.nodes[a].depth, max(self.nodes[b].depth, self.nodes[c].depth))
            if a != 0 or b != 0 or c != 0:
                depth += 1
        if depth > MAX_AST_DEPTH:
            self.fail(position, "expression nesting exceeds " + String(MAX_AST_DEPTH) + " levels")
            return 0
        var node = Node(kind, position, a, b, c, depth)
        node.role = role
        # Children precede parents. Summarize both calls once, even for a
        # shared modifier operand. Only diagnose the call actually requested.
        if role == WordRole.UNARY:
            node.bad_dyad = len(self.nodes)
        elif role == WordRole.BINARY:
            node.bad_monad = len(self.nodes)
        elif kind == Kind.MONAD:
            self.check_argument(self.nodes[a].bad_monad)
        elif kind == Kind.DYAD:
            self.check_argument(self.nodes[a].bad_dyad)
        elif kind == Kind.HOOK:
            node.bad_monad = max(self.nodes[a].bad_dyad, self.nodes[b].bad_monad)
            node.bad_dyad = node.bad_monad
        elif kind == Kind.FORK:
            var middle = self.nodes[b].bad_dyad
            node.bad_monad = max(middle, max(self.nodes[a].bad_monad, self.nodes[c].bad_monad))
            node.bad_dyad = max(middle, max(self.nodes[a].bad_dyad, self.nodes[c].bad_dyad))
        elif kind == Kind.COMPOSE or kind == Kind.ATOP:
            node.bad_monad = max(self.nodes[a].bad_monad, self.nodes[b].bad_monad)
            node.bad_dyad = max(self.nodes[a].bad_monad, self.nodes[b].bad_dyad)
        elif kind == Kind.BOND_VERBS:
            node.bad_monad = max(self.nodes[a].bad_monad, self.nodes[b].bad_monad)
            node.bad_dyad = max(self.nodes[a].bad_dyad, self.nodes[b].bad_monad)
        elif kind == Kind.INSERT or kind == Kind.REFLEX or kind == Kind.BIND_RIGHT:
            node.bad_monad = self.nodes[a].bad_dyad
            node.bad_dyad = node.bad_monad
        elif kind == Kind.BIND_LEFT:
            node.bad_monad = self.nodes[b].bad_dyad
            node.bad_dyad = node.bad_monad
        elif kind == Kind.PREFIX or kind == Kind.SUFFIX:
            node.bad_monad = self.nodes[a].bad_monad
            node.bad_dyad = node.bad_monad
        elif kind == Kind.FLOOD:
            node.bad_dyad = max(self.nodes[a].bad_monad, self.nodes[b].bad_monad)
        elif kind == Kind.RANK or (kind == Kind.REPEAT and self.repeat_count(b) > 0):
            node.bad_monad = self.nodes[a].bad_monad
            node.bad_dyad = self.nodes[a].bad_dyad
        self.nodes.append(node)
        return len(self.nodes) - 1

    def verb(mut self, kind: Kind, position: Int, role: WordRole = WordRole.SHARED):
        var node = self.add(kind, position, role=role)
        self.tokens.append(Term(Part.VERB, position, node, kind))

    def derivative_node(mut self, kind: Kind, position: Int, a: Int = 0, b: Int = 0, c: Int = 0) -> Int:
        """Share generated subexpressions without copying their authored trees."""
        for index in range(len(self.nodes)):
            var node = self.nodes[index]
            if node.role == WordRole.SHARED and node.kind == kind and node.a == a and node.b == b and node.c == c:
                return index
        return self.add(kind, position, a, b, c)

    def derivative_literal(mut self, value: Int, position: Int) -> Int:
        for index in range(len(self.numbers)):
            if self.numbers[index].kind != NumberKind.REAL and self.numbers[index].integer == value:
                return self.derivative_node(Kind.LITERAL, position, index, 1)
        var index = len(self.numbers)
        self.numbers.append(Number(NumberKind.INTEGER, value, Float64(value)))
        return self.derivative_node(Kind.LITERAL, position, index, 1)

    def derivative_constant(mut self, value: Int, position: Int) -> Int:
        var noun = self.derivative_literal(value, position)
        return self.derivative_node(Kind.CONSTANT, position, noun)

    def derivative_circle(mut self, selector: Int, position: Int) -> Int:
        var noun = self.derivative_literal(selector, position)
        var circle = self.derivative_node(Kind.CIRCLE, position)
        return self.derivative_node(Kind.BIND_LEFT, position, noun, circle)

    def derivative_error(mut self, node: Node):
        var token = self.name_at(node.position)
        if token == "":
            token = String(chr(self.byte(node.position)))
        self.fail(node.position, "derivative does not support '" + token + "' in this scalar role")

    def derivative_binary(
        mut self, operator: Int, left: Int, right: Int,
        dleft: Int, dright: Int, position: Int,
    ) -> Int:
        var kind = self.nodes[operator].kind
        if kind == Kind.PLUS or kind == Kind.MINUS:
            return self.derivative_node(Kind.FORK, position, dleft, operator, dright)
        if kind == Kind.TIMES:
            var first = self.derivative_node(Kind.FORK, position, dleft, operator, right)
            var second = self.derivative_node(Kind.FORK, position, left, operator, dright)
            var plus = self.derivative_node(Kind.PLUS, position)
            return self.derivative_node(Kind.FORK, position, first, plus, second)
        var unsupported = self.nodes[operator]
        self.derivative_error(unsupported)
        return 0

    def differentiate(mut self, index: Int, mut cache: List[Int]) -> Int:
        if self.error != "":
            return 0
        if cache[index] >= 0:
            return cache[index]
        var node = self.nodes[index]
        var kind = node.kind
        var result = 0
        if (
            kind == Kind.RIGHT or kind == Kind.LEFT or kind == Kind.PLUS
            or kind == Kind.LESS_EQUAL or kind == Kind.GREATER_EQUAL
            or node.role == WordRole.MULTIPLY
        ):
            result = self.derivative_constant(1, node.position)
        elif kind == Kind.MINUS:
            result = self.derivative_constant(-1, node.position)
        elif kind == Kind.DOUBLE:
            result = self.derivative_constant(2, node.position)
        elif kind == Kind.SQUARE:
            var noun = self.derivative_literal(2, node.position)
            var times = self.derivative_node(Kind.TIMES, node.position)
            result = self.derivative_node(Kind.BIND_LEFT, node.position, noun, times)
        elif kind == Kind.CONSTANT:
            var value = self.nodes[node.a]
            if value.kind != Kind.LITERAL or value.b != 1:
                self.derivative_error(value)
            result = self.derivative_constant(0, node.position)
        elif kind == Kind.DERIVATIVE:
            result = self.differentiate(node.a, cache)
        elif kind == Kind.COMPOSE or kind == Kind.ATOP or kind == Kind.BOND_VERBS:
            var outer = self.differentiate(node.a, cache)
            var inner = self.differentiate(node.b, cache)
            var chain = self.derivative_node(Kind.COMPOSE, node.position, outer, node.b)
            var times = self.derivative_node(Kind.TIMES, node.position)
            result = self.derivative_node(Kind.FORK, node.position, chain, times, inner)
        elif kind == Kind.FORK:
            var left = self.differentiate(node.a, cache)
            var right = self.differentiate(node.c, cache)
            result = self.derivative_binary(node.b, node.a, node.c, left, right, node.position)
        elif kind == Kind.HOOK:
            var identity = self.derivative_node(Kind.RIGHT, node.position)
            var one = self.derivative_constant(1, node.position)
            var right = self.differentiate(node.b, cache)
            result = self.derivative_binary(node.a, identity, node.b, one, right, node.position)
        elif kind == Kind.REFLEX:
            var identity = self.derivative_node(Kind.RIGHT, node.position)
            var one = self.derivative_constant(1, node.position)
            result = self.derivative_binary(node.a, identity, identity, one, one, node.position)
        elif kind == Kind.BIND_LEFT or kind == Kind.BIND_RIGHT:
            var noun = self.nodes[node.a if kind == Kind.BIND_LEFT else node.b]
            var operator = self.nodes[node.b if kind == Kind.BIND_LEFT else node.a]
            if noun.kind != Kind.LITERAL or noun.b != 1:
                self.derivative_error(noun)
            elif operator.kind == Kind.PLUS:
                result = self.derivative_constant(1, node.position)
            elif operator.kind == Kind.MINUS:
                result = self.derivative_constant(-1 if kind == Kind.BIND_LEFT else 1, node.position)
            elif operator.kind == Kind.TIMES:
                result = self.derivative_node(Kind.CONSTANT, node.position, node.a if kind == Kind.BIND_LEFT else node.b)
            elif operator.kind == Kind.CIRCLE and kind == Kind.BIND_LEFT:
                var selector = self.numbers[noun.a].real
                if selector == 1:
                    result = self.derivative_circle(2, node.position)
                elif selector == 2:
                    var negate = self.derivative_node(Kind.MINUS, node.position)
                    var sine = self.derivative_circle(1, node.position)
                    result = self.derivative_node(Kind.COMPOSE, node.position, negate, sine)
                elif selector == 7:
                    var one = self.derivative_constant(1, node.position)
                    var square = self.derivative_node(Kind.SQUARE, node.position)
                    var squared = self.derivative_node(Kind.COMPOSE, node.position, square, index)
                    var minus = self.derivative_node(Kind.MINUS, node.position)
                    result = self.derivative_node(Kind.FORK, node.position, one, minus, squared)
                else:
                    self.derivative_error(operator)
            else:
                self.derivative_error(operator)
        elif kind == Kind.SCIENTIFIC_UNARY:
            var word = scientific_name(self.name_at(node.position))
            if word == "numpy_sin":
                result = self.derivative_circle(2, node.position)
            elif word == "numpy_cos":
                var negate = self.derivative_node(Kind.MINUS, node.position)
                var sine = self.derivative_circle(1, node.position)
                result = self.derivative_node(Kind.COMPOSE, node.position, negate, sine)
            elif word == "numpy_tanh":
                var one = self.derivative_constant(1, node.position)
                var square = self.derivative_node(Kind.SQUARE, node.position)
                var squared = self.derivative_node(Kind.COMPOSE, node.position, square, index)
                var minus = self.derivative_node(Kind.MINUS, node.position)
                result = self.derivative_node(Kind.FORK, node.position, one, minus, squared)
            elif word == "numpy_square":
                var noun = self.derivative_literal(2, node.position)
                var times = self.derivative_node(Kind.TIMES, node.position)
                result = self.derivative_node(Kind.BIND_LEFT, node.position, noun, times)
            elif word == "numpy_positive":
                result = self.derivative_constant(1, node.position)
            elif word == "numpy_negative":
                result = self.derivative_constant(-1, node.position)
            else:
                self.derivative_error(node)
        else:
            self.derivative_error(node)
        cache[index] = result
        return result

    def derivative(mut self, operand: Int, position: Int) -> Int:
        if self.parameter != "":
            return self.add(Kind.DERIVATIVE, position, operand)
        self.check_argument(self.nodes[operand].bad_monad)
        var cache = List[Int]()
        for _ in range(len(self.nodes)):
            cache.append(-1)
        var result = self.differentiate(operand, cache)
        return self.add(Kind.DERIVATIVE, position, result)

    def derived[available: Int](mut self, word: String, position: Int) -> Bool:
        # Compile each phrase with just its predecessors in scope. Import
        # one node per template node and retain zero as the missing child.
        comptime for slot in range(available):
            comptime entry = _DERIVED_DEFINITIONS[slot]
            if word == entry.word:
                comptime body = _definition[slot]()
                comptime assert body.error == "", body.error
                comptime assert body.part == Part.VERB
                var base = len(self.nodes) - 1
                var offset = len(self.numbers)
                comptime for i in range(len(body.numbers)):
                    comptime number = body.numbers[i]
                    self.numbers.append(number)
                comptime for i in range(1, len(body.nodes)):
                    comptime node = body.nodes[i]
                    # Scientific registry entries use their original spelling
                    # for dispatch. Re-anchoring would lose that information.
                    comptime assert node.kind not in (
                        Kind.SCIENTIFIC_PREDICATE, Kind.SCIENTIFIC_UNARY,
                        Kind.SCIENTIFIC_REDUCTION, Kind.SCIENTIFIC_DYAD,
                    )
                    comptime if node.kind == Kind.LITERAL:
                        _ = self.add(node.kind, position, offset + node.a, node.b, node.c)
                    else:
                        _ = self.add(
                            node.kind, position,
                            base + node.a if node.a else 0,
                            base + node.b if node.b else 0,
                            base + node.c if node.c else 0,
                            node.role,
                        )
                if self.error == "":
                    self.tokens.append(Term(Part.VERB, position, base + body.root))
                return True
        return False

    def number_start(self) -> Bool:
        var ch = self.byte(self.position)
        return (
            _digit(ch)
            or ch == 95
            or (ch == 46 and _digit(self.byte(self.position + 1)))
        )

    def number(mut self):
        var start = self.position
        var negative = self.byte(self.position) == 95
        if negative:
            self.position += 1
            var next = self.byte(self.position)
            if not _digit(next) and next != 46:
                var infinity = inf[DType.float64]()
                if next == 95:
                    self.position += 1
                    infinity = -infinity
                var after = self.byte(self.position)
                if _letter(after) or _digit(after) or after == 95:
                    self.fail(start, "invalid infinity literal")
                self.numbers.append(Number(NumberKind.REAL, 0, infinity))
                return
        # Accumulate integer magnitudes negatively to include Int.MIN exactly.
        var integer: Int = 0
        var overflow = False
        var digits = 0
        while _digit(self.byte(self.position)):
            var digit = self.byte(self.position) - 48
            if integer < -922337203685477580 or (
                integer == -922337203685477580 and digit > 7 + Int(negative)
            ):
                overflow = True
            if not overflow:
                integer = integer * 10 - digit
            self.position += 1
            digits += 1
        var is_real = False
        var fractional_digits = 0
        if self.byte(self.position) == 46:
            is_real = True
            self.position += 1
            while _digit(self.byte(self.position)):
                fractional_digits += 1
                self.position += 1
                digits += 1
        if digits == 0:
            self.fail(start, "invalid numeric literal")
        var mantissa_end = self.position
        var exponent = 0
        if self.byte(self.position) == 101 or self.byte(self.position) == 69:
            is_real = True
            self.position += 1
            var exponent_negative = (
                self.byte(self.position) == 95 or self.byte(self.position) == 45
            )
            if exponent_negative or self.byte(self.position) == 43:
                self.position += 1
            var exponent_digits = 0
            while _digit(self.byte(self.position)):
                exponent = min(
                    309, exponent * 10 + self.byte(self.position) - 48
                )
                exponent_digits += 1
                self.position += 1
            if exponent_digits == 0 or exponent > 308:
                self.fail(
                    start, "numeric exponent must be between -308 and 308"
                )
            if exponent_negative:
                exponent = -exponent
        if is_real:
            var real = _decimal_float64(
                self.source, start + Int(negative), mantissa_end,
                exponent - fractional_digits,
            )
            if negative:
                real = -real
            if isinf(real):
                self.fail(start, "finite numeric literal exceeds Float64 range")
            self.numbers.append(Number(NumberKind.REAL, 0, real))
        else:
            if overflow:
                self.fail(start, "integer literal exceeds Int64 range")
            if not negative:
                integer = -integer
            var kind = NumberKind.INTEGER
            if integer == 0 or integer == 1:
                kind = NumberKind.BOOLEAN
            self.numbers.append(Number(kind, integer, Float64(integer)))

    def noun(mut self):
        var position = self.position
        var start = len(self.numbers)
        self.number()
        var end = self.position
        self.skip()
        while self.error == "" and self.position > end and self.number_start():
            self.number()
            end = self.position
            self.skip()
        var count = len(self.numbers) - start
        var node = self.add(Kind.LITERAL, position, start, count)
        if count == 1 and self.byte(end) == 58:
            self.position = end + 1
            node = self.add(Kind.CONSTANT, position, node)
            self.tokens.append(Term(Part.VERB, position, node))
        else:
            self.tokens.append(Term(Part.NOUN, position, node))

    def verb_with_axis(mut self, kind: Kind, start: Int):
        self.skip()
        var axis = 0
        if self.name_at(self.position) == "axis":
            self.position += 4
            self.skip()
            var position = self.position
            if not self.number_start():
                self.fail(position, "axis requires an integer literal")
                return
            var index = len(self.numbers)
            self.number()
            if self.error != "":
                return
            if self.numbers[index].kind == NumberKind.REAL:
                self.fail(position, "axis requires an integer literal")
                return
            axis = self.add(Kind.LITERAL, position, index, 1)
        var node = self.add(kind, start, axis)
        self.tokens.append(Term(Part.VERB, start, node, kind))

    def tokenize[available: Int = len(_DERIVED_DEFINITIONS)](mut self, session: Bool):
        var nesting = 0
        while self.error == "":
            self.skip()
            var start = self.position
            var ch = self.byte(start)
            if ch == -1:
                break
            if self.number_start():
                self.noun()
                continue
            self.position += 1
            if (ch == 105 or ch == 111) and self.byte(self.position) == 46:
                self.position += 1
                self.verb(Kind.IOTA if ch == 105 else Kind.CIRCLE, start)
                continue
            if _letter(ch):
                var written = self.name_at(start)
                self.position = start + written.byte_length()
                var word = written
                var operation = scientific_name(written)
                var scientific = operation != written
                if written.find(".") >= 0 and not scientific:
                    self.fail(start, "unknown qualified word '" + written + "'")
                    continue
                if self.parameter != "" and word == self.parameter:
                    var node = self.add(Kind.MODIFIER_PARAMETER, start)
                    self.tokens.append(Term(Part.VERB, start, node))
                    self.parameter_used = True
                    continue
                if self.body_modifier != "" and word == self.body_modifier:
                    self.fail(start, "a modifier body cannot reference itself")
                    continue
                var unavailable = False
                for index in range(len(self.unavailable_modifiers)):
                    if word == self.unavailable_modifiers[index]:
                        unavailable = True
                if unavailable:
                    self.fail(start, "authored modifiers in modifier bodies are not supported")
                    continue
                var modifier = self.modifier_index(word)
                if modifier >= 0:
                    var term = Term(Part.ADVERB, start, kind=Kind.AUTHORED_MODIFIER)
                    term.modifier = modifier
                    self.tokens.append(term)
                    continue
                word = operation
                if scientific:
                    if predicate_index(word) >= 0:
                        self.verb(Kind.SCIENTIFIC_PREDICATE, start)
                        continue
                    if dyad_index(word) >= 0:
                        self.verb(Kind.SCIENTIFIC_DYAD, start)
                        continue
                    var axis_kind = _AxisRegistry.lookup(word)
                    if axis_kind:
                        self.verb_with_axis(axis_kind.value(), start)
                        continue
                    var reduction = reduction_index(word)
                    if reduction >= 0:
                        self.verb_with_axis(Kind.SCIENTIFIC_REDUCTION, start)
                        continue
                if word == "group":
                    ch = 40
                elif word == "end":
                    ch = 41
                elif word == "of":
                    self.tokens.append(
                        Term(Part.CONJUNCTION, start, kind=Kind.COMPOSE)
                    )
                    continue
                elif word == "atop":
                    self.tokens.append(
                        Term(Part.CONJUNCTION, start, kind=Kind.ATOP)
                    )
                    continue
                elif word == "flood":
                    self.tokens.append(
                        Term(Part.CONJUNCTION, start, kind=Kind.FLOOD)
                    )
                    continue
                elif word == "bind":
                    self.tokens.append(
                        Term(Part.CONJUNCTION, start, kind=Kind.BIND)
                    )
                    continue
                elif word == "insert" or word == "table":
                    self.tokens.append(
                        Term(Part.ADVERB, start, kind=Kind.INSERT)
                    )
                    continue
                elif word == "reflex":
                    self.tokens.append(
                        Term(Part.ADVERB, start, kind=Kind.REFLEX)
                    )
                    continue
                elif word == "derivative":
                    self.tokens.append(Term(Part.ADVERB, start, kind=Kind.DERIVATIVE))
                    continue
                elif word == "rank":
                    self.tokens.append(
                        Term(Part.CONJUNCTION, start, kind=Kind.RANK)
                    )
                    continue
                elif word == "repeat":
                    self.tokens.append(
                        Term(Part.CONJUNCTION, start, kind=Kind.REPEAT)
                    )
                    continue
                elif word == "prefix" or word == "infix" or word == "scan":
                    self.tokens.append(
                        Term(Part.ADVERB, start, kind=Kind.PREFIX)
                    )
                    continue
                elif word == "suffix" or word == "outfix":
                    self.tokens.append(
                        Term(Part.ADVERB, start, kind=Kind.SUFFIX)
                    )
                    continue
                elif self.derived[available](word, start):
                    continue
                else:
                    var kind = Kind.RIGHT
                    var role = WordRole.SHARED
                    if word == "identity" or word == "right":
                        kind = Kind.RIGHT
                    elif word == "left":
                        kind = Kind.LEFT
                    elif word == "plus":
                        kind = Kind.PLUS
                    elif word == "minus" or word == "negate":
                        kind = Kind.MINUS
                        role = WordRole.UNARY if word == "negate" else WordRole.SHARED
                    elif scientific and word == "numpy_add":
                        kind = Kind.NUMPY_ADD
                    elif scientific and word == "numpy_correlate":
                        kind = Kind.NUMPY_CORRELATE
                    elif scientific and word == "numpy_fliplr":
                        kind = Kind.NUMPY_FLIPLR
                    elif scientific and word == "numpy_transpose":
                        kind = Kind.NUMPY_TRANSPOSE
                    elif scientific and word == "numpy_take":
                        kind = Kind.NUMPY_TAKE
                    elif scientific and word == "numpy_take_along_axis":
                        kind = Kind.NUMPY_TAKE_ALONG_AXIS
                    elif scientific and word == "numpy_flipud":
                        kind = Kind.NUMPY_FLIPUD
                    elif scientific and word == "numpy_gradient":
                        kind = Kind.NUMPY_GRADIENT
                    elif scientific and word == "numpy_searchsorted":
                        kind = Kind.NUMPY_SEARCHSORTED
                    elif scientific and word == "numpy_convolve":
                        kind = Kind.NUMPY_CONVOLVE
                    elif scientific and word == "numpy_subtract":
                        kind = Kind.NUMPY_SUBTRACT
                    elif scientific and word == "numpy_multiply":
                        kind = Kind.NUMPY_MULTIPLY
                    elif scientific and word == "numpy_divide":
                        kind = Kind.NUMPY_DIVIDE
                    elif word == "diagonal":
                        kind = Kind.DIAGONAL
                    elif word == "matmul":
                        kind = Kind.MATMUL
                    elif word == "solve":
                        kind = Kind.SOLVE
                    elif word == "times" or word == "sign":
                        kind = Kind.TIMES
                        role = WordRole.MULTIPLY if word == "times" else WordRole.UNARY
                    elif word == "divide":
                        kind = Kind.DIVIDE
                    elif word == "square" or word == "nand":
                        kind = Kind.SQUARE
                        role = WordRole.UNARY if word == "square" else WordRole.BINARY
                    elif word == "double" or word == "nor":
                        kind = Kind.DOUBLE
                        role = WordRole.UNARY if word == "double" else WordRole.BINARY
                    elif word == "sqrt" or word == "root":
                        kind = Kind.SQRT
                        role = WordRole.UNARY if word == "sqrt" else WordRole.SHARED
                    elif word == "tally" or word == "copy" or word == "filter":
                        kind = Kind.TALLY
                        role = WordRole.UNARY if word == "tally" else WordRole.BINARY
                    elif word == "cap":
                        kind = Kind.CAP
                    elif word == "equal" or word == "eq":
                        kind = Kind.EQUAL
                    elif word == "unequal" or word == "ne":
                        kind = Kind.UNEQUAL
                    elif word == "less" or word == "lt":
                        kind = Kind.LESS
                    elif word == "greater" or word == "gt":
                        kind = Kind.GREATER
                    elif (
                        word == "less_equal"
                        or word == "decrement"
                        or word == "le"
                    ):
                        kind = Kind.LESS_EQUAL
                        role = WordRole.UNARY if word == "decrement" else WordRole.BINARY
                    elif (
                        word == "greater_equal"
                        or word == "increment"
                        or word == "ge"
                    ):
                        kind = Kind.GREATER_EQUAL
                        role = WordRole.UNARY if word == "increment" else WordRole.BINARY
                    elif word == "match" or word == "halve":
                        kind = Kind.MATCH_HALVE
                        role = WordRole.UNARY if word == "halve" else WordRole.BINARY
                    elif word == "complement" or word == "not":
                        kind = Kind.COMPLEMENT
                    elif word == "or":
                        kind = Kind.OR
                    elif word == "and":
                        kind = Kind.AND
                    elif word == "floor" or word == "min" or word == "minimum":
                        kind = Kind.FLOOR_MIN
                        role = WordRole.UNARY if word == "floor" else WordRole.BINARY
                    elif (
                        word == "ceiling"
                        or word == "ceil"
                        or word == "max"
                        or word == "maximum"
                    ):
                        kind = Kind.CEILING_MAX
                        role = WordRole.UNARY if word == "ceiling" or word == "ceil" else WordRole.BINARY
                    elif word == "abs" or word == "residue":
                        kind = Kind.MAGNITUDE_RESIDUE
                        role = WordRole.UNARY if word == "abs" else WordRole.BINARY
                    elif word == "power" or word == "pow":
                        kind = Kind.POWER
                    elif word == "logarithm" or word == "log":
                        kind = Kind.LOGARITHM
                    elif word == "circle":
                        kind = Kind.CIRCLE
                    elif word == "shape" or word == "reshape":
                        kind = Kind.SHAPE_RESHAPE
                        role = WordRole.UNARY if word == "shape" else WordRole.BINARY
                    elif word == "iota":
                        kind = Kind.IOTA
                    elif word == "ravel" or word == "append":
                        kind = Kind.RAVEL_APPEND
                        role = WordRole.UNARY if word == "ravel" else WordRole.BINARY
                    elif word == "stitch":
                        kind = Kind.STITCH
                    elif word == "laminate":
                        kind = Kind.LAMINATE
                    elif word == "gather":
                        kind = Kind.GATHER
                    elif word == "head" or word == "take":
                        kind = Kind.HEAD
                        role = WordRole.UNARY if word == "head" else WordRole.BINARY
                    elif word == "tail":
                        kind = Kind.TAIL
                    elif word == "drop" or word == "behead":
                        kind = Kind.DROP
                        role = WordRole.UNARY if word == "behead" else WordRole.BINARY
                    elif word == "curtail":
                        kind = Kind.CURTAIL
                    elif word == "reverse" or word == "rotate":
                        kind = Kind.REVERSE_ROTATE
                        role = WordRole.UNARY if word == "reverse" else WordRole.BINARY
                    elif word == "transpose":
                        kind = Kind.TRANSPOSE
                    elif scientific and UnaryRegistry.index(word) >= 0:
                        kind = Kind.SCIENTIFIC_UNARY
                    elif session:
                        var node = self.add(Kind.NAME, start)
                        self.tokens.append(Term(Part.NOUN, start, node))
                        continue
                    else:
                        if self.body_modifier != "":
                            self.fail(start, "unknown or captured name '" + word + "' in modifier body")
                        else:
                            self.fail(start, "unknown word '" + word + "'")
                    self.verb(kind, start, role)
                    continue
            if ch == 40 or ch == 41:
                var part = Part.OPEN
                if ch == 40:
                    nesting += 1
                    if nesting > MAX_AST_DEPTH:
                        self.fail(start, "expression nesting exceeds " + String(MAX_AST_DEPTH) + " levels")
                else:
                    part = Part.CLOSE
                    nesting -= 1
                    if nesting < 0:
                        self.fail(start, "unexpected closing group")
                self.tokens.append(Term(part, start))
            elif ch == 64:
                var kind = Kind.ATOP
                if self.byte(self.position) == 58:
                    kind = Kind.COMPOSE
                    self.position += 1
                self.tokens.append(Term(Part.CONJUNCTION, start, kind=kind))
            elif ch == 38:
                self.tokens.append(
                    Term(Part.CONJUNCTION, start, kind=Kind.BIND)
                )
            elif ch == 47:
                self.tokens.append(Term(Part.ADVERB, start, kind=Kind.INSERT))
            elif ch == 92:
                var kind = Kind.PREFIX
                if self.byte(self.position) == 46:
                    self.position += 1
                    kind = Kind.SUFFIX
                self.tokens.append(Term(Part.ADVERB, start, kind=kind))
            elif ch == 34:
                self.tokens.append(
                    Term(Part.CONJUNCTION, start, kind=Kind.RANK)
                )
            elif ch == 94 and self.byte(self.position) == 58:
                self.position += 1
                self.tokens.append(
                    Term(Part.CONJUNCTION, start, kind=Kind.REPEAT)
                )
            elif ch == 46:
                self.tokens.append(Term(Part.CONJUNCTION, start, kind=Kind.DOT))
            elif ch == 126 and self.byte(self.position) != 58:
                self.tokens.append(Term(Part.ADVERB, start, kind=Kind.REFLEX))
            else:
                var kind = Kind.RIGHT
                var colon = self.byte(self.position) == 58
                var dot = self.byte(self.position) == 46
                if ch == 43:
                    kind = Kind.PLUS
                    if colon:
                        kind = Kind.DOUBLE
                        self.position += 1
                    elif dot:
                        kind = Kind.OR
                        self.position += 1
                elif ch == 45:
                    kind = Kind.MINUS
                    if colon:
                        kind = Kind.MATCH_HALVE
                        self.position += 1
                    elif dot:
                        kind = Kind.COMPLEMENT
                        self.position += 1
                elif ch == 42:
                    kind = Kind.TIMES
                    if colon:
                        kind = Kind.SQUARE
                        self.position += 1
                    elif dot:
                        kind = Kind.AND
                        self.position += 1
                elif ch == 37:
                    kind = Kind.DIVIDE
                    if colon:
                        kind = Kind.SQRT
                        self.position += 1
                elif ch == 35:
                    kind = Kind.TALLY
                elif ch == 91:
                    kind = Kind.LEFT
                    if colon:
                        kind = Kind.CAP
                        self.position += 1
                elif ch == 93:
                    kind = Kind.RIGHT
                elif ch == 61:
                    kind = Kind.EQUAL
                elif ch == 126:
                    kind = Kind.UNEQUAL
                    self.position += 1
                elif ch == 60:
                    kind = Kind.LESS
                    if colon:
                        kind = Kind.LESS_EQUAL
                        self.position += 1
                    elif dot:
                        kind = Kind.FLOOR_MIN
                        self.position += 1
                elif ch == 62:
                    kind = Kind.GREATER
                    if colon:
                        kind = Kind.GREATER_EQUAL
                        self.position += 1
                    elif dot:
                        kind = Kind.CEILING_MAX
                        self.position += 1
                elif ch == 124:
                    kind = Kind.MAGNITUDE_RESIDUE
                    if dot:
                        kind = Kind.REVERSE_ROTATE
                        self.position += 1
                    elif colon:
                        kind = Kind.TRANSPOSE
                        self.position += 1
                elif ch == 36:
                    kind = Kind.SHAPE_RESHAPE
                elif ch == 44:
                    kind = Kind.RAVEL_APPEND
                    if dot:
                        kind = Kind.STITCH
                        self.position += 1
                    elif colon:
                        kind = Kind.LAMINATE
                        self.position += 1
                elif ch == 123:
                    kind = Kind.GATHER
                    if dot:
                        kind = Kind.HEAD
                        self.position += 1
                    elif colon:
                        kind = Kind.TAIL
                        self.position += 1
                elif ch == 125 and (dot or colon):
                    kind = Kind.DROP if dot else Kind.CURTAIL
                    self.position += 1
                elif ch == 94:
                    kind = Kind.POWER
                    if dot:
                        kind = Kind.LOGARITHM
                        self.position += 1
                else:
                    self.fail(start, "unsupported token")
                self.verb(kind, start)
        if nesting != 0:
            self.fail(self.position, "unclosed group")

    def top(self, offset: Int) -> Term:
        return self.stack[len(self.stack) - 1 - offset]

    def replace(
        mut self, offset: Int, count: Int, var result: Term,
        written: Optional[GroupKind] = None,
    ):
        var next = List[Term]()
        var first = len(self.stack) - offset - count
        var last = len(self.stack) - offset
        if self.trace:
            # Stack order is the reverse of source order.
            result.start = self.stack[last - 1].start
            result.end = self.stack[first].end
            if written:
                self.groups.append(WrittenGroup(written.value(), result.start, result.end))
        for index in range(len(self.stack)):
            if index == first:
                next.append(result)
            if index < first or index >= last:
                next.append(self.stack[index])
        self.stack = next^

    def is_cap(self, term: Term) -> Bool:
        return term.part == Part.VERB and self.nodes[term.node].kind == Kind.CAP

    def valid_rank_operand(self, term: Term) -> Bool:
        if term.part != Part.NOUN:
            return False
        var literal = self.nodes[term.node]
        if literal.kind != Kind.LITERAL or literal.b < 1 or literal.b > 3:
            return False
        for index in range(literal.b):
            var number = self.numbers[literal.a + index]
            if number.kind != NumberKind.REAL or isinf(number.real):
                continue
            var nearest = round(number.real)
            if not (
                nearest >= Float64(Int.MIN)
                and nearest < Float64(Int.MAX)
                and tolerant_equal(nearest, number.real)
            ):
                return False
        return True

    def rank_value(self, literal_node: Int, slot: Int) -> Int:
        # Unselected lowering candidates have no rank literal.
        var literal = self.nodes[literal_node]
        if literal.kind != Kind.LITERAL or literal.b < 1 or literal.b > 3:
            return 0
        var index = slot
        if literal.b == 1:
            index = 0
        elif literal.b == 2:
            index = 0 if slot == 1 else 1
        var number = self.numbers[literal.a + index]
        if number.kind != NumberKind.REAL:
            return number.integer
        if isinf(number.real):
            return Int.MAX if number.real > 0.0 else Int.MIN
        var nearest = round(number.real)
        if nearest >= Float64(Int.MIN) and nearest < Float64(Int.MAX):
            return Int(nearest)
        return 0

    def repeat_count(self, literal_node: Int) -> Int:
        var literal = self.nodes[literal_node]
        if literal.kind == Kind.LITERAL and literal.b == 1:
            var number = self.numbers[literal.a]
            if number.kind != NumberKind.REAL:
                return number.integer
        return -1

    def supported_dot(self, left: Term, right: Term) -> Bool:
        if left.part != Part.VERB or right.part != Part.VERB:
            return False
        var reduction = self.nodes[left.node]
        return (
            reduction.kind == Kind.INSERT
            and self.nodes[reduction.a].kind == Kind.PLUS
            and self.nodes[right.node].kind == Kind.TIMES
            and self.nodes[right.node].role != WordRole.UNARY
        )

    def reduce_once(mut self) -> Bool:
        var p = self.top(0)
        var q = self.top(1)
        var r = self.top(2)
        var s = self.top(3)
        # Rule order is significant: these are the retained rows of J's table.
        if _edge(p.part) and q.part == Part.VERB and r.part == Part.NOUN:
            if self.is_cap(q):
                self.fail(
                    q.position,
                    "cap is only supported as the left verb of a fork",
                )
            var node = self.add(Kind.MONAD, q.position, q.node, r.node)
            self.replace(1, 2, Term(Part.NOUN, q.position, node), GroupKind.MONAD)
        elif (
            _edge_avn(p.part)
            and q.part == Part.VERB
            and r.part == Part.VERB
            and s.part == Part.NOUN
        ):
            if self.is_cap(r):
                self.fail(
                    r.position,
                    "cap is only supported as the left verb of a fork",
                )
            var node = self.add(Kind.MONAD, r.position, r.node, s.node)
            self.replace(2, 2, Term(Part.NOUN, r.position, node), GroupKind.MONAD)
        elif (
            _edge_avn(p.part)
            and q.part == Part.NOUN
            and r.part == Part.VERB
            and s.part == Part.NOUN
        ):
            if self.is_cap(r):
                self.fail(
                    r.position,
                    "cap is only supported as the left verb of a fork",
                )
            var node = self.add(Kind.DYAD, r.position, r.node, q.node, s.node)
            self.replace(1, 3, Term(Part.NOUN, r.position, node), GroupKind.DYAD)
        elif (
            (
                _edge_avn(p.part)
                # Authored postfix syntax binds its immediate verb operand
                # before surrounding composition; existing J adverbs retain
                # the original parse-table edge rule.
                or (p.part == Part.CONJUNCTION and r.kind in (
                    Kind.AUTHORED_MODIFIER, Kind.DERIVATIVE, Kind.FORMAL,
                ))
            )
            and _vn(q.part) and r.part == Part.ADVERB
        ):
            if q.part != Part.VERB or self.is_cap(q):
                if r.kind == Kind.AUTHORED_MODIFIER:
                    self.fail(r.position, "authored modifier requires a verb operand")
                elif r.kind == Kind.DERIVATIVE:
                    self.fail(r.position, "derivative requires a verb operand")
                elif r.kind == Kind.FORMAL:
                    self.fail(r.position, "calculus modifier requires a verb operand")
                elif r.kind == Kind.INSERT:
                    self.fail(r.position, "insertion requires a supported verb")
                elif r.kind == Kind.REFLEX:
                    self.fail(r.position, "reflex requires a supported verb")
                else:
                    self.fail(
                        r.position, "prefix or suffix requires a supported verb"
                    )
            var node: Int
            if r.kind == Kind.AUTHORED_MODIFIER:
                node = self.instantiate(r.modifier, q.node)
            elif r.kind == Kind.DERIVATIVE:
                node = self.derivative(q.node, r.position)
            elif r.kind == Kind.FORMAL:
                # Keep the optional coordinate literal with the verb it modifies.
                node = self.add(r.kind, r.position, q.node, r.node)
            else:
                node = self.add(r.kind, r.position, q.node)
            self.replace(1, 2, Term(Part.VERB, r.position, node), GroupKind.DERIVED_VERB)
        elif (
            _edge_avn(p.part)
            and _vn(q.part)
            and r.part == Part.CONJUNCTION
            and _vn(s.part)
        ):
            var kind = r.kind
            if kind == Kind.BIND:
                if q.part == Part.NOUN and s.part == Part.VERB:
                    kind = Kind.BIND_LEFT
                elif q.part == Part.VERB and s.part == Part.NOUN:
                    kind = Kind.BIND_RIGHT
                elif q.part == Part.VERB and s.part == Part.VERB:
                    kind = Kind.BOND_VERBS
                else:
                    self.fail(r.position, "bond requires at least one verb")
            elif kind == Kind.RANK:
                if q.part != Part.VERB or not self.valid_rank_operand(s):
                    self.fail(
                        r.position,
                        (
                            "rank requires a verb and one to three integer rank"
                            " literals"
                        ),
                    )
            elif kind == Kind.REPEAT:
                var count = self.repeat_count(s.node)
                if q.part != Part.VERB or count < 0 or count > MAX_REPEAT_COUNT:
                    self.fail(
                        r.position,
                        "repeat requires a verb and a nonnegative integer literal"
                        " count at most " + String(MAX_REPEAT_COUNT),
                    )
            elif kind == Kind.DOT:
                if not self.supported_dot(q, s):
                    self.fail(
                        r.position,
                        "dot requires +/ on the left and * on the right",
                    )
            elif q.part != Part.VERB or s.part != Part.VERB:
                if kind == Kind.FLOOD:
                    self.fail(r.position, "flood requires two policy verbs")
                elif kind == Kind.COLLECT:
                    self.fail(r.position, "collect requires two verbs")
                else:
                    self.fail(r.position, "composition requires two verbs")
            if self.is_cap(q) or self.is_cap(s):
                self.fail(
                    r.position,
                    "cap is only supported as the left verb of a fork",
                )
            var node = self.add(kind, r.position, q.node, s.node)
            self.replace(1, 3, Term(Part.VERB, r.position, node), GroupKind.DERIVED_VERB)
        elif (
            _edge_avn(p.part)
            and _vn(q.part)
            and r.part == Part.VERB
            and s.part == Part.VERB
        ):
            var node: Int
            if self.is_cap(r) or self.is_cap(s):
                self.fail(
                    r.position,
                    "cap is only supported as the left verb of a fork",
                )
            if self.is_cap(q):
                node = self.add(Kind.COMPOSE, q.position, r.node, s.node)
            else:
                var left = q.node
                if q.part == Part.NOUN:
                    left = self.add(Kind.CONSTANT, q.position, q.node)
                node = self.add(Kind.FORK, q.position, left, r.node, s.node)
            self.replace(1, 3, Term(Part.VERB, q.position, node), GroupKind.FORK)
        elif _edge(p.part) and q.part == Part.VERB and r.part == Part.VERB:
            if self.is_cap(q) or self.is_cap(r):
                self.fail(
                    q.position,
                    "cap is only supported as the left verb of a fork",
                )
            var node = self.add(Kind.HOOK, q.position, q.node, r.node)
            self.replace(1, 2, Term(Part.VERB, q.position, node), GroupKind.HOOK)
        elif p.part == Part.OPEN and _vn(q.part) and r.part == Part.CLOSE:
            self.replace(0, 3, q)
        else:
            return False
        return True

    def parse(mut self, session: Bool = False):
        if self.source.byte_length() > 512:
            self.fail(512, "expression exceeds 512 ASCII bytes")
            return
        for index in range(self.source.byte_length()):
            if self.byte(index) > 127:
                self.fail(index, "only ASCII syntax is supported")
                return
        self.declarations()
        if self.error != "":
            return
        self.tokenize(session)
        self.finish()

    def finish(mut self):
        if len(self.tokens) == 1:
            self.fail(self.position, "expected an expression")
        if self.trace:
            # The scanner sometimes consumes trailing whitespace (e.g. after
            # a numeric vector). Exclude it from the written token extent.
            var end = self.limit
            for i in reversed(range(1, len(self.tokens))):
                while end > self.tokens[i].position and _space(self.byte(end - 1)):
                    end -= 1
                self.tokens[i].end = end
                end = self.tokens[i].position
        var next = len(self.tokens) - 1
        while self.error == "":
            if self.reduce_once():
                continue
            if next < 0:
                break
            self.stack.append(self.tokens[next])
            next -= 1
        if self.error != "":
            return
        if len(self.stack) != 6 or self.top(0).part != Part.MARK or not _vn(self.top(1).part):
            self.fail(self.top(1).position, "incomplete or unsupported J phrase")
            return
        var result = self.top(1)
        if self.is_cap(result):
            self.fail(result.position, "cap is only supported as the left verb of a fork")
            return
        self.root = result.node
        self.part = result.part


def _definition[slot: Int]() -> Syntax:
    comptime entry = _DERIVED_DEFINITIONS[slot]
    var body = Syntax(String(entry.phrase))
    body.tokenize[slot](False)
    body.finish()
    return body^


def parse(var source: String, session: Bool = False, trace: Bool = False) -> Syntax:
    var result = Syntax(source^, trace)
    result.parse(session)
    return result^
