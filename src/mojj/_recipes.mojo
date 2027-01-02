"""Closed, point-free definitions with checked native implementations."""

from std.collections import List
from std.memory import bitcast
from ._predicate_words import predicate_index
from ._scientific_names import scientific_name
from ._syntax import Kind, MAX_AST_DEPTH, NumberKind, Syntax, WordRole, parse


def _forwards_axis(kind: Kind) -> Bool:
    """Pass an optional axis to the reductions in a defining phrase."""
    return kind in (
        Kind.NUMPY_STD, Kind.NUMPY_MAX, Kind.SCIENTIFIC_REDUCTION,
        Kind.SCIPY_INTEGRATE_TRAPEZOID,
    )


struct _Recipe(ImplicitlyCopyable):
    var call: Kind
    var word: StringSlice[ImmStaticOrigin]
    var phrase: StringSlice[ImmStaticOrigin]
    var definition: Bool
    var int64_only: Bool
    var whole_input_only: Bool

    def __init__(
        out self, call: Kind, word: StringSlice[ImmStaticOrigin], phrase: StringSlice[ImmStaticOrigin],
        *, definition: Bool = False, int64_only: Bool = False, whole_input_only: Bool = False,
    ):
        self.call = call
        self.word = word
        self.phrase = phrase
        self.definition = definition
        self.int64_only = int64_only
        self.whole_input_only = whole_input_only

    def target_kind(self) -> Kind:
        var target = parse(String(self.word))
        return target.nodes[target.root].kind

    def forwards_axis(self) -> Bool:
        return not self.whole_input_only and _forwards_axis(self.target_kind())

    def uses_integer_atoms(self) -> Bool:
        return self.target_kind() in (Kind.NUMPY_SUM, Kind.NUMPY_PROD, Kind.NUMPY_CUMSUM, Kind.NUMPY_CUMPROD)

    def uses_float_sign(self) -> Bool:
        return self.word == _SIGN_BIT.word

    def reflects_integers(self) -> Bool:
        return self.word == _PLUS.word and self.phrase == _PLUS.integral_phrase.value()

    def wraps_square(self) -> Bool:
        return self.word == "numpy.square"

    def difference_op(self) -> Kind:
        """The middle verb determines which dtypes can use numpy.diff."""
        var pattern = parse(String(self.phrase))
        var fork = pattern.nodes[pattern.nodes[pattern.root].a]
        return pattern.nodes[fork.b].kind

    def uses_panels(self) -> Bool:
        return self.target_kind() in (
            Kind.NUMPY_TRAPEZOID, Kind.SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID,
        )


struct _Body(ImplicitlyCopyable):
    """One valence's reference meaning, independent of any reverse substitution."""
    var word: StringSlice[ImmStaticOrigin]
    var phrase: StringSlice[ImmStaticOrigin]
    # With typed alternatives the main phrase handles Float64. The named
    # word supplies validation and, for arithmetic pairs, broadcasting.
    var integral_phrase: Optional[StringSlice[ImmStaticOrigin]]
    # A separate Bool phrase can avoid widening a Boolean mask to Int64.
    var boolean_phrase: Optional[StringSlice[ImmStaticOrigin]]
    # Ordinary verbs share a distinct kind between their glyph and name.
    # Scientific verbs share kinds, so look them up by spelling instead.
    var ordinary: Optional[Kind]
    var call: Kind

    def recipe(self) -> _Recipe:
        return _Recipe(self.call, self.word, self.phrase, whole_input_only=self.whole_input_only())

    def whole_input_only(self) -> Bool:
        # These phrases require the default axis behavior of the name.
        return (self.word == _FLIP_ALL.word or self.word == _ALL.word
                or self.word == _COUNT_NONZERO.word or self.word == _NANMIN.word
                or self.word == _DIFF.word or self.word == _MIN.word
                or self.word == _TRAPEZOID.word
                or self.word == _MEAN.word or self.word == _VAR.word)

    def paired_bits(self) -> Bool:
        return (self.call == Kind.DYAD and self.ordinary
                and self.ordinary.value() in (Kind.AND, Kind.SQUARE, Kind.OR, Kind.DOUBLE))

    def __init__(
        out self, word: StringSlice[ImmStaticOrigin], phrase: StringSlice[ImmStaticOrigin],
        ordinary: Optional[Kind] = None, *, call: Kind = Kind.MONAD,
        integral_phrase: Optional[StringSlice[ImmStaticOrigin]] = None,
        boolean_phrase: Optional[StringSlice[ImmStaticOrigin]] = None,
    ):
        self.word = word
        self.phrase = phrase
        self.integral_phrase = integral_phrase
        self.boolean_phrase = boolean_phrase
        self.ordinary = ordinary
        self.call = call


# Reflection c(x) = -1 - x maps both endpoints into range.
# c(c(x) - y) therefore checks overflow exactly where x + y would.
comptime _PLUS = _Body(
    "plus", "left minus (negate of right)", Kind.PLUS, call=Kind.DYAD,
    integral_phrase=StringSlice("(_1 bind minus) of (((_1 bind minus) of left) minus right)"),
)
comptime _ABSOLUTE = _Body(
    "numpy.absolute", "numpy.copysign bind 1.0",
    integral_phrase=StringSlice("right numpy.multiply sign"),
    boolean_phrase=StringSlice("right"),
)
comptime _EQUAL = _Body(
    "equal", "(less nor greater) and (and bind ((less bind _) or (0 bind less)))",
    Kind.EQUAL, call=Kind.DYAD,
)
comptime _SIGN_BIT = _Body(
    "numpy.signbit", "(less bind 0.0) of (1.0 bind numpy.copysign)",
    integral_phrase=StringSlice("less bind 0"),
)
comptime _LOG_EXPIT = _Body(
    "scipy.special.log_expit",
    "(numpy.minimum bind (negate 0.0)) minus "
    + "(numpy.log1p of numpy.exp of numpy.negative of numpy.absolute)",
)

comptime _PANELS = "halve of (behead plus curtail)"
comptime _MEAN = _Body("numpy.mean", "numpy.sum divide (tally of ravel)")
comptime _VAR = _Body("numpy.var", "numpy.mean of square of (right minus numpy.mean)")
comptime _TRAPEZOID = _Body("numpy.trapezoid", "(numpy.sum of (" + _PANELS + ")) rank 1")
comptime _NUMERIC_DIFF = "(behead minus curtail) rank 1"
comptime _DIFF = _Body(
    "numpy.diff", _NUMERIC_DIFF, integral_phrase=StringSlice(_NUMERIC_DIFF),
    boolean_phrase=StringSlice("(behead unequal curtail) rank 1"),
)
comptime _IS_NAN = _Body("numpy.isnan", "unequal reflex")
# Ordinary min takes the right operand on ties. Reducing the signs
# separately makes negative zero win in either order.
comptime _MIN = _Body(
    "numpy.min", "((min insert) numpy.copysign ((min insert) of (1.0 bind numpy.copysign))) of ravel",
)
comptime _NANMIN = _Body(
    "numpy.nanmin",
    "((numpy.all of numpy.isnan) gather ((numpy.min of ((numpy.isnan gather (append bind _)) rank 0)) append numpy.min)) of ravel",
)
comptime _COUNT_NONZERO = _Body("numpy.count_nonzero", "(plus bind 0) of sum of (unequal bind 0) of ravel")
comptime _ALL = _Body("numpy.all", "(and insert) of (unequal bind 0) of ravel")
comptime _IS_ZERO = _Body("numpy.logical_not", "equal bind 0")
comptime _POS_INF = _Body("numpy.isposinf", "equal bind _")
comptime _NEG_INF = _Body("numpy.isneginf", "equal bind (negate _)")
comptime _NEG_INF_LITERAL = _Body("numpy.isneginf", "equal bind __")
comptime _IS_INF = _Body("numpy.isinf", "numpy.isposinf or numpy.isneginf")
comptime _IS_FINITE = _Recipe(Kind.MONAD, "numpy.isfinite", "numpy.isinf nor numpy.isnan", definition=True)
comptime _HEAD = _Body("head", "(0 bind gather) of (1 bind take)", Kind.HEAD)
comptime _TAIL = _Body("tail", "(0 bind gather) of (_1 bind take)", Kind.TAIL)
# Shift each count by one axis width toward zero. Where the sign changes,
# take the remainder from the opposite end. Never form abs(Int.MIN).
comptime _DROP_WIDTHS = "increment of ((tally of left) take (decrement of shape of right))"
comptime _DROP_DIRECTION = "decrement of double of numpy.signbit of left"
comptime _DROP_SHIFTED = "(left plus ((" + _DROP_DIRECTION + ") times (" + _DROP_WIDTHS + ")))"
comptime _DROP_CROSSED = "(left (unequal bind numpy.signbit) " + _DROP_SHIFTED + ")"
comptime _DROP_RETAINED = "(" + _DROP_SHIFTED + " times " + _DROP_CROSSED + ")"
comptime _DROP = _Body("drop", _DROP_RETAINED + " take right", Kind.DROP, call=Kind.DYAD)


# Broadcast each side without changing its bits, then reduce each pair.
comptime _BROADCAST_LEFT = "numpy.copysign numpy.copysign left"
comptime _PAIR_MIN = "(numpy.min of append) rank 0"
comptime _MINIMUM = _Body(
    "numpy.minimum",
    "(" + _BROADCAST_LEFT + ") (" + _PAIR_MIN + ") ((" + _BROADCAST_LEFT + ") reflex)",
    call=Kind.DYAD,
)


comptime _FLIP_ALL = _Body("numpy.flip", "shape reshape (reverse of ravel)")
comptime _JOIN_ROWS = _Body("stitch", "append rank _1", Kind.STITCH, call=Kind.DYAD)
comptime _STACK = _Body(
    "laminate", "append bind ((((reshape bind 1) of (0 bind less) of tally of shape) append shape) reshape ravel)",
    Kind.LAMINATE, call=Kind.DYAD,
)


# Grow consecutive numbers from min(extent, -1). Drop the seed and
# take absolute values to read a negative axis in descending order.
comptime _GROW = "right append (increment of tail of right)"
comptime _SLOTS = "(reshape bind 0) of numpy.absolute"
comptime _DIGITS = (
    "numpy.absolute of behead of ((" + _GROW + ") insert) of ((" + _SLOTS + ") append (min bind _1))"
)
comptime _EXTEND_GRID = "ravel of ((((" + _DIGITS + ") of left) times (tally of right)) (plus table) right)"
comptime _OFFSETS = "((" + _EXTEND_GRID + ") insert) of (append bind 0) of ravel"
comptime _IOTA = _Body("iota", "(numpy.absolute of ravel) reshape (" + _OFFSETS + ")", Kind.IOTA)


# Negate just the leading extent. A signed iota produces one index per
# atom, even when an enormous leading dimension precedes an empty axis.
comptime _LEADING_REVERSE = _Body(
    "reverse", "shape reshape ((ravel of iota of ((negate of tally) append (behead of shape))) gather ravel)",
    Kind.REVERSE_ROTATE,
)


# A new axis of width w puts digit d at source address d + w * old.
comptime _ADD_AXIS = "(iota of left) (plus table) times"
comptime _WIDTHS = "(append bind 0) of reverse of shape"
comptime _TRANSPOSE = _Body(
    "transpose", "(((" + _ADD_AXIS + ") insert) of (" + _WIDTHS + ")) gather ravel",
    Kind.TRANSPOSE,
)


# Each entry covers one call form. The other valence and a verb's ranks
# still come from its written phrase.
comptime _RECIPES = List[_Recipe]([
    _IS_FINITE,
    _Recipe(Kind.MONAD, "numpy.isneginf", "numpy.isinf and numpy.signbit"),
    _Recipe(Kind.MONAD, "numpy.isposinf", "numpy.isinf and (numpy.logical_not of numpy.signbit)"),
    _Recipe(Kind.MONAD, "scipy.special.expit", "numpy.reciprocal of increment of numpy.exp of numpy.negative", definition=True),
    _Recipe(Kind.MONAD, "numpy.std", "numpy.sqrt of numpy.var", definition=True),
    _Recipe(Kind.MONAD, "numpy.any", "numpy.logical_not of numpy.all of numpy.logical_not", definition=True),
    _Recipe(Kind.MONAD, "numpy.all", "numpy.logical_not of numpy.any of numpy.logical_not"),
    _Recipe(Kind.MONAD, "numpy.count_nonzero", "numpy.sum of numpy.logical_not of numpy.logical_not"),
    _Recipe(Kind.MONAD, "numpy.max", "numpy.negative of numpy.min of numpy.negative", definition=True),
    _Recipe(Kind.MONAD, _TRAPEZOID.word, "numpy.sum of " + _PANELS),
    _Recipe(Kind.MONAD, "scipy.integrate.cumulative_trapezoid", "numpy.cumsum of " + _PANELS),
    _Recipe(Kind.DYAD, "numpy.searchsorted", "(plus insert) of (plus bind 0) of (less insert)"),
    _Recipe(Kind.DYAD, "numpy.maximum",
            "numpy.negative of ((numpy.negative of left) numpy.minimum (numpy.negative of right))", definition=True),
    _Recipe(Kind.DYAD, "numpy.take", "right gather (ravel of left)", definition=True),
    _Recipe(Kind.DYAD, "copy",
            "((plus insert of ((plus insert prefix) (less_equal table) (iota of (plus insert)))) of left) gather right"),
    _FLIP_ALL.recipe(),
    _Recipe(Kind.MONAD, "numpy.sum",
            "(numpy.add insert) of (append bind 0) of ((plus bind 0) of ravel)"),
    _Recipe(Kind.MONAD, "numpy.prod",
            "(numpy.multiply insert) of (append bind 1) of ((plus bind 0) of ravel)"),
    _Recipe(Kind.MONAD, "numpy.cumsum",
            "(((numpy.add insert) of (append bind 0) of ((plus bind 0) of ravel)) prefix) of ravel"),
    _Recipe(Kind.MONAD, "numpy.cumprod",
            "(((numpy.multiply insert) of (append bind 1) of ((plus bind 0) of ravel)) prefix) of ravel"),
    _Recipe(Kind.MONAD, "numpy.deg2rad", "times bind 0.017453292519943295", definition=True),
    _Recipe(Kind.MONAD, "numpy.rad2deg", "times bind 57.29577951308232", definition=True),
    _Recipe(Kind.MONAD, "ravel", "ravel of laminate"),
    _LEADING_REVERSE.recipe(),
    _Recipe(Kind.MONAD, "numpy.nanmax", "numpy.negative of numpy.nanmin of numpy.negative", definition=True),
    _Recipe(Kind.MONAD, "numpy.ptp", "numpy.max minus numpy.min", definition=True),
    _HEAD.recipe(),
    _TAIL.recipe(),
    _Recipe(Kind.MONAD, "scipy.special.softplus", "numpy.negative of scipy.special.log_expit of numpy.negative", definition=True),
    _Recipe(Kind.MONAD, "numpy.square", "numpy.multiply reflex", definition=True),
    _JOIN_ROWS.recipe(),
    _STACK.recipe(),
    _IS_NAN.recipe(),
    _IS_ZERO.recipe(),
    _POS_INF.recipe(),
    _NEG_INF_LITERAL.recipe(),
    _IS_INF.recipe(),
    _SIGN_BIT.recipe(),
    _Recipe(Kind.DYAD, _EQUAL.word, "(less nor greater) and (and bind ((less bind _) or (__ bind less)))"),
    _ABSOLUTE.recipe(),
    _Recipe(Kind.MONAD, _ABSOLUTE.word, "right numpy.multiply ((gather bind 1 _1) of (less bind 0))", int64_only=True),
    _Recipe(Kind.MONAD, _ABSOLUTE.word, _ABSOLUTE.integral_phrase.value(), int64_only=True),
    _MINIMUM.recipe(),
    _ALL.recipe(),
    _COUNT_NONZERO.recipe(),
    _NANMIN.recipe(),
    _LOG_EXPIT.recipe(),
    _DIFF.recipe(),
    _Recipe(Kind.MONAD, _DIFF.word, _DIFF.boolean_phrase.value(), whole_input_only=True),
    _Recipe(Kind.MONAD, _DIFF.word, "(behead numpy.subtract curtail) rank 1", whole_input_only=True),
    _MIN.recipe(),
    _NEG_INF.recipe(),
    _EQUAL.recipe(),
    _TRAPEZOID.recipe(),
    _MEAN.recipe(),
    _VAR.recipe(),
    _Recipe(Kind.DYAD, _PLUS.word, _PLUS.integral_phrase.value()),
    _PLUS.recipe(),
    _TRANSPOSE.recipe(),
    _IOTA.recipe(),
])


def _bodies(recipes: List[_Recipe]) -> List[_Body]:
    var result = List[_Body]()
    result.append(_Body(
        "negate", "right numpy.copysign ((0 bind minus) of (1.0 bind numpy.copysign))",
        Kind.MINUS, integral_phrase=StringSlice("0 bind minus"),
    ))
    result.append(_PLUS)
    result.append(_Body("increment", "plus bind 1", Kind.GREATER_EQUAL))
    result.append(_Body("decrement", "minus bind 1", Kind.LESS_EQUAL))
    result.append(_Body("double", "plus reflex", Kind.DOUBLE))
    result.append(_Body("square", "times reflex", Kind.SQUARE))
    result.append(_Body("halve", "divide bind (1 plus 1)", Kind.MATCH_HALVE))
    # On the two validated bits, "less bind 1" flips its argument.
    result.append(_Body("and", "((less bind 1) of left) less right", Kind.AND, call=Kind.DYAD))
    result.append(_Body("nand", "(less bind 1) of and", Kind.SQUARE, call=Kind.DYAD))
    result.append(_Body("or", "nand bind (less bind 1)", Kind.OR, call=Kind.DYAD))
    result.append(_Body("nor", "(less bind 1) of or", Kind.DOUBLE, call=Kind.DYAD))
    # Reverse both orders before taking the minimum, then reverse back.
    # Reflection in -1/2 keeps both Int64 endpoints representable.
    result.append(_Body(
        "max", "negate of ((negate of left) min (negate of right))", Kind.CEILING_MAX, call=Kind.DYAD,
        integral_phrase=StringSlice("(_1 bind minus) of (((_1 bind minus) of left) min ((_1 bind minus) of right))"),
        boolean_phrase=StringSlice("or"),
    ))
    result.append(_Body("greater", "less reflex", Kind.GREATER, call=Kind.DYAD))
    result.append(_EQUAL)
    result.append(_Body("unequal", "(less bind 1) of equal", Kind.UNEQUAL, call=Kind.DYAD))
    result.append(_Body("less_equal", "less or equal", Kind.LESS_EQUAL, call=Kind.DYAD))
    result.append(_Body("greater_equal", "less_equal reflex", Kind.GREATER_EQUAL, call=Kind.DYAD))
    result.append(_IS_NAN)
    result.append(_IS_ZERO)
    result.append(_POS_INF)
    result.append(_Body("divide", "1 bind divide", Kind.DIVIDE))
    result.append(_NEG_INF)
    result.append(_IS_INF)
    result.append(_Body("numpy.reciprocal", "divide"))
    result.append(_Body(
        "numpy.add", "plus", call=Kind.DYAD,
        integral_phrase=StringSlice("plus"), boolean_phrase=StringSlice("or"),
    ))
    result.append(_Body("numpy.subtract", "minus", call=Kind.DYAD))
    result.append(_Body("numpy.divide", "divide", call=Kind.DYAD))
    result.append(_Body(
        "numpy.multiply", "times", call=Kind.DYAD,
        integral_phrase=StringSlice("times"), boolean_phrase=StringSlice("and"),
    ))
    result.append(_Body("numpy.negative", "negate", integral_phrase=StringSlice("numpy.multiply bind _1")))
    comptime sign = "(unequal bind 0) minus (double of (less bind 0))"
    result.append(_Body(
        "sign", "(plus bind 0.0) of (" + sign + ")", Kind.TIMES,
        integral_phrase=StringSlice(sign),
    ))
    result.append(_ABSOLUTE)
    result.append(_Body("numpy.ceil", "negate of numpy.floor of negate", integral_phrase=StringSlice("right")))
    result.append(_Body(
        "numpy.trunc", "(numpy.floor of numpy.absolute) numpy.copysign right",
        integral_phrase=StringSlice("right"),
    ))
    result.append(_SIGN_BIT)
    result.append(_MIN)
    result.append(_MINIMUM)
    result.append(_ALL)
    result.append(_COUNT_NONZERO)
    result.append(_NANMIN)
    result.append(_LOG_EXPIT)
    result.append(_HEAD)
    result.append(_TAIL)
    result.append(_Body("times", "1 bind times", Kind.TIMES))
    result.append(_Body("tally", "head of (append bind 1) of shape", Kind.TALLY))
    # The default standard deviation uses variance, which uses mean.
    result.append(_MEAN)
    result.append(_VAR)
    for entry in recipes:
        if entry.definition:
            result.append(_Body(entry.word, entry.phrase, call=entry.call))
    result.append(_DROP)
    result.append(_Body("behead", "1 bind drop", Kind.DROP))
    result.append(_Body("curtail", "_1 bind drop", Kind.CURTAIL))
    result.append(_Body("laminate", "((1 bind append) of shape) reshape ravel", Kind.LAMINATE))
    result.append(_Body("stitch", "(tally append ((times insert) of behead of shape)) reshape ravel", Kind.STITCH))
    result.append(_IOTA)
    # The signed first axis supplies the indices in reverse order.
    result.append(_LEADING_REVERSE)
    result.append(_FLIP_ALL)
    result.append(_JOIN_ROWS)
    result.append(_STACK)
    result.append(_TRANSPOSE)
    result.append(_Body("numpy.transpose", "transpose"))
    result.append(_Body("numpy.flipud", "reverse"))
    result.append(_Body("numpy.fliplr", "reverse rank _1"))
    result.append(_Body(
        "numpy.sign", "((numpy.isnan or numpy.logical_not) gather (sign append right)) rank 0",
        integral_phrase=StringSlice("sign"),
    ))
    result.append(_Body("numpy.angle", "(numpy.isnan gather (((gather bind 0.0 3.141592653589793) of numpy.signbit) append right)) rank 0"))
    result.append(_Body("numpy.imag", "shape reshape (head of (0 bind take) of ravel)"))
    # These names share a projection. Each name keeps its own input checks.
    result.append(_Body("plus", "right", Kind.PLUS))
    result.append(_Body("numpy.real", "right"))
    result.append(_Body("numpy.positive", "right"))
    result.append(_Body("numpy.conjugate", "right"))
    result.append(_Body("scipy.special.cbrt", "numpy.cbrt"))
    result.append(_Body("scipy.special.log1p", "numpy.log1p"))
    result.append(_Body("scipy.special.i0", "numpy.i0"))
    result.append(_TRAPEZOID)
    result.append(_Body("scipy.integrate.trapezoid", _TRAPEZOID.word))
    result.append(_DIFF)
    return result^


comptime _BODIES = _bodies(_RECIPES)


def _recipe_reduction(ast: Syntax, index: Int) -> Int:
    """Find a reduction that can forward its axis to the recipe."""
    var node = ast.nodes[index]
    if node.kind == Kind.FORK:
        # Only a fork of two direct reductions (ptp) exposes an axis.
        # Nested reductions such as the all-NaN test stay local.
        if ast.nodes[node.a].kind.accepts_axis() and ast.nodes[node.c].kind.accepts_axis():
            return node.a
        return -1
    if node.kind == Kind.COMPOSE:
        var left = _recipe_reduction(ast, node.a)
        if left >= 0:
            return left
        return _recipe_reduction(ast, node.b)
    return index if node.kind.accepts_axis() else -1


def _recipe_axis(ast: Syntax, index: Int) -> Optional[Int]:
    var reduction = _recipe_reduction(ast, index)
    if reduction >= 0:
        var operand = ast.nodes[reduction].a
        if operand:
            return ast.numbers[ast.nodes[operand].a].integer
    return None


def _collect_stages(pattern: Syntax, index: Int, mut stages: List[Int]):
    var node = pattern.nodes[index]
    if node.kind == Kind.COMPOSE:
        _collect_stages(pattern, node.a, stages)
        _collect_stages(pattern, node.b, stages)
    else:
        stages.append(index)


def _recipe_stages(pattern: Syntax) -> List[Int]:
    var stages = List[Int]()
    _collect_stages(pattern, pattern.root, stages)
    return stages^


def _matches_recipe(ast: Syntax, index: Int, pattern: Syntax, root: Int) -> Bool:
    var actual = ast.nodes[index]
    var expected = pattern.nodes[root]
    if actual.kind != expected.kind or actual.role != expected.role:
        return False
    if expected.kind in (Kind.INSERT, Kind.PREFIX, Kind.REFLEX):
        return _matches_recipe(ast, actual.a, pattern, expected.a)
    # A closed noun such as (negate 0.0) must match both verb and input.
    if expected.kind in (Kind.BIND_LEFT, Kind.BIND_RIGHT, Kind.BOND_VERBS, Kind.RANK, Kind.MONAD):
        return (_matches_recipe(ast, actual.a, pattern, expected.a)
                and _matches_recipe(ast, actual.b, pattern, expected.b))
    if expected.kind == Kind.LITERAL:
        # Match the entire literal, including each atom's kind and sign of zero.
        if actual.b != expected.b:
            return False
        for i in range(expected.b):
            var x = ast.numbers[actual.a + i]
            var y = pattern.numbers[expected.a + i]
            if x.kind != y.kind:
                return False
            if x.kind == NumberKind.REAL:
                if bitcast[DType.uint64](x.real) != bitcast[DType.uint64](y.real):
                    return False
            elif x.integer != y.integer:
                return False
        return True
    if expected.kind == Kind.COMPOSE or expected.kind == Kind.FORK:
        if not (_matches_recipe(ast, actual.a, pattern, expected.a)
                and _matches_recipe(ast, actual.b, pattern, expected.b)):
            return False
        if expected.kind == Kind.COMPOSE:
            return True
        if not _matches_recipe(ast, actual.c, pattern, expected.c):
            return False
        # Both arms of an extrema fork must select the same lanes.
        if pattern.nodes[expected.a].kind.accepts_axis():
            return _recipe_axis(ast, actual.a) == _recipe_axis(ast, actual.c)
        return True
    # Forward the optional axis. Generic reductions must still match by name.
    if expected.kind in (
        Kind.NUMPY_VAR, Kind.NUMPY_SUM, Kind.NUMPY_CUMSUM, Kind.SCIENTIFIC_REDUCTION, Kind.NUMPY_MIN, Kind.NUMPY_MAX,
    ):
        # Only a reduction exposed by the pattern may forward an axis.
        # A min inside the rank-zero pair operation must use the whole pair.
        if actual.a and _recipe_reduction(pattern, pattern.root) < 0:
            return False
        return ast.name_at(actual.position) == pattern.name_at(expected.position)
    # Other leaves are named and unmodified. Scientific words
    # share a kind, so compare their complete spellings as well.
    if expected.kind in (
        Kind.SCIENTIFIC_PREDICATE, Kind.SCIENTIFIC_UNARY, Kind.GREATER_EQUAL, Kind.DOUBLE, Kind.AND, Kind.MINUS,
        Kind.MATCH_HALVE, Kind.DROP, Kind.PLUS, Kind.TIMES, Kind.CURTAIL, Kind.LESS, Kind.LESS_EQUAL, Kind.IOTA,
        Kind.LEFT, Kind.RIGHT, Kind.SCIENTIFIC_DYAD, Kind.GATHER, Kind.HEAD, Kind.TAIL, Kind.RAVEL_APPEND, Kind.LAMINATE,
        Kind.SHAPE_RESHAPE, Kind.REVERSE_ROTATE, Kind.TALLY, Kind.NUMPY_ADD, Kind.NUMPY_SUBTRACT, Kind.NUMPY_MULTIPLY,
        Kind.EQUAL, Kind.UNEQUAL, Kind.OR, Kind.GREATER, Kind.FLOOR_MIN,
        # Both means in a centered variance must be unmodified.
        Kind.DIVIDE, Kind.SQUARE, Kind.NUMPY_MEAN,
    ):
        return (
            actual.a == 0 and actual.b == 0 and actual.c == 0
            and ast.name_at(actual.position) == pattern.name_at(expected.position)
        )
    return False


def _matches_mask(ast: Syntax, index: Int, pattern: Syntax, root: Int) -> Bool:
    # Each classifier in these two forks may be named or written out.
    # Descend through the expected gates only. No candidate tree is expanded.
    var actual = ast.nodes[index]
    var expected = pattern.nodes[root]
    if expected.kind == Kind.FORK:
        return (actual.kind == Kind.FORK and actual.role == expected.role
                and _matches_recipe(ast, actual.b, pattern, expected.b)
                and _matches_mask(ast, actual.a, pattern, expected.a)
                and _matches_mask(ast, actual.c, pattern, expected.c))
    if expected.kind != Kind.SCIENTIFIC_PREDICATE or actual.kind == expected.kind:
        return _matches_recipe(ast, index, pattern, root)
    # Only isinf introduces another fork. Its two arms bottom out in
    # bound comparisons, and the other possible leaf is unequal reflex.
    var word = pattern.name_at(expected.position)
    comptime parts = List[_Body]([_IS_INF, _POS_INF, _NEG_INF, _NEG_INF_LITERAL, _IS_NAN])
    comptime for i in range(len(parts)):
        comptime body = parts[i]
        if word == body.word:
            var expansion = parse(String(body.phrase))
            if _matches_mask(ast, index, expansion, expansion.root):
                return True
    return False


def _consume_stages(
    ast: Syntax, index: Int, pattern: Syntax, stages: List[Int], mut cursor: Int,
) -> Bool:
    # Only whole-result composition is associative. Match everything else
    # structurally, including forks, argument roles and scientific names.
    if cursor == len(stages):
        return False
    var node = ast.nodes[index]
    if node.kind == Kind.COMPOSE:
        return (_consume_stages(ast, node.a, pattern, stages, cursor)
                and _consume_stages(ast, node.b, pattern, stages, cursor))
    if not _matches_recipe(ast, index, pattern, stages[cursor]):
        return False
    cursor += 1
    return True


def _match_calls(
    ast: Syntax, var call: Int, pattern: Syntax, stages: List[Int], valence: Kind,
) -> Int:
    # A nested call can already contain a composed suffix. Every iteration
    # consumes at least one stage of this fixed recipe, even on shared trees.
    var cursor = 0
    while ast.nodes[call].kind in (Kind.MONAD, Kind.DYAD):
        var node = ast.nodes[call]
        var verb = ast.nodes[node.a]
        if (verb.bad_monad if node.kind == Kind.MONAD else verb.bad_dyad):
            return 0
        if not _consume_stages(ast, node.a, pattern, stages, cursor):
            return 0
        if cursor == len(stages):
            return call if node.kind == valence else 0
        # Only the innermost verb may receive both arguments.
        if node.kind == Kind.DYAD:
            return 0
        call = node.b
    return 0


def _first_stage(ast: Syntax, var index: Int) -> Int:
    while ast.nodes[index].kind == Kind.COMPOSE:
        index = ast.nodes[index].a
    return index


# The first word is only a lookup key. A hit still has to match the
# complete tree, including argument roles, axes and literal bindings.
def _head_name(ast: Syntax, var index: Int) -> String:
    while ast.nodes[index].kind in (
        Kind.COMPOSE, Kind.FORK, Kind.INSERT, Kind.PREFIX, Kind.REFLEX,
        Kind.BIND_LEFT, Kind.BIND_RIGHT, Kind.BOND_VERBS, Kind.RANK,
    ):
        index = ast.nodes[index].a
    return ast.name_at(ast.nodes[index].position)


struct _RecipeKey[index: Int]:
    """Read lookup keys from the registered phrase once at compile time."""
    comptime pattern = parse(String(_RECIPES[Self.index].phrase))
    comptime root = Self.pattern.nodes[Self.pattern.root].kind
    comptime word = _head_name(Self.pattern, Self.pattern.root)


def _admits_stage(entry: _Recipe, pattern: Syntax, ast: Syntax, first: Int) -> Bool:
    # An exposed panel reduction must have no axis. A rank node's first
    # child is its verb, whose nested reductions are checked structurally.
    var node = ast.nodes[first]
    return pattern.error == "" and not (node.kind.accepts_axis() and node.a and entry.uses_panels())


struct _Pattern:
    var recipe: Int
    var tree: Syntax
    var stages: List[Int]

    def __init__(out self, index: Int, phrase: StringSlice[ImmStaticOrigin]):
        self.recipe = index
        self.tree = parse(String(phrase))
        self.stages = _recipe_stages(self.tree)


struct _Patterns:
    """A lowering pass parses a candidate only on its first head-word hit."""
    var seen: List[_Pattern]

    def __init__(out self):
        self.seen = List[_Pattern]()

    def get(mut self, index: Int, phrase: StringSlice[ImmStaticOrigin]) -> ref[self.seen[0]] _Pattern:
        for j in range(len(self.seen)):
            if self.seen[j].recipe == index:
                return self.seen[j]
        self.seen.append(_Pattern(index, phrase))
        return self.seen[len(self.seen) - 1]


def _recipe_call_end(ast: Syntax, index: Int, mut patterns: _Patterns) -> Int:
    """Return the innermost call of a complete recipe, or zero on a miss."""
    var first = _first_stage(ast, ast.nodes[index].a)
    var name = _head_name(ast, first)
    comptime for i in range(len(_RECIPES)):
        comptime entry = _RECIPES[i]
        comptime if _RecipeKey[i].root == Kind.COMPOSE:
            if name == materialize[_RecipeKey[i].word]():
                ref candidate = patterns.get(i, entry.phrase)
                ref pattern = candidate.tree
                if _admits_stage(entry, pattern, ast, first):
                    var end = _match_calls(ast, index, pattern, candidate.stages, entry.call)
                    if end:
                        return end
    return 0


def _recipe_index(ast: Syntax, index: Int, call: Kind = Kind.MONAD) -> Int:
    var node = ast.nodes[index]
    if ast.error or node.kind not in (
        Kind.FORK, Kind.COMPOSE, Kind.BIND_RIGHT, Kind.REFLEX, Kind.BOND_VERBS, Kind.RANK,
    ):
        return -1
    if (node.bad_dyad if call == Kind.DYAD else node.bad_monad):
        return -1
    var first = _first_stage(ast, index)
    var name = _head_name(ast, first)
    comptime for i in range(len(_RECIPES)):
        comptime entry = _RECIPES[i]
        # A written-out left arm can change the first word. Use the
        # middle verb as the lookup key for the two classifier forks.
        comptime if entry.word == _IS_INF.word or entry.word == _IS_FINITE.word:
            comptime gate = Kind.OR if entry.word == _IS_INF.word else Kind.DOUBLE
            if (call == entry.call and node.kind == Kind.FORK
                and ast.nodes[node.b].kind == gate):
                var pattern = parse(String(entry.phrase))
                if _matches_mask(ast, index, pattern, pattern.root):
                    return i
        else:
            if (call == entry.call and node.kind == _RecipeKey[i].root
                and name == materialize[_RecipeKey[i].word]()):
                var pattern = parse(String(entry.phrase))
                if _admits_stage(entry, pattern, ast, first):
                    var cursor = 0
                    var stages = _recipe_stages(pattern)
                    if (_consume_stages(ast, index, pattern, stages, cursor)
                        and cursor == len(stages)):
                        return i
    return -1


# A recipe spanning an "of" boundary must have at least one stage
# on each side. One extra stage tells us if a larger context remains.
comptime _MAX_RECIPE_STAGES = 4


def _edge(ast: Syntax, index: Int, outer: Bool, mut stages: List[Int], depth: Int = 0):
    if len(stages) == _MAX_RECIPE_STAGES:
        return
    var n = ast.nodes[index]
    # Even two adjacent stages can meet at the bottom of a skewed tree.
    # Follow source-depth paths, leaving deeper compiler-built chunks opaque.
    if n.kind != Kind.COMPOSE or depth == MAX_AST_DEPTH:
        stages.append(index)
        return
    _edge(ast, n.b if outer else n.a, outer, stages, depth + 1)
    _edge(ast, n.a if outer else n.b, outer, stages, depth + 1)


def _recipe_span(
    ast: Syntax, outer: List[Int], inner: List[Int], mut patterns: _Patterns,
) -> Tuple[Int, Int]:
    # Both lists start at the join. Return how many stages match on each side.
    for left in range(1, min(len(outer) + 1, _MAX_RECIPE_STAGES)):
        var first = outer[left - 1]
        if ast.nodes[first].kind == Kind.COMPOSE:
            break
        var name = _head_name(ast, first)
        comptime for i in range(len(_RECIPES)):
            comptime entry = _RECIPES[i]
            comptime if _RecipeKey[i].root != Kind.COMPOSE:
                continue
            if name != materialize[_RecipeKey[i].word]():
                continue
            ref candidate = patterns.get(i, entry.phrase)
            ref pattern = candidate.tree
            if not _admits_stage(entry, pattern, ast, first):
                continue
            ref stages = candidate.stages
            var right = len(stages) - left
            if right < 1 or right > len(inner):
                continue
            if left == len(outer) and right == len(inner):
                continue  # Already exposed as the entire expression.
            if entry.call == Kind.DYAD and right != len(inner):
                continue  # Only the innermost verb can receive both arguments.
            var matched = True
            for k in range(len(stages)):
                var actual = outer[left - 1 - k] if k < left else inner[k - left]
                if not _matches_recipe(ast, actual, pattern, stages[k]):
                    matched = False
                    break
            if matched:
                return (left, right)
    return (0, 0)


def _definition_index(
    ast: Syntax, index: Int, call: Kind = Kind.MONAD, *, inherited_axis: Bool = False,
) -> Int:
    """A word has at most one executable body for each valence."""
    var node = ast.nodes[index]
    if (node.bad_monad if call == Kind.MONAD else node.bad_dyad):
        return -1
    var name = String()
    if node.kind in (
        Kind.SCIENTIFIC_PREDICATE, Kind.SCIENTIFIC_UNARY, Kind.SCIENTIFIC_DYAD,
        Kind.NUMPY_MEAN, Kind.NUMPY_VAR, Kind.NUMPY_STD,
        Kind.NUMPY_ADD, Kind.NUMPY_SUBTRACT, Kind.NUMPY_MULTIPLY, Kind.NUMPY_DIVIDE,
        Kind.NUMPY_MIN, Kind.NUMPY_MAX, Kind.SCIENTIFIC_REDUCTION,
        Kind.NUMPY_TRANSPOSE, Kind.NUMPY_FLIP, Kind.NUMPY_FLIPUD, Kind.NUMPY_FLIPLR,
        Kind.NUMPY_TRAPEZOID, Kind.SCIPY_INTEGRATE_TRAPEZOID, Kind.NUMPY_TAKE, Kind.NUMPY_DIFF,
    ):
        name = ast.name_at(node.position)
    comptime for i in range(len(_BODIES)):
        comptime entry = _BODIES[i]
        comptime if entry.ordinary:
            if call == entry.call and node.kind == entry.ordinary.value():
                # The glyph * and the word sign share a monad. English
                # times uses multiplication even with just one argument.
                comptime if entry.ordinary.value() == Kind.TIMES and entry.call == Kind.MONAD:
                    if (node.role == WordRole.MULTIPLY) == (entry.word == "times"):
                        return i
                else:
                    return i
        else:
            if call == entry.call and name == entry.word:
                comptime if entry.whole_input_only():
                    if node.a != 0 or inherited_axis:
                        return -1
                return i
    return -1


def _collect_bound_noun(ast: Syntax, index: Int, mut dependencies: List[Int]) -> Bool:
    """A fixed argument may call earlier words on closed noun expressions."""
    var n = ast.nodes[index]
    if n.kind == Kind.LITERAL:
        return True
    if n.kind == Kind.MONAD or n.kind == Kind.DYAD:
        return (_collect_body(ast, n.a, n.kind, dependencies)
                and _collect_bound_noun(ast, n.b, dependencies)
                and (n.kind == Kind.MONAD or _collect_bound_noun(ast, n.c, dependencies)))
    return False


def _collect_body(ast: Syntax, index: Int, call: Kind, mut dependencies: List[Int]) -> Bool:
    """Follow actual calls, including the middle dyad of a monadic fork."""
    var n = ast.nodes[index]
    if n.kind == Kind.COMPOSE or n.kind == Kind.ATOP:
        return (_collect_body(ast, n.a, Kind.MONAD, dependencies)
                and _collect_body(ast, n.b, call, dependencies))
    if n.kind == Kind.FORK:
        return (_collect_body(ast, n.a, call, dependencies)
                and _collect_body(ast, n.b, Kind.DYAD, dependencies)
                and _collect_body(ast, n.c, call, dependencies))
    if n.kind == Kind.BOND_VERBS:
        return (_collect_body(ast, n.a, call, dependencies)
                and _collect_body(ast, n.b, Kind.MONAD, dependencies))
    if n.kind == Kind.REFLEX or n.kind == Kind.INSERT:
        return _collect_body(ast, n.a, Kind.DYAD, dependencies)
    if n.kind == Kind.BIND_LEFT or n.kind == Kind.BIND_RIGHT:
        var left = n.kind == Kind.BIND_LEFT
        return (call == Kind.MONAD and _collect_bound_noun(ast, n.a if left else n.b, dependencies)
                and _collect_body(ast, n.b if left else n.a, Kind.DYAD, dependencies))
    if n.kind == Kind.RANK:
        return (ast.nodes[n.b].kind == Kind.LITERAL
                and _collect_body(ast, n.a, call, dependencies))
    if n.a or n.b or n.c or n.kind == Kind.LITERAL:
        return False
    var child = _definition_index(ast, index, call)
    if child >= 0:
        dependencies.append(child)
    return True


def _ordered_body(ast: Syntax, index: Int, call: Kind = Kind.MONAD) -> Bool:
    # Only earlier definitions may be used. In particular, any and all
    # can both be fast paths but cannot both define one another.
    var dependencies = List[Int]()
    if not _collect_body(ast, ast.root, call, dependencies):
        return False
    for child in dependencies:
        if child >= index:
            return False
    return True


def _recipe_predicate(index: Int) -> Int:
    """Only total classifiers may feed a fused truth reduction."""
    comptime for i in range(len(_RECIPES)):
        comptime entry = _RECIPES[i]
        comptime predicate = predicate_index(scientific_name(String(entry.word)))
        if i == index:
            return predicate
    return -1
