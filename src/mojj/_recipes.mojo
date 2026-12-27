"""Closed, point-free definitions with checked native implementations."""

from std.collections import List
from ._predicate_words import predicate_index
from ._scientific_names import scientific_name
from ._syntax import Kind, Syntax, parse


@fieldwise_init
struct _Recipe(ImplicitlyCopyable):
    var word: StringSlice[ImmStaticOrigin]
    var phrase: StringSlice[ImmStaticOrigin]

    def target_kind(self) -> Kind:
        var target = parse(String(self.word))
        return target.nodes[target.root].kind


# Each entry is an agreement about a monadic call. Neither the dyadic
# meaning nor the rank of a fork can be inferred from this table.
comptime _RECIPES = List[_Recipe]([
    _Recipe("numpy.isfinite", "numpy.isinf nor numpy.isnan"),
    _Recipe("numpy.isneginf", "numpy.isinf and numpy.signbit"),
    _Recipe("numpy.isposinf", "numpy.isinf and (numpy.logical_not of numpy.signbit)"),
    _Recipe("scipy.special.expit", "numpy.reciprocal of increment of numpy.exp of numpy.negative"),
    _Recipe("numpy.std", "numpy.sqrt of numpy.var"),
])


def _matches_recipe(ast: Syntax, index: Int, pattern: Syntax, root: Int) -> Bool:
    var actual = ast.nodes[index]
    var expected = pattern.nodes[root]
    if actual.kind != expected.kind or actual.role != expected.role:
        return False
    if expected.kind == Kind.COMPOSE or expected.kind == Kind.FORK:
        return (
            _matches_recipe(ast, actual.a, pattern, expected.a)
            and _matches_recipe(ast, actual.b, pattern, expected.b)
            and (expected.kind == Kind.COMPOSE
                 or _matches_recipe(ast, actual.c, pattern, expected.c))
        )
    # Variance may carry a signed axis. The std implementation receives
    # it unchanged, including invalid axes that must raise an error.
    if expected.kind == Kind.NUMPY_VAR:
        return True
    # Other leaves are named and unmodified. Scientific words
    # share a kind, so compare their complete spellings as well.
    if expected.kind in (
        Kind.SCIENTIFIC_PREDICATE, Kind.SCIENTIFIC_UNARY, Kind.GREATER_EQUAL, Kind.DOUBLE, Kind.AND,
    ):
        return (
            actual.a == 0 and actual.b == 0 and actual.c == 0
            and ast.name_at(actual.position) == pattern.name_at(expected.position)
        )
    return False


def _recipe_index(ast: Syntax, index: Int) -> Int:
    var node = ast.nodes[index]
    if ast.error or node.bad_monad or node.kind not in (Kind.FORK, Kind.COMPOSE):
        return -1
    comptime for i in range(len(_RECIPES)):
        comptime pattern = parse(String(_RECIPES[i].phrase))
        comptime assert pattern.error == ""
        if _matches_recipe(ast, index, materialize[pattern](), pattern.root):
            return i
    return -1


def _recipe_predicate(index: Int) -> Int:
    """Only total classifiers may feed a fused truth reduction."""
    comptime for i in range(len(_RECIPES)):
        comptime entry = _RECIPES[i]
        comptime if entry.target_kind() == Kind.SCIENTIFIC_PREDICATE:
            comptime predicate = predicate_index(scientific_name(String(entry.word)))
            comptime assert predicate >= 0
            if i == index:
                return predicate
    return -1
