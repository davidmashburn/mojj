"""Compare checked recipes with their full, unoptimized trees."""

from std.collections import List
from std.memory import bitcast
from std.sys.compile import get_defined_string
from std.testing import assert_equal
import mojj as jj
from mojj.arrays import RavelAppend
from mojj._mapped_numpy_truth import _composed_truth_kind
from mojj.numpy_truth import _Truth
from mojj._recipes import _BODIES, _Patterns, _recipe_call_end, _recipe_span
from mojj._recipes import _MAX_RECIPE_STAGES, _recipe_stages, _RECIPES, _RecipeKey, _head_name, _recipe_index, _recipe_predicate
from mojj._session import Session
from mojj._optimizer import _Syntax, _lower
from mojj._syntax import Kind, parse
from mojj.strings import _Verb, _copy_input, _insertion_input, _panel_input
from test_arithmetic_bodies import same_storage
from test_reference_expr import compare, compare_session, compare_session_error, same
from test_composed_folds import compare_dyad, compare_error, diagnostic


comptime ALL_BY_INSERT = "(and insert) of (unequal bind 0) of ravel"
comptime SIGNED_MINIMUM = "((min insert) numpy.copysign ((min insert) of (1.0 bind numpy.copysign))) of ravel"
comptime SKIP_MINIMUM = "((numpy.all of numpy.isnan) gather ((numpy.min of ((numpy.isnan gather (append bind _)) rank 0)) append numpy.min)) of ravel"
comptime COUNT_BY_INSERT = "(plus bind 0) of sum of (unequal bind 0) of ravel"
comptime PAIR_MINIMUM = "(numpy.copysign numpy.copysign left) ((numpy.min of append) rank 0) ((numpy.copysign numpy.copysign left) reflex)"
comptime MAXIMUM = "numpy.negative of ((numpy.negative of left) numpy.minimum (numpy.negative of right))"
comptime COPY_ITEMS = "((plus insert of ((plus insert prefix) (less_equal table) (iota of (plus insert)))) of left) gather right"
comptime INTEGER_SUM = "(numpy.add insert) of (append bind 0) of ((plus bind 0) of ravel)"
comptime INTEGER_PRODUCT = "(numpy.multiply insert) of (append bind 1) of ((plus bind 0) of ravel)"
comptime INTEGER_CUMSUM = "(((numpy.add insert) of (append bind 0) of ((plus bind 0) of ravel)) prefix) of ravel"
comptime INTEGER_CUMPROD = "(((numpy.multiply insert) of (append bind 1) of ((plus bind 0) of ravel)) prefix) of ravel"
comptime RADIANS = "times bind 0.017453292519943295"
comptime DEGREES = "times bind 57.29577951308232"
comptime RAVEL_ITEM = "ravel of laminate"
comptime SIGNED_GRID = (
    "(numpy.absolute of ravel) reshape (((ravel of ((((numpy.absolute of behead of "
    + "((right append (increment of tail of right)) insert) of (((reshape bind 0) of numpy.absolute)"
    + " append (min bind _1))) of left) times (tally of right)) (plus table) right)) insert)"
    + " of (append bind 0) of ravel)"
)
comptime FOLD_AXES = "((((iota of left) (plus table) times) insert) of ((append bind 0) of reverse of shape)) gather ravel"
comptime FLIP_ALL = "shape reshape (reverse of ravel)"
comptime FLAT_TAKE = "right gather (ravel of left)"
comptime INSERTION = "(plus insert) of (plus bind 0) of (less insert)"
comptime AREA = "numpy.sum of halve of (behead plus curtail)"
comptime WHOLE_MEAN = "numpy.sum divide (tally of ravel)"
comptime POPULATION_VARIANCE = "numpy.mean of square of (right minus numpy.mean)"
comptime ROW_AREA = "(numpy.sum of (halve of (behead plus curtail))) rank 1"
comptime PREFIX_AREA = "numpy.cumsum of halve of (behead plus curtail)"
comptime SIGMOID = "numpy.reciprocal of increment of numpy.exp of numpy.negative"
comptime CHECKED_DIFF = "(behead minus curtail) rank 1"
comptime BOOLEAN_DIFF = "(behead unequal curtail) rank 1"
comptime NUMERIC_DIFF = "(behead numpy.subtract curtail) rank 1"
comptime LOG_SIGMOID = "(numpy.minimum bind (negate 0.0)) minus (numpy.log1p of numpy.exp of numpy.negative of numpy.absolute)"
comptime SOFTPLUS = "numpy.negative of scipy.special.log_expit of numpy.negative"
comptime FLOAT_MAGNITUDE = "numpy.copysign bind 1.0"
comptime SIGN_MAGNITUDE = "right numpy.multiply sign"
comptime INT_MAGNITUDE = "right numpy.multiply ((gather bind 1 _1) of (less bind 0))"
comptime SIGN_BIT = "(less bind 0.0) of (1.0 bind numpy.copysign)"


def classifiers(y: jj.Noun) raises:
    compare["numpy.isinf nor numpy.isnan"](y)
    compare["numpy.isinf and numpy.signbit"](y)
    compare["numpy.isinf and (numpy.logical_not of numpy.signbit)"](y)


comptime BOTH_INFINITIES = "(equal bind _) or (equal bind __)"
comptime FINITE_BITS = "((equal bind _) or (equal bind __)) nor (unequal reflex)"
comptime COUNT_FINITE = "numpy.sum of (((equal bind _) or (equal bind __)) nor (unequal reflex))"


def compare_masks(y: jj.Noun) raises:
    # The comparison input may lie outside the named classifier's domain.
    # Its Bool result can still be a legal input to the reduction.
    compare["unequal reflex"](y)
    compare["numpy.any of (unequal reflex)"](y)
    compare["equal bind 0"](y)
    compare["numpy.any of (equal bind 0)"](y)
    compare["equal bind _"](y)
    compare["numpy.any of (equal bind _)"](y)
    compare["equal bind __"](y)
    compare["equal bind (negate _)"](y)
    compare["numpy.sum of (((equal bind _) or (equal bind (negate _))) nor (unequal reflex))"](y)
    compare["numpy.any of (equal bind __)"](y)
    compare["numpy.sum of (equal bind 0)"](y)
    compare["numpy.all of (unequal reflex)"](y)
    compare[BOTH_INFINITIES](y)
    compare[FINITE_BITS](y)
    compare[COUNT_FINITE](y)


def check_mask_recipes(data: jj.Noun) raises:
    for y in [
        data.copy(), data.with_shape([2, 7]), jj.Noun(-0.), jj.Noun(Int.MAX), jj.Noun(False),
        jj.Noun(List[Int]([Int.MIN, 0, Int.MAX])), jj.Noun(List[Bool]([True, False])),
        jj.Noun(List[Float64]()).with_shape([2, 0, 3]),
    ]:
        compare_masks(y)
        compare["numpy.isposinf or numpy.isneginf"](y)
        compare["numpy.isposinf or (equal bind __)"](y)
        compare["((equal bind _) or numpy.isneginf) nor numpy.isnan"](y)
        compare["numpy.all axis _1 of (numpy.isinf nor (unequal reflex))"](y)
        compare["numpy.sum of (numpy.isposinf or numpy.isneginf)"](y)
        compare["numpy.count_nonzero axis _1 of (equal bind _)"](y)
        compare["numpy.all axis 0 of (equal bind __)"](y)
        compare_error["numpy.any axis 3 of (equal bind 0)", False](y, y)
    var foreign = jj.Noun(7)
    foreign.float_values.append(2.)
    var wide = jj.Noun(List[Float64]()).with_shape([0, Int.MAX // 8 + 1])
    for y in [foreign^, wide^]:
        compare_masks(y)
        compare_error["numpy.isposinf or numpy.isneginf", False](y, y)
        compare_error["numpy.isposinf or (equal bind __)", False](y, y)
        compare_error["numpy.any of (numpy.isinf nor (unequal reflex))", False](y, y)
        compare_error["numpy.sum of (numpy.isposinf or numpy.isneginf)", False](y, y)
    # The original rank and swapped dyad belong to the phrase.
    same(jj.Expr["tally atop (equal bind _)"].monad(data), jj.Noun(data.length()))
    compare_dyad["unequal reflex"](data, jj.Noun(0.))
    var env = Session()
    env.assign("data", data.copy())
    compare_session["numpy.any (equal bind _) data"](env)
    compare_session["numpy.count_nonzero (unequal reflex) data"](env)
    compare_session["numpy.sum (((equal bind _) or (equal bind __)) nor (unequal reflex)) data"](env)


def check_entry[phrase: StringLiteral, i: Int]():
    comptime root = jj.Expr[phrase].ast.root
    comptime assert _RECIPES[i].phrase == phrase
    comptime assert _Verb[phrase, root].recipe == i
    comptime assert _Verb[phrase, root, False, False].recipe == -1


def check_call[source: StringLiteral, recipe: Int]():
    comptime raw = _Syntax[source, True].ast
    comptime ast = _Syntax[source, True].lowered
    comptime assert raw.error == "", raw.error
    comptime assert raw.nodes[raw.nodes[raw.root].b].kind == Kind.MONAD
    comptime root = ast.nodes[ast.root]
    comptime assert _recipe_index(ast, root.a) == recipe
    comptime assert ast.nodes[root.b].kind == Kind.NAME


def check_dyadic_call[source: StringLiteral, recipe: Int]():
    comptime raw = _Syntax[source, True].ast
    comptime ast = _Syntax[source, True].lowered
    comptime assert raw.error == "", raw.error
    comptime assert raw.nodes[raw.root].kind == Kind.MONAD
    comptime root = ast.nodes[ast.root]
    comptime assert root.kind == Kind.DYAD
    comptime assert _recipe_index(ast, root.a, Kind.DYAD) == recipe
    comptime assert ast.name_at(ast.nodes[root.b].position) == "rows"
    comptime assert ast.name_at(ast.nodes[root.c].position) == "keys"


def check_dyadic_calls() raises:
    comptime search = "(plus insert) (plus bind 0) (rows (less insert) keys)"
    comptime maximum = "numpy.negative (rows ((numpy.negative of left) numpy.minimum (numpy.negative of right)) keys)"
    check_dyadic_call[search, 11]()
    check_dyadic_call["((plus insert) of (plus bind 0)) (rows (less insert) keys)", 11]()
    check_dyadic_call["(plus insert) (rows ((plus bind 0) of (less insert)) keys)", 11]()
    check_dyadic_call[maximum, 12]()
    comptime unary = _Syntax["(plus insert) (plus bind 0) (less insert) keys", True].lowered
    comptime assert unary.nodes[unary.root].kind == Kind.MONAD
    var env = Session()
    compare_session_error[search](env, "undefined name: rows")
    env.assign("rows", jj.Noun(List[Int]([2, 2, 7])))
    compare_session_error[search](env, "undefined name: keys")
    env.assign("keys", jj.Noun(List[Int]([2, 3, 9])))
    compare_session[search](env)
    env.assign("rows", jj.Noun(List[Int]([7, 2, 2])))
    compare_session[search](env)
    env.assign("rows", jj.Noun(List[Float64]([-0.0, 1.0])).with_shape([2, 1]))
    env.assign("keys", jj.Noun(List[Float64]([0.0, 2.0, -1.0])))
    compare_session[maximum](env)
    comptime literal = "(plus insert) (plus bind 0) (2 2 7 (less insert) 2 3 9)"
    assert_equal(jj.Expr[literal].describe(), jj.Expr[literal, False].describe())
    same(jj.Expr[literal].value(), jj.Expr[literal, False].value())


def check_calls() raises:
    check_call["numpy.negative scipy.special.log_expit numpy.negative samples", 28]()
    check_call["(numpy.negative of scipy.special.log_expit) numpy.negative samples", 28]()
    check_call["numpy.negative (scipy.special.log_expit of numpy.negative) samples", 28]()
    check_call["numpy.reciprocal increment numpy.exp numpy.negative samples", 3]()
    check_call["numpy.sqrt numpy.var axis _1 samples", 4]()
    check_call["numpy.mean square (right minus numpy.mean) samples", 55]()
    check_call["(numpy.mean of square) (right minus numpy.mean) samples", 55]()
    check_call["numpy.logical_not numpy.all axis 0 numpy.logical_not samples", 5]()
    check_call["numpy.logical_not numpy.any numpy.logical_not samples", 6]()
    check_call["numpy.sum axis _1 numpy.logical_not numpy.logical_not samples", 7]()
    check_call["numpy.sum (numpy.logical_not of numpy.logical_not) samples", 7]()
    check_call["(numpy.reciprocal of increment) numpy.exp numpy.negative samples", 3]()
    check_call["numpy.sum halve (behead plus curtail) samples", 9]()
    check_call["numpy.cumsum halve (behead plus curtail) samples", 10]()
    comptime mask = _Syntax["numpy.sum numpy.isfinite samples", True].lowered
    comptime assert _composed_truth_kind(mask, mask.nodes[mask.root].a).value() == _Truth.COUNT
    comptime miss = _Syntax["numpy.sqrt numpy.mean samples", True].lowered
    comptime assert miss.nodes[miss.nodes[miss.root].b].kind == Kind.MONAD
    comptime source = "numpy.sqrt numpy.var 2.0 4.0 8.0"
    assert_equal(jj.Expr[source].describe(), jj.Expr[source, False].describe())
    same(jj.Expr[source].value(), jj.Expr[source, False].value())
    var env = Session()
    compare_session_error["numpy.sqrt numpy.var samples"](env, "undefined name: samples")
    env.assign("samples", jj.Noun(List[Float64]([1., -2., 3., 0.])).with_shape([2, 2]))
    compare_session["numpy.reciprocal increment numpy.exp numpy.negative samples"](env)
    compare_session["numpy.sqrt numpy.var axis _1 samples"](env)
    compare_session["double numpy.sqrt numpy.var axis 0 samples"](env)
    compare_session["numpy.logical_not numpy.all axis 0 numpy.logical_not samples"](env)
    compare_session["numpy.sum axis _1 numpy.logical_not numpy.logical_not samples"](env)
    compare_session["numpy.sum (numpy.isinf nor numpy.isnan) samples"](env)
    compare_session["numpy.any numpy.logical_not samples"](env)
    compare_session["numpy.sum numpy.signbit samples"](env)


def check_prefix[source: StringLiteral, recipe: Int]() raises:
    comptime raw = jj.Expr[source].ast
    comptime assert raw.error == "", raw.error
    comptime V = _Verb[source, raw.root]
    comptime assert V.recipe == -1 and V.A.recipe == recipe
    comptime assert _recipe_index(raw, raw.nodes[raw.root].a) == -1
    assert_equal(jj.Expr[source].describe(), jj.Expr[source, False].describe())


def check_prefixes() raises:
    comptime std = "numpy.sqrt of (numpy.var axis _1 of square)"
    comptime sigmoid = "(numpy.reciprocal of increment) of (numpy.exp of (numpy.negative of halve))"
    comptime area = "numpy.sum of (halve of ((behead plus curtail) of reverse))"
    comptime both = "numpy.sqrt of (numpy.var of plus)"
    check_prefix[std, 4]()
    check_prefix[sigmoid, 3]()
    check_prefix[area, 9]()
    check_prefix[both, 4]()
    var y = jj.Noun(List[Float64]([1.0, -0.0, 2.0, -4.0]))
    compare[std](y)
    compare[sigmoid](y)
    compare[area](y)
    compare_dyad[both](y, y)
    # Reverse produces a matrix. The vector-only area guard must miss.
    compare[area](y.with_shape([2, 2]))
    compare_error["numpy.sqrt of (numpy.var axis 2 of square)", False](y, y)
    comptime nested = "double of numpy.sqrt of numpy.var of square"
    comptime assert _Verb[nested, jj.Expr[nested].ast.root].A.B.recipe == 4
    compare[nested](y)
    comptime sentence = "(numpy.sqrt of (numpy.var of square)) 2.0 4.0"
    assert_equal(jj.Expr[sentence].describe(), jj.Expr[sentence, False].describe())
    same(jj.Expr[sentence].value(), jj.Expr[sentence, False].value())
    comptime cross = "(double of numpy.sqrt) of (numpy.var of square)"
    comptime assert _Verb[cross, jj.Expr[cross].ast.root].B.A.recipe == 4
    compare[cross](y)
    # The matching stages meet five edges down on either side of the join.
    comptime skew = (
        "(right of (right of (right of (right of (right of numpy.sqrt)))))"
        + " of (((((numpy.var of right) of right) of right) of right) of right)"
    )
    comptime assert _Verb[skew, jj.Expr[skew].ast.root].B.A.recipe == 4
    compare[skew](y)
    comptime count = "numpy.sum of (numpy.logical_not of (numpy.logical_not of reverse))"
    comptime cumulative = "numpy.cumsum of (halve of ((behead plus curtail) of reverse))"
    check_prefix[count, 7]()
    check_prefix[cumulative, 10]()
    compare[count](y)
    compare[cumulative](y)
    comptime search = "increment of (plus insert) of (plus bind 0) of (less insert)"
    comptime assert _Verb[search, jj.Expr[search].ast.root].B.dyadic_recipe == 11
    compare_dyad[search](jj.Noun(List[Int]([1, 2, 2, 3])), jj.Noun(2))
    comptime for miss in [
        "numpy.sqrt of (numpy.mean of square)",
        "numpy.sqrt of (numpy.var atop square)",
        "numpy.sum axis 0 of (halve of ((behead plus curtail) of reverse))",
        "(plus insert) of ((plus bind 0) of ((less insert) of reverse))",
    ]:
        comptime parsed = parse(String(miss))
        comptime assert parsed.error == "", parsed.error
        comptime assert len(_lower(parsed).nodes) == len(parsed.nodes)
    # Two shared children double the represented length at every level.
    comptime tree = "modifier twice f is f of f\n(numpy.var of numpy.sqrt) twice twice twice twice twice twice twice twice twice twice twice twice twice twice twice"
    comptime raw = _Syntax[tree].ast
    comptime assert raw.error == "", raw.error
    comptime assert len(_Syntax[tree].lowered.nodes) <= 4 * len(raw.nodes)


def check_classifier[word: StringLiteral]():
    comptime ast = jj.Expr[word].ast
    comptime assert ast.error == ""
    comptime assert len(ast.nodes) == 2 and ast.nodes[ast.root].depth == 0
    comptime assert ast.nodes[ast.root].kind == Kind.SCIENTIFIC_PREDICATE
    comptime assert _Verb[word, ast.root].definition == -1
    comptime definition = _Verb[word, ast.root, False, False].definition
    comptime assert definition >= 0
    comptime assert _BODIES[definition].word == word
    comptime assert _BODIES[definition].call == Kind.MONAD
    comptime assert _Verb[word, ast.root, False, False].recipe == -1


def check_predicate_bodies(y: jj.Noun) raises:
    check_classifier["numpy.isfinite"]()
    comptime assert jj.Expr["numpy_isfinite"].ast.error != ""
    check_classifier["numpy.isneginf"]()
    check_classifier["numpy.isposinf"]()
    check_classifier["numpy.isinf"]()
    check_classifier["numpy.isnan"]()
    check_classifier["numpy.signbit"]()
    check_classifier["numpy.logical_not"]()
    # The public node can occupy the last level even though its definition
    # is a fork. Its implementation has a separate depth budget.
    comptime four = "right of (right of (right of (right of ("
    comptime deep = four + four + four + four + "numpy.isfinite" + "))))))))))))))))"
    comptime ast = jj.Expr[deep].ast
    comptime assert ast.error == "" and ast.nodes[ast.root].depth == 16
    compare[deep](y)
    var env = Session()
    env.assign("data", y.copy())
    compare_session["numpy.isinf data"](env)
    compare_session["numpy.isfinite data"](env)
    compare_session["numpy.isneginf data"](env)
    compare_session["numpy.isposinf data"](env)


def signbit_errors(y: jj.Noun) raises:
    compare_error[SIGN_BIT, False](y, y)
    compare_error["numpy.any of (" + SIGN_BIT + ")", False](y, y)
    compare_error["numpy.all axis _1 of (" + SIGN_BIT + ")", False](y, y)
    compare_error["numpy.count_nonzero of (" + SIGN_BIT + ")", False](y, y)
    compare_error["numpy.sum axis 99 of (" + SIGN_BIT + ")", False](y, y)


def check_magnitude[phrase: StringLiteral](y: jj.Noun) raises:
    same_storage(jj.Expr[phrase].monad(y), jj.Expr[phrase, optimize=False].monad(y))
    same_storage(jj.Expr[phrase].monad(y), jj.numpy_absolute(y))


def check_magnitude_contract[phrase: StringLiteral](data: jj.Noun) raises:
    comptime root = jj.Expr[phrase].ast.root
    comptime Optimized = _Verb[phrase, root]
    comptime Written = _Verb[phrase, root, False, False]
    assert_equal(jj.Expr[phrase].describe(), jj.Expr[phrase, optimize=False].describe())
    assert_equal(Optimized.monad_rank(), Written.monad_rank())
    for rank in [0, 1, 3, 65]:
        assert_equal(Optimized.monad_cell_rank(rank), Written.monad_cell_rank(rank))
    compare_error[phrase, True](data, data)


def check_magnitude_recipes(data: jj.Noun) raises:
    check_magnitude_contract[FLOAT_MAGNITUDE](data)
    check_magnitude_contract[INT_MAGNITUDE](data)
    check_magnitude_contract[SIGN_MAGNITUDE](data)
    for other in [
        "numpy.copysign bind _1.0", "numpy.copysign bind 1", "1.0 bind numpy.copysign",
        "numpy.copysign bind 1.0 1.0",
        "right numpy.multiply ((gather bind _1 1) of (less bind 0))",
        "right numpy.multiply ((gather bind 1 1) of (less bind 0))",
        "right numpy.multiply ((gather bind 1 _1.0) of (less bind 0))",
        "right numpy.multiply ((gather bind 1 _1 1) of (less bind 0))",
        "right numpy.multiply ((gather bind 1) of (less bind 0))",
        "right numpy.multiply ((gather bind 1 _1) of (less bind 1))",
        "right times ((gather bind 1 _1) of (less bind 0))",
        "right times sign", "right numpy.multiply numpy.sign",
        "left numpy.multiply sign",
    ]:
        var ast = parse(String(other))
        assert_equal(ast.error, "")
        assert_equal(_recipe_index(ast, ast.root), -1, other)

    var ints = jj.Noun(List[Int]([Int.MIN, Int.MIN + 1, -1, 0, 1, Int.MAX]))
    for y in [ints.copy(), ints.with_shape([2, 3]), jj.Noun(List[Int]()).with_shape([2, 0]),
              jj.Noun(-3).with_shape(List[Int](length=65, fill=1))]:
        check_magnitude[INT_MAGNITUDE](y)
        check_magnitude[SIGN_MAGNITUDE](y)
        compare_error[FLOAT_MAGNITUDE, False](y, y)
    for i in range(ints.length()):
        check_magnitude[INT_MAGNITUDE](ints.at(i))
        check_magnitude[SIGN_MAGNITUDE](ints.at(i))
    for y in [data.copy(), data.with_shape([2, 7]), jj.Noun(List[Float64]()).with_shape([0, 3]),
              jj.Noun(-0.).with_shape(List[Int](length=65, fill=1))]:
        check_magnitude[FLOAT_MAGNITUDE](y)
        compare_error[INT_MAGNITUDE, False](y, y)
        compare[SIGN_MAGNITUDE](y)
    for i in range(data.length()):
        check_magnitude[FLOAT_MAGNITUDE](data.at(i))
        compare[SIGN_MAGNITUDE](data.at(i))
    for y in [jj.Noun(False), jj.Noun(List[Bool]([False, True])), jj.Noun(List[Bool]())]:
        compare[INT_MAGNITUDE](y)
        compare[SIGN_MAGNITUDE](y)
        assert_equal(jj.Expr[INT_MAGNITUDE].monad(y).is_int(), True)
        assert_equal(jj.Expr[SIGN_MAGNITUDE].monad(y).is_int(), True)
        compare_error[FLOAT_MAGNITUDE, False](y, y)
    # Projection drops foreign storage before the written multiplication.
    var foreign = ints.copy()
    foreign.float_values.append(1.)
    compare[INT_MAGNITUDE](foreign)
    compare[SIGN_MAGNITUDE](foreign)
    var malformed = data.copy()
    malformed.int_values.append(7)
    compare_error[FLOAT_MAGNITUDE, False](malformed, malformed)
    compare["tally atop (" + INT_MAGNITUDE + ")"](ints)
    compare["tally atop (" + SIGN_MAGNITUDE + ")"](ints)
    compare["tally atop (" + FLOAT_MAGNITUDE + ")"](data)


def check_signbit_recipe(data: jj.Noun) raises:
    comptime root = jj.Expr[SIGN_BIT].ast.root
    comptime Optimized = _Verb[SIGN_BIT, root]
    comptime Written = _Verb[SIGN_BIT, root, False, False]
    assert_equal(Optimized.monad_rank(), Written.monad_rank())
    assert_equal(Optimized.left_rank(), Written.left_rank())
    assert_equal(Optimized.right_rank(), Written.right_rank())
    for rank in [0, 1, 3]:
        assert_equal(Optimized.monad_cell_rank(rank), Written.monad_cell_rank(rank))
    for other in [
        "(less bind 0) of (1.0 bind numpy.copysign)",
        "(less bind _0.0) of (1.0 bind numpy.copysign)",
        "(less bind 0.0) of (1 bind numpy.copysign)",
        "(less bind 0.0) of (_1.0 bind numpy.copysign)",
        "(less bind 0.0) of (1.0000000000000002 bind numpy.copysign)",
        "(0.0 bind less) of (1.0 bind numpy.copysign)",
        "(less bind 0.0) of (numpy.copysign bind 1.0)",
        "(less bind 0.0) atop (1.0 bind numpy.copysign)",
        "(less bind 0.0) of ((1.0 bind numpy.copysign) rank 0)",
    ]:
        var ast = parse(String(other))
        assert_equal(ast.error, "")
        assert_equal(_recipe_index(ast, ast.root), -1)
    comptime summed = jj.Expr["numpy.sum of (" + SIGN_BIT + ")"].ast
    comptime assert _composed_truth_kind(summed, summed.root).value() == _Truth.COUNT
    for y in [
        data.copy(), data.with_shape([2, 7]), jj.Noun(List[Float64]()),
        jj.Noun(List[Float64]()).with_shape([2, 0, 3]),
        jj.Noun(List[Float64]()).with_shape([0, Int.MAX // 8 + 1]),
    ]:
        compare[SIGN_BIT](y)
        compare["numpy.any of (" + SIGN_BIT + ")"](y)
        compare["numpy.all axis _1 of (" + SIGN_BIT + ")"](y)
        compare["numpy.count_nonzero of (" + SIGN_BIT + ")"](y)
        compare["numpy.sum axis _1 of (" + SIGN_BIT + ")"](y)
    var deep = jj.Noun(-0.0).with_shape(List[Int](length=65, fill=1))
    assert_equal(Optimized._can_classify(deep), False)
    compare[SIGN_BIT](deep)
    compare_error["numpy.any of (" + SIGN_BIT + ")", False](deep, deep)
    for i in range(data.length()):
        var atom = data.at(i)
        compare[SIGN_BIT](atom)
        compare["numpy.any of (" + SIGN_BIT + ")"](atom)
        compare["numpy.sum of (" + SIGN_BIT + ")"](atom)
        same(jj.Expr[SIGN_BIT].monad(atom), jj.Expr["numpy.signbit"].monad(atom))
        assert_equal(jj.Expr[SIGN_BIT].apply(atom.as_float()),
                     jj.Expr["numpy.signbit"].apply(atom.as_float()))
    assert_equal(jj.Expr[SIGN_BIT].map(List[Float64]([-0., 0., -1., 1.])),
                 List[Float64]([1., 0., 1., 0.]))
    var matrix = data.with_shape([2, 7])
    var mask = jj.Expr[SIGN_BIT].monad(matrix)
    assert_equal(mask.is_bool(), True)
    assert_equal(mask.rank, matrix.rank)
    same(mask, jj.Expr["numpy.signbit"].monad(matrix))
    compare["(" + SIGN_BIT + ") rank 0"](matrix)
    compare["(" + SIGN_BIT + ") rank 1"](matrix)
    compare["tally atop (" + SIGN_BIT + ")"](matrix)
    same(jj.Expr["tally atop (" + SIGN_BIT + ")"].monad(matrix), jj.Noun(2))
    compare_error[SIGN_BIT, True](matrix, matrix)
    compare_error["numpy.sum axis 3 of (" + SIGN_BIT + ")", False](matrix, matrix)
    for y in [
        jj.Noun(Int.MIN), jj.Noun(False), jj.Noun(List[Int]()), jj.Noun(List[Bool]()),
        jj.Noun(List[Int]([Int.MIN, 0, Int.MAX])).with_shape([1, 3]),
        jj.Noun(List[Bool]([False, True])).with_shape([2, 1]),
    ]:
        assert_equal(Optimized._can_classify(y), False)
        signbit_errors(y)
    var foreign = data.copy()
    foreign.int_values.append(0)
    var rank = jj.Noun(1.)
    rank.rank = -1
    var scalar_storage = jj.Noun(1.)
    scalar_storage.float_values.append(1.)
    var scalar_shape = jj.Noun(1.)
    scalar_shape._dimensions.append(1)
    var vector_shape = data.copy()
    vector_shape._dimensions.append(data.length())
    var shape = matrix.copy()
    shape._dimensions[1] = 8
    var short = matrix.copy()
    _ = short.float_values.pop()
    var two_faults = matrix.copy()
    two_faults._dimensions[1] = -1
    two_faults.bool_values.append(False)
    for y in [foreign^, rank^, scalar_storage^, scalar_shape^, vector_shape^, shape^, short^, two_faults^]:
        assert_equal(Optimized._can_classify(y), False)
        signbit_errors(y)
    var env = Session()
    env.assign("samples", matrix.copy())
    compare_session["(less bind 0.0) (1.0 bind numpy.copysign) samples"](env)
    compare_session["numpy.sum (less bind 0.0) (1.0 bind numpy.copysign) samples"](env)
    env.assign("samples", jj.Noun(0))
    compare_session_error["numpy.sum (less bind 0.0) (1.0 bind numpy.copysign) samples"](env, "Float64")


def check_pattern_reuse() raises:
    var patterns = _Patterns()
    var none = parse("numpy.tanh numpy.tanh data", session=True)
    assert_equal(_recipe_call_end(none, none.root, patterns), 0)
    assert_equal(len(patterns.seen), 0)

    # A behead-headed recipe needs rank. Neither a nested call nor a
    # composition boundary can supply it, even on the first lookup.
    var chain = parse("behead behead data", session=True)
    assert_equal(chain.error, "")
    assert_equal(_recipe_call_end(chain, chain.root, patterns), 0)
    assert_equal(len(patterns.seen), 0)
    var join = parse("behead of behead")
    assert_equal(join.error, "")
    var root = join.nodes[join.root]
    var left, right = _recipe_span(join, [root.a], [root.b], patterns)
    assert_equal(left, 0)
    assert_equal(right, 0)
    assert_equal(len(patterns.seen), 0)

    # The cache holds a pattern, never the answer to an earlier match.
    var miss = parse("numpy.sqrt numpy.std data", session=True)
    var hit = parse("numpy.sqrt numpy.var axis _1 data", session=True)
    assert_equal(miss.error, "")
    assert_equal(hit.error, "")
    for _ in range(2):
        assert_equal(_recipe_call_end(miss, miss.root, patterns), 0)
        assert_equal(_recipe_call_end(hit, hit.root, patterns), hit.nodes[hit.root].b)
        assert_equal(len(patterns.seen), 1)
        assert_equal(patterns.seen[0].recipe, 4)
        assert_equal(len(patterns.seen[0].stages), 2)

    # Distinct recipes can begin with the same word.
    var either = parse("numpy.logical_not numpy.any numpy.logical_not data", session=True)
    assert_equal(either.error, "")
    var inner = either.nodes[either.nodes[either.root].b].b
    assert_equal(_recipe_call_end(either, either.root, patterns), inner)
    assert_equal(len(patterns.seen), 3)
    assert_equal(patterns.seen[1].recipe, 5)
    assert_equal(patterns.seen[2].recipe, 6)
    assert_equal(len(_Patterns().seen), 0)


def check_mask_expansions() raises:
    # Either NaN spelling can accompany each infinity fork or the name numpy.isinf.
    var infinities = List[String](["numpy.isinf"])
    for pos in [String("numpy.isposinf"), String("(equal bind _)")]:
        for neg in [String("numpy.isneginf"), String("(equal bind __)"), String("(equal bind (negate _))")]:
            var form = pos + " or " + neg
            var fork = parse(form)
            assert_equal(fork.error, "")
            assert_equal(_recipe_index(fork, fork.root), 36)
            assert_equal(_recipe_index(fork, fork.root, Kind.DYAD), -1)
            infinities.append("(" + form + ")")
    for inf in infinities:
        for nan in [String("numpy.isnan"), String("(unequal reflex)")]:
            var fork = parse(inf + " nor " + nan)
            assert_equal(fork.error, "")
            assert_equal(_recipe_index(fork, fork.root), 0)
            assert_equal(_recipe_index(fork, fork.root, Kind.DYAD), -1)
    comptime root = jj.Expr[COUNT_FINITE].ast.root
    comptime assert _Verb[COUNT_FINITE, root].B.recipe == 0
    comptime assert _Verb[COUNT_FINITE, root, False, False].B.recipe == -1
    comptime assert _composed_truth_kind(jj.Expr[COUNT_FINITE].ast, root).value() == _Truth.COUNT


def check_lookup():
    comptime assert len(_RECIPES) == 60
    # Each registered phrase must yield a usable key and fit the search bound.
    comptime for i in range(len(_RECIPES)):
        comptime entry = _RECIPES[i]
        comptime pattern = parse(String(entry.phrase))
        comptime assert pattern.error == ""
        comptime assert len(_recipe_stages(pattern)) <= _MAX_RECIPE_STAGES
        comptime assert _RecipeKey[i].root == pattern.nodes[pattern.root].kind
        comptime assert _RecipeKey[i].word != ""
        comptime assert _RecipeKey[i].word == _head_name(pattern, pattern.root)
        comptime assert _recipe_index(pattern, pattern.root, entry.call) == i
        comptime assert (_recipe_predicate(i) >= 0) == (entry.target_kind() == Kind.SCIENTIFIC_PREDICATE)
    check_entry["numpy.isinf nor numpy.isnan", 0]()
    check_entry["numpy.isinf and numpy.signbit", 1]()
    check_entry["numpy.isinf and (numpy.logical_not of numpy.signbit)", 2]()
    check_entry[SIGMOID, 3]()
    check_entry["numpy.sqrt of numpy.var", 4]()
    check_entry["numpy.logical_not of numpy.all of numpy.logical_not", 5]()
    check_entry["numpy.logical_not of numpy.any of numpy.logical_not", 6]()
    check_entry["numpy.sum of numpy.logical_not of numpy.logical_not", 7]()
    check_entry["numpy.negative of numpy.min of numpy.negative", 8]()
    check_entry[AREA, 9]()
    check_entry[ROW_AREA, 53]()
    check_entry[WHOLE_MEAN, 54]()
    check_entry[POPULATION_VARIANCE, 55]()
    check_entry[PREFIX_AREA, 10]()
    check_entry[FLIP_ALL, 15]()
    check_entry[FOLD_AXES, 58]()
    check_entry[SIGNED_GRID, 59]()
    check_entry[INTEGER_SUM, 16]()
    check_entry[INTEGER_PRODUCT, 17]()
    check_entry[INTEGER_CUMSUM, 18]()
    check_entry[INTEGER_CUMPROD, 19]()
    check_entry[RADIANS, 20]()
    check_entry[DEGREES, 21]()
    check_entry[RAVEL_ITEM, 22]()
    check_entry["shape reshape ((ravel of iota of ((negate of tally) append (behead of shape))) gather ravel)", 23]()
    check_entry["numpy.negative of numpy.nanmin of numpy.negative", 24]()
    check_entry[RANGE, 25]()
    check_entry["(0 bind gather) of (1 bind take)", 26]()
    check_entry["(0 bind gather) of (_1 bind take)", 27]()
    check_entry[SOFTPLUS, 28]()
    check_entry["numpy.multiply reflex", 29]()
    check_entry["unequal reflex", 32]()
    check_entry["equal bind 0", 33]()
    check_entry["equal bind _", 34]()
    check_entry["equal bind __", 35]()
    check_entry["numpy.isposinf or numpy.isneginf", 36]()
    check_entry[SIGN_BIT, 37]()
    check_entry[FLOAT_MAGNITUDE, 39]()
    check_entry[INT_MAGNITUDE, 40]()
    check_entry[SIGN_MAGNITUDE, 41]()
    check_entry[ALL_BY_INSERT, 43]()
    check_entry[COUNT_BY_INSERT, 44]()
    check_entry[SKIP_MINIMUM, 45]()
    check_entry[LOG_SIGMOID, 46]()
    check_entry[CHECKED_DIFF, 47]()
    check_entry[BOOLEAN_DIFF, 48]()
    check_entry[NUMERIC_DIFF, 49]()
    check_entry[SIGNED_MINIMUM, 50]()
    check_entry["equal bind (negate _)", 51]()
    check_call["((min insert) numpy.copysign ((min insert) of (1.0 bind numpy.copysign))) ravel samples", 50]()
    check_call["((numpy.all of numpy.isnan) gather ((numpy.min of ((numpy.isnan gather (append bind _)) rank 0)) append numpy.min)) ravel samples", 45]()
    check_call["(and insert) (unequal bind 0) ravel samples", 43]()
    check_call["(plus bind 0) sum (unequal bind 0) ravel samples", 44]()
    check_call["(less bind 0.0) (1.0 bind numpy.copysign) samples", 37]()
    comptime mask = parse("numpy.sum of (equal bind 0)")
    comptime assert _composed_truth_kind(mask, mask.root).value() == _Truth.COUNT
    comptime product = jj.Expr["numpy.multiply reflex"].ast
    comptime assert _recipe_index(product, product.root, Kind.DYAD) == -1
    check_call["(0 bind gather) (1 bind take) samples", 26]()
    check_call["(0 bind gather) (_1 bind take) samples", 27]()
    comptime assert _Verb[RANGE_LAST, jj.Expr[RANGE_LAST].ast.root].recipe == 25
    comptime assert _Verb[RANGE_FIRST, jj.Expr[RANGE_FIRST].ast.root].recipe == 25
    comptime associated = "numpy.logical_not of (numpy.any axis _1 of numpy.logical_not)"
    comptime assert _Verb[associated, jj.Expr[associated].ast.root].recipe == 6
    comptime row = "numpy.sqrt of numpy.var axis _1"
    comptime assert _Verb[row, jj.Expr[row].ast.root].recipe == 4
    comptime other = List[String]([
        "((max insert) numpy.copysign ((min insert) of (1.0 bind numpy.copysign))) of ravel",
        "((min insert) numpy.copysign ((max insert) of (1.0 bind numpy.copysign))) of ravel",
        "((min insert) numpy.copysign ((min insert) of (0.0 bind numpy.copysign))) of ravel",
        "((min insert) numpy.copysign ((min insert) of (numpy.copysign bind 1.0))) of ravel",
        "((min insert) numpy.copysign ((min insert) of (1.0 bind numpy.copysign))) of reverse",
        "(numpy.minimum bind (negate _0.0)) minus (numpy.log1p of numpy.exp of numpy.negative of numpy.absolute)",
        "(numpy.minimum bind (negate 1.0)) minus (numpy.log1p of numpy.exp of numpy.negative of numpy.absolute)",
        "(numpy.minimum bind (plus 0.0)) minus (numpy.log1p of numpy.exp of numpy.negative of numpy.absolute)",
        "(numpy.minimum bind (negate 0.0)) minus (numpy.log1p of numpy.exp of numpy.negative of numpy.negative)",
        "(((numpy.all axis 0) of numpy.isnan) gather ((numpy.min of ((numpy.isnan gather (append bind _)) rank 0)) append numpy.min)) of ravel",
        "((numpy.all of numpy.isnan) gather (((numpy.min axis 0) of ((numpy.isnan gather (append bind _)) rank 0)) append numpy.min)) of ravel",
        "((numpy.all of numpy.isnan) gather ((numpy.min of ((numpy.isnan gather (append bind _)) rank 0)) append (numpy.min axis 0))) of ravel",
        "times reflex", "numpy.add reflex", "numpy.multiply insert", "numpy.multiply reflex reflex",
        "numpy.sum axis 0 of halve of (behead plus curtail)",
        "(numpy.sum axis 0 of (halve of (behead plus curtail))) rank 1",
        "(numpy.sum of (halve of (behead plus curtail))) rank 2",
        "(numpy.sum of (halve of (curtail plus behead))) rank 1",
        "(numpy.cumsum of (halve of (behead plus curtail))) rank 1",
        "numpy.cumsum axis _1 of halve of (behead plus curtail)",
        "sum of halve of (behead plus curtail)",
        "numpy.sum of halve of (curtail plus behead)",
        "numpy.cumsum of halve of (behead minus curtail)",
        "numpy.negative of numpy.max of numpy.negative",
        "numpy.negative of numpy.nanmax of numpy.negative",
        "numpy.negative of numpy.nanmin of negate",
        "negate of scipy.special.log_expit of numpy.negative",
        "numpy.negative of scipy.special.log_expit of negate",
        "numpy.negative of scipy.special.logit of numpy.negative",
        "numpy.negative atop (scipy.special.log_expit of numpy.negative)",
        "numpy.negative of (scipy.special.log_expit rank 0) of numpy.negative",
        "(1 bind gather) of (1 bind take)",
        "(0 bind gather) of (2 bind take)",
        "(0.0 bind gather) of (1 bind take)",
        "(0 bind gather) of (_1.0 bind take)",
        "(0 bind gather) of (1 bind drop)",
        "(gather bind 0) of (1 bind take)",
        "(0 bind gather) atop (1 bind take)",
        "numpy.min minus numpy.max",
        "numpy.max plus numpy.min",
        "numpy.nanmax minus numpy.nanmin",
        "numpy.max axis _1 minus numpy.min axis 0",
        "numpy.max axis 0 minus numpy.min",
        "numpy.max minus numpy.min axis 0",
        "numpy.logical_not of numpy.argmax of numpy.logical_not",
        "numpy.logical_not of numpy.count_nonzero axis 0 of numpy.logical_not",
        "numpy.logical_not of numpy.all of numpy.isnan",
        "numpy.sum of numpy.logical_not of numpy.signbit",
        "numpy.prod of numpy.logical_not of numpy.logical_not",
        "numpy.logical_not atop (numpy.any of numpy.logical_not)",
        "numpy.logical_not of (numpy.any atop numpy.logical_not)",
        "numpy.logical_not of (numpy.any rank 1) of numpy.logical_not",
        "equal bind 0.0", "equal bind _0.0", "_ bind equal", "equal bind _ __",
        "numpy.isposinf or numpy.isnan", "equal reflex",
        "(equal bind __) or (equal bind _)", "(equal bind _) or (equal bind _)",
        "equal bind (negate __)", "equal bind (negate 0.0)",
        "(equal bind _) or (equal bind (negate __))",
        "(equal bind _) or (__ bind equal)", "(equal bind _) and (equal bind __)",
        "(equal bind _) or ((equal bind __) rank 0)",
        "(unequal reflex) nor numpy.isinf", "numpy.isinf nor (equal reflex)",
        "((equal bind _) or (equal bind __)) nor (equal bind 0)",
        "numpy.isnan nor numpy.isinf",
        "numpy.isinf or numpy.isnan",
        "numpy.isinf and numpy.isnan",
        "numpy.isinf and (numpy.logical_not of numpy.isnan)",
        "numpy.reciprocal of decrement of numpy.exp of numpy.negative",
        "numpy.reciprocal of increment of numpy.exp of numpy.absolute",
        "(numpy.isinf nor numpy.isnan) rank 0",
        "numpy.isfinite",
        "numpy.sqrt of numpy.std",
        "numpy.sqrt of numpy.mean axis 0",
        "numpy.sum axis 0 divide (tally of ravel)",
        "numpy.sum divide tally", "sum divide (tally of ravel)",
        "numpy.sum times (tally of ravel)",
        "numpy.mean axis 0 of square of (right minus numpy.mean)",
        "numpy.mean of square of (right minus numpy.mean axis _1)",
        "numpy.mean axis 0 of square of (right minus numpy.mean axis 0)",
        "numpy.mean of square of (numpy.mean minus right)",
        "numpy.mean of double of (right minus numpy.mean)",
        "numpy.square of numpy.var",
        "(numpy.sqrt of numpy.var) rank 0",
    ])
    comptime for i in range(len(other)):
        comptime syntax = parse(other[i])
        comptime assert syntax.error == ""
        comptime assert _recipe_index(syntax, syntax.root) == -1
    comptime nested = "numpy.any of ((numpy.isinf)  nor numpy.isnan)"
    comptime root = jj.Expr[nested].ast.root
    comptime assert _composed_truth_kind(jj.Expr[nested].ast, root)
    comptime assert _Verb[nested, root].B.recipe == 0
    comptime assert _Verb[nested, root, False, False].B.recipe == -1
    comptime count = parse("numpy.sum axis _1 of (numpy.isinf nor numpy.isnan)")
    comptime assert _composed_truth_kind(count, count.root).value() == _Truth.COUNT
    comptime count_sign = parse("numpy.sum of numpy.signbit")
    comptime assert _composed_truth_kind(count_sign, count_sign.root).value() == _Truth.COUNT
    comptime for phrase in ["numpy.sum atop numpy.isfinite", "numpy.mean of numpy.isfinite",
                            "numpy.sum of numpy.square", "numpy.prod of numpy.isfinite"]:
        comptime other_sum = parse(String(phrase))
        comptime assert other_sum.error == ""
        comptime assert not _composed_truth_kind(other_sum, other_sum.root)
    comptime sigmoid = parse("numpy.any of (" + String(SIGMOID) + ")")
    comptime assert sigmoid.error == ""
    comptime assert not _composed_truth_kind(sigmoid, sigmoid.root)


comptime ANY = "numpy.logical_not of numpy.all of numpy.logical_not"
comptime ALL = "numpy.logical_not of numpy.any of numpy.logical_not"
comptime COUNT = "numpy.sum of numpy.logical_not of numpy.logical_not"
comptime ANY_LAST = "numpy.logical_not of numpy.all axis _1 of numpy.logical_not"
comptime ALL_FIRST = "numpy.logical_not of numpy.any axis 0 of numpy.logical_not"
comptime COUNT_LAST = "numpy.sum axis _1 of numpy.logical_not of numpy.logical_not"


def truth_recipes(y: jj.Noun) raises:
    compare["numpy.sum of numpy.logical_not"](y)
    compare["numpy.sum of numpy.signbit"](y)
    compare["numpy.sum axis _1 of (numpy.isinf nor numpy.isnan)"](y)
    compare["numpy.sum axis 0 of numpy.isnan"](y)
    compare[ANY](y)
    compare[ALL](y)
    compare[COUNT](y)
    compare[ALL_BY_INSERT](y)
    compare[COUNT_BY_INSERT](y)
    compare["numpy.logical_not of (numpy.any axis _1 of numpy.logical_not)"](y)
    compare[ANY_LAST](y)
    compare[ALL_FIRST](y)
    compare[COUNT_LAST](y)
    compare["numpy.sum axis 0 of numpy.logical_not of numpy.logical_not"](y)
    compare["numpy.logical_not of numpy.all axis 0 of numpy.logical_not"](y)


comptime RANGE = "numpy.max minus numpy.min"
comptime RANGE_FIRST = "numpy.max axis 0 minus numpy.min axis 0"
comptime RANGE_LAST = "numpy.max axis _1 minus numpy.min axis _1"


def check_range(data: jj.Noun) raises:
    for i in range(data.length()):
        compare[RANGE](data.at(i))
        compare[RANGE_LAST](data.at(i))
    for y in [data.copy(), data.with_shape([7, 2]), data.with_shape([14, 1]),
              jj.Noun(List[Float64]([-3., 2., 1., -7.])).with_shape([2, 2])]:
        compare[RANGE](y)
        compare[RANGE_FIRST](y)
        compare[RANGE_LAST](y)
        compare_error["numpy.max axis 2 minus numpy.min axis 2", False](y, y)
    var empty = jj.Noun(List[Float64]()).with_shape([0, 3])
    compare[RANGE_LAST](empty)
    compare_error[RANGE_FIRST, False](empty, empty)
    compare_error[RANGE, False](empty, empty)
    compare_error[RANGE, True](data, data)


def check_softplus(data: jj.Noun) raises:
    comptime alias = jj.Expr["numpy.negative @: scipy.special.log_expit @: numpy.negative"].ast
    comptime assert _recipe_index(alias, alias.root) == 28
    comptime assert _recipe_index(alias, alias.root, Kind.DYAD) == -1
    comptime inner = "numpy.negative of scipy.special.log_expit of (numpy.negative of numpy.square)"
    check_prefix[inner, 28]()
    for y in [
        data.copy(), data.with_shape([7, 2]),
        jj.Noun(List[Float64]()), jj.Noun(List[Float64]()).with_shape([2, 0, 3]),
        jj.Noun(List[Float64]()).with_shape([0, Int.MAX, Int.MAX]),
        jj.Noun(1.).with_shape(List[Int](length=65, fill=1)),
    ]:
        compare[LOG_SIGMOID](y)
        same_storage(jj.Expr[LOG_SIGMOID].monad(y), jj.Expr[LOG_SIGMOID, optimize=False].monad(y))
        compare[SOFTPLUS](y)
        same(jj.Expr[SOFTPLUS].monad(y), jj.scipy_special_softplus(y))
    for i in range(data.length()):
        compare[LOG_SIGMOID](data.at(i))
        compare[SOFTPLUS](data.at(i))
        same(jj.Expr[SOFTPLUS].monad(data.at(i)), jj.scipy_special_softplus(data.at(i)))
    compare[inner](data)
    compare["double of numpy.negative of scipy.special.log_expit of numpy.negative"](data)
    compare["(numpy.negative of scipy.special.log_expit of numpy.negative) rank 0"](data)
    compare["(numpy.negative of scipy.special.log_expit of numpy.negative) rank 1"](data.with_shape([7, 2]))
    compare_error[LOG_SIGMOID, True](data, data)
    compare["(" + LOG_SIGMOID + ") rank 1"](data.with_shape([7, 2]))
    compare["double of (" + LOG_SIGMOID + ")"](data)
    compare_error[SOFTPLUS, True](data, data)
    assert_equal("numpy_negative requires one argument" in diagnostic[SOFTPLUS, True, True](data, data), True)

    for y in [
        jj.Noun(Int.MIN), jj.Noun(1), jj.Noun(False),
        jj.Noun(List[Int]([1, Int.MIN, Int.MAX])),
        jj.Noun(List[Bool]([False, True])), jj.Noun(List[Int]()),
        jj.Noun(List[Bool]()).with_shape([2, 0, 3]),
    ]:
        compare_error[SOFTPLUS, False](y, y)
        compare_error[LOG_SIGMOID, False](y, y)
    var minimum = jj.Noun(Int.MIN)
    assert_equal("Float64" in diagnostic[SOFTPLUS, True, False](minimum, minimum), True)
    var ordinary = jj.Noun(1)
    assert_equal("Float64" in diagnostic[SOFTPLUS, True, False](ordinary, ordinary), True)
    var boolean = jj.Noun(False)
    assert_equal("Int64 or Float64" in diagnostic[SOFTPLUS, True, False](boolean, boolean), True)

    var foreign = data.copy()
    foreign.int_values.append(1)
    var rank = jj.Noun(1.)
    rank.rank = -1
    var scalar_storage = jj.Noun(1.)
    scalar_storage.float_values.append(2.)
    var vector_shape = data.copy()
    vector_shape._dimensions.append(data.length())
    var shape = data.with_shape([7, 2])
    shape._dimensions[1] = 3
    var integral = jj.Noun(Int.MIN)
    integral.float_values.append(1.)
    var bool_storage = jj.Noun(False)
    bool_storage.int_values.append(1)
    for y in [foreign^, rank^, scalar_storage^, vector_shape^, shape^, integral^, bool_storage^]:
        compare_error[SOFTPLUS, False](y, y)
        compare_error[LOG_SIGMOID, False](y, y)

    var original = data.with_shape([7, 2])
    var before = original.copy()
    var result = jj.Expr[SOFTPLUS].monad(original)
    result.float_values[0] = 42.
    result._dimensions[0] = 1
    same(original, before)

    var env = Session()
    compare_session_error["numpy.negative scipy.special.log_expit numpy.negative samples"](env, "undefined name: samples")
    env.assign("samples", data.copy())
    compare_session["(" + LOG_SIGMOID + ") samples"](env)
    compare_session["numpy.negative scipy.special.log_expit numpy.negative samples"](env)
    compare_session["double numpy.negative scipy.special.log_expit numpy.negative samples"](env)
    env.assign("samples", jj.Noun(Int.MIN))
    compare_session_error["numpy.negative scipy.special.log_expit numpy.negative samples"](env, "Float64")
    env.assign("samples", jj.Noun(False))
    compare_session_error["numpy.negative scipy.special.log_expit numpy.negative samples"](env, "Int64 or Float64")


def check_monad_fallback[phrase: StringLiteral](y: jj.Noun) raises:
    if diagnostic[phrase, False, False](y, y):
        compare_error[phrase, False](y, y)
    else:
        compare[phrase](y)


def check_difference_recipes() raises:
    # Rank 1 also accepts scalars. Only array inputs can call numpy.diff.
    for y in [
        jj.Noun(3.), jj.Noun(7), jj.Noun(True),
        jj.Noun(List[Float64]()), jj.Noun(List[Bool]()).with_shape([2, 0]),
        jj.Noun(List[Int]()).with_shape([0, 3]),
        jj.Noun(List[Bool]([True, False, False, True])).with_shape([2, 2]),
        jj.Noun(List[Float64]([-0., 0., -0., 3.])).with_shape([2, 2]),
        jj.Noun(List[Int]([3, 1, 8, 8])).with_shape([2, 2]),
        jj.Noun(List[Float64]([2., -1.])).with_shape([2, 1]),
    ]:
        compare[CHECKED_DIFF](y)
        compare[BOOLEAN_DIFF](y)
        if not y.is_bool():
            compare[NUMERIC_DIFF](y)
    var mask = jj.Noun(List[Bool]([True, False, True]))
    compare_error[NUMERIC_DIFF, False](mask, mask)
    var limits = jj.Noun(List[Int]([Int.MIN, Int.MAX, Int.MIN]))
    compare_error[CHECKED_DIFF, False](limits, limits)
    compare[NUMERIC_DIFF](limits)
    same(jj.Expr[NUMERIC_DIFF].monad(limits), jj.Noun(List[Int]([-1, 1])))

    var env = Session()
    env.assign("samples", limits^)
    compare_session["(" + NUMERIC_DIFF + ") samples"](env)
    compare_session_error["(" + CHECKED_DIFF + ") samples"](env, "Int overflow in subtraction")


def check_panels(nonfinite: jj.Noun) raises:
    for n in [0, 1, 2, 8, 9, 10, 128, 129, 130, 258]:
        var values = List[Float64]()
        for i in range(n):
            values.append(Float64(i % 7 - 3) / Float64(i + 1))
        var samples = jj.Noun(values^)
        assert_equal(_panel_input(samples, False), True)
        assert_equal(_panel_input(samples, True), n > 0)
        compare[AREA](samples)
        compare[ROW_AREA](samples)
        compare[PREFIX_AREA](samples)
    var cancellation = jj.Noun(List[Float64]([2e16, 0., 2., 0., 2., 0., 2., 0., -2e16]))
    assert_equal(jj.Expr[AREA].monad(cancellation).as_float(), 4.)
    assert_equal(jj.Expr[PREFIX_AREA].monad(cancellation).float_values[7], 0.)
    for y in [
        cancellation^, jj.Noun(List[Float64]([-0., -0.])),
        jj.Noun(List[Float64]([1e308, 1e308, -1e308, -1e308])),
    ]:
        compare[AREA](y)
        compare[PREFIX_AREA](y)
    for y in [
        nonfinite.copy(), jj.Noun(List[Int]([1, 2, 3])),
        jj.Noun(List[Float64]([1., 2., 4., 8., 16., 32.])).with_shape([2, 3]),
    ]:
        assert_equal(_panel_input(y, False), False)
        compare[AREA](y)
        compare[PREFIX_AREA](y)
    for y in [
        nonfinite.copy(), jj.Noun(List[Int]([1, 2, 3])),
        jj.Noun(List[Float64]()).with_shape([2, 0]),
        jj.Noun(List[Float64]()).with_shape([0, 3]),
        jj.Noun(List[Float64]([1., 2., 4., 8., 16., 32.])).with_shape([1, 2, 3]),
        jj.Noun(List[Float64]([1.])).with_shape(List[Int](length=65, fill=1)),
    ]:
        compare[ROW_AREA](y)
    var matrix = jj.Noun(List[Float64]([0., 1., 4., 9., 16., 25.])).with_shape([2, 3])
    assert_equal(jj.Expr[ROW_AREA].monad(matrix).float_values, List[Float64]([3., 33.]))
    assert_equal(jj.Expr[AREA].monad(matrix).as_float(), 27.5)
    var malformed = jj.Noun(List[Float64]([1., 2.]))
    malformed.int_values.append(0)
    var extra_shape = jj.Noun(List[Float64]([2., 3.]))
    extra_shape._dimensions.append(2)
    for y in [malformed^, extra_shape^, jj.Noun(1.), jj.Noun(List[Bool]([False, True]))]:
        assert_equal(_panel_input(y, False), False)
        check_monad_fallback[ROW_AREA](y)
        check_monad_fallback[AREA](y)
        check_monad_fallback[PREFIX_AREA](y)


def check_dyadic_lookup[phrase: StringLiteral, index: Int]() raises:
    comptime root = jj.Expr[phrase].ast.root
    comptime Optimized = _Verb[phrase, root]
    comptime Written = _Verb[phrase, root, False, False]
    comptime assert Optimized.dyadic_recipe == index
    comptime assert Optimized.recipe == -1
    comptime assert Written.dyadic_recipe == -1
    assert_equal(Optimized.left_rank(), Written.left_rank())
    assert_equal(Optimized.right_rank(), Written.right_rank())
    for rank in [0, 1, 3]:
        assert_equal(Optimized.left_cell_rank(rank), Written.left_cell_rank(rank))
        assert_equal(Optimized.right_cell_rank(rank), Written.right_cell_rank(rank))


def check_addition_recipes() raises:
    comptime integers = "(_1 bind minus) of (((_1 bind minus) of left) minus right)"
    comptime floats = "left minus (negate of right)"
    check_dyadic_lookup[integers, 56]()
    check_dyadic_lookup[floats, 57]()
    for other in [
        "(1 bind minus) of (((_1 bind minus) of left) minus right)",
        "(_1 bind minus) of (((_1.0 bind minus) of left) minus right)",
        "(_1 bind minus) of (((_1 bind minus) of right) minus right)",
        "right minus (negate of right)",
        "left minus (negate of left)",
    ]:
        var ast = parse(String(other))
        assert_equal(ast.error, "")
        assert_equal(_recipe_index(ast, ast.root, Kind.DYAD), -1, other)
    var bits = jj.Noun(List[Bool]([False, True]))
    var matrix = jj.Noun(List[Int]([Int.MIN, Int.MAX, -1, 0])).with_shape([2, 2])
    for x in [matrix.copy(), bits.copy(), jj.Noun(0), jj.Noun(False)]:
        compare_dyad[integers](x, bits)
        compare_dyad[integers](bits, x)
        compare_dyad[floats](x, jj.Noun(-0.))
    compare_dyad[integers](jj.Noun(Int.MAX), jj.Noun(Int.MIN))
    compare_dyad[integers](bits, jj.Noun(List[Int]()).with_shape([2, 0]))
    compare_dyad[floats](jj.Noun(List[Float64]([0., -0.])), jj.Noun(1.))
    # A length-two prefix pairs with rows, even on a square matrix.
    var prefix = jj.Noun(List[Float64]([1., -1.]))
    var square = jj.Noun(List[Float64]([3., -0., 0., -3.])).with_shape([2, 2])
    compare_dyad[floats](square, prefix)
    compare_dyad[floats](prefix, square)
    compare_dyad[floats](square, square)
    compare_dyad[floats](jj.Noun(1.), square)
    compare_dyad[floats](square, jj.Noun(-0.))
    var empty = jj.Noun(List[Float64]()).with_shape([2, 0])
    compare_dyad[floats](empty, jj.Noun(-0.))
    compare_dyad[floats](jj.Noun(-0.), empty)
    compare_dyad[floats](empty, empty)
    # A trailing singleton expands under NumPy rules alone.
    compare_error[floats, True](square, prefix.with_shape([2, 1]))
    compare_dyad["(" + integers + ") rank 1"](matrix, jj.Noun(0))
    compare_error[integers, True](jj.Noun(Int.MIN), jj.Noun(-1))
    compare_error[integers, True](jj.Noun(Int.MAX), jj.Noun(1))
    assert_equal(diagnostic[integers, True, True](jj.Noun(Int.MAX), jj.Noun(1)),
                 "Int overflow in subtraction")
    compare_error[floats, True](jj.Noun(0.), jj.Noun(Int.MIN))
    compare_error[floats, True](jj.Noun(List[Float64]()), jj.Noun(Int.MIN))
    compare_error[floats, True](bits, jj.Noun(List[Float64]([1.])))
    compare_error[integers, True](bits, jj.Noun(List[Int]([1])))
    # Reflection on Float64 rounds differently. 1 + 2^-54 rounds to 1.
    compare_dyad[integers](jj.Noun(5.551115123125783e-17), jj.Noun(0))
    compare_dyad[integers](jj.Noun(-0.), jj.Noun(-0.))
    var extra = jj.Noun(Int.MIN)
    extra.bool_values.append(True)
    compare_dyad[integers](extra, jj.Noun(0))
    var env = Session()
    env.assign("x", matrix.copy())
    env.assign("y", bits.copy())
    compare_session["x (" + integers + ") y"](env)


def check_equality_recipe() raises:
    check_dyadic_lookup["(less nor greater) and (and bind ((less bind _) or (__ bind less)))", 38]()
    comptime phrase = "(less nor greater) and (and bind ((less bind _) or (0 bind less)))"
    check_dyadic_lookup[phrase, 52]()
    # In particular, neither less nor greater holds on a NaN.
    for other in [
        "less nor greater",
        "(less nor greater) and (and bind ((less bind _) or (less bind 0)))",
        "(less nor greater) and (and bind ((less bind _) or (0.0 bind less)))",
        "(less nor greater) and (or bind ((less bind _) or (__ bind less)))",
        "(less nor greater) and (and bind ((less bind __) or (__ bind less)))",
        "(less nor greater) and (and bind ((less bind _) and (__ bind less)))",
        "(less nor less) and (and bind ((less bind _) or (__ bind less)))",
    ]:
        var ast = parse(String(other))
        assert_equal(ast.error, "")
        assert_equal(_recipe_index(ast, ast.root, Kind.DYAD), -1, other)

    var bits: List[UInt64] = [
        0, 0x8000000000000000, 0x7ff0000000000000, 0xfff0000000000000,
        0x7ff8000000000011, 0xfff0000000000022,
    ]
    var values = List[Float64]()
    for raw in bits:
        values.append(bitcast[DType.float64](raw))
    values.append(1.0000000000000566)
    values.append(1.0000000000000568)
    var matrix = jj.Noun(values).with_shape([2, 4])
    var prefix = jj.Noun(List[Bool]([False, True]))
    for y in [matrix.copy(), prefix.copy(), jj.Noun(1.), jj.Noun(Int.MAX)]:
        compare_dyad[phrase](matrix, y)
        compare_dyad[phrase](y, matrix)
    compare_dyad["(" + phrase + ") rank 1"](matrix, matrix)
    compare_dyad[phrase](prefix, jj.Noun(List[Int]()).with_shape([2, 0, 3]))
    var triple = jj.Noun(List[Int]([1, 2, 3]))
    compare_error[phrase, True](prefix, triple)
    compare_error[phrase, True](triple, prefix)
    var env = Session()
    env.assign("x", matrix.copy())
    env.assign("y", prefix.copy())
    compare_session["x (" + phrase + ") y"](env)


def check_join_recipes() raises:
    check_dyadic_lookup["append rank _1", 30]()
    check_dyadic_lookup["append bind ((((reshape bind 1) of (0 bind less) of tally of shape) append shape) reshape ravel)", 31]()
    for other in [
        "append rank 1", "append rank _2", "append rank _1 0", "append rank _1 _1 0",
        "plus rank _1", "append bind laminate", "append bind (((1 bind append) of shape) reshape ravel)",
        "append bind ((((reshape bind 0) of (0 bind less) of tally of shape) append shape) reshape ravel)",
        "append bind ((((reshape bind 1) of (1 bind less) of tally of shape) append shape) reshape ravel)",
    ]:
        var ast = parse(String(other))
        assert_equal(ast.error, "")
        assert_equal(_recipe_index(ast, ast.root, Kind.DYAD), -1, other)
    var env = Session()
    env.assign("rows", jj.Noun(List[Int]([1, 2])))
    env.assign("keys", jj.Noun(List[Int]([3, 4])))
    compare_session["rows (append rank _1) keys"](env)
    compare_session["rows (ravel of (append rank _1)) keys"](env)
    compare_session["rows (append bind ((((reshape bind 1) of (0 bind less) of tally of shape) append shape) reshape ravel)) keys"](env)
    env.assign("keys", jj.Noun(List[Int]([3])))
    compare_session_error["rows (append rank _1) keys"](env, "rank frame agreement failed")


def check_insertion() raises:
    comptime root = jj.Expr[INSERTION].ast.root
    comptime assert _RECIPES[11].phrase == INSERTION
    comptime assert _Verb[INSERTION, root].dyadic_recipe == 11
    comptime assert _Verb[INSERTION, root].recipe == -1
    comptime assert _Verb[INSERTION, root, False, False].dyadic_recipe == -1
    comptime grouped = "((plus insert) of (plus bind 0)) of (less insert)"
    comptime assert _Verb[grouped, jj.Expr[grouped].ast.root].dyadic_recipe == 11
    for other in [
        "(plus insert) of (plus bind 0.0) of (less insert)",
        "(plus insert) of (plus bind 1) of (less insert)",
        "(plus insert) of (0 bind plus) of (less insert)",
        "(plus insert) of (plus bind 0) of (less_equal insert)",
    ]:
        var ast = parse(String(other))
        assert_equal(ast.error, "")
        assert_equal(_recipe_index(ast, ast.root, Kind.DYAD), -1)

    var big = 9007199254740992
    var rows = jj.Noun(List[Int]([Int.MIN, -2, -2, 0, big, big + 1, Int.MAX]))
    var keys = jj.Noun(List[Int]([Int.MIN, -2, 1, big, big + 1, Int.MAX]))
    for x in [rows.copy(), jj.Noun(List[Int]([3])), jj.Noun(List[Int]())]:
        for y in [jj.Noun(1), keys.copy(), keys.copy().with_shape([2, 3]),
                  jj.Noun(List[Int]()), jj.Noun(List[Int]()).with_shape([2, 0])]:
            assert_equal(_insertion_input(x, y), True)
            compare_dyad[INSERTION](x, y)
    same(jj.Expr[INSERTION].dyad(rows, keys), jj.Noun(List[Int]([0, 1, 4, 4, 5, 6])))
    var unsorted = jj.Noun(List[Int]([2, 0]))
    same(jj.Expr[INSERTION].dyad(unsorted, jj.Noun(1)), jj.Noun(1))
    for x in [
        unsorted.copy(), jj.Noun(List[Bool]([False, True])),
        jj.Noun(List[Float64]([0., 1.])), keys.copy().with_shape([2, 3]),
    ]:
        assert_equal(_insertion_input(x, keys), False)
        compare_dyad[INSERTION](x, keys)
    for y in [jj.Noun(1.), jj.Noun(True)]:
        assert_equal(_insertion_input(rows, y), False)
        compare_dyad[INSERTION](rows, y)
    var malformed = rows.copy()
    malformed.float_values.append(1.)
    assert_equal(_insertion_input(malformed, keys), False)
    assert_equal(_insertion_input(rows, malformed), False)


def check_pair_minimum() raises:
    comptime assert _RECIPES[42].phrase == PAIR_MINIMUM
    check_dyadic_lookup[PAIR_MINIMUM, 42]()
    comptime bad_axis = "(numpy.copysign numpy.copysign left) ((numpy.min axis 1 of append) rank 0) ((numpy.copysign numpy.copysign left) reflex)"
    for other in [
        bad_axis, "(numpy.copysign numpy.copysign left) ((numpy.min axis 0 of append) rank 0) ((numpy.copysign numpy.copysign left) reflex)",
        "(numpy.copysign numpy.copysign left) ((numpy.min of append) rank 1) ((numpy.copysign numpy.copysign left) reflex)",
        "(numpy.copysign numpy.copysign right) ((numpy.min of append) rank 0) ((numpy.copysign numpy.copysign left) reflex)",
        "(numpy.copysign numpy.copysign left) ((numpy.max of append) rank 0) ((numpy.copysign numpy.copysign left) reflex)",
    ]:
        var ast = parse(String(other))
        assert_equal(ast.error, "")
        assert_equal(_recipe_index(ast, ast.root, Kind.DYAD), -1, other)

    var x = jj.Noun(List[Float64]([-1.0, -0.0, 2.0]))
    var y = jj.Noun(List[Float64]([1.0, 0.0])).with_shape([2, 1])
    compare_dyad[PAIR_MINIMUM](x, y)
    compare_dyad[PAIR_MINIMUM](jj.Noun(-0.0), jj.Noun(0.0))
    compare_dyad[PAIR_MINIMUM](jj.Noun(List[Float64]()), y)
    compare_dyad["increment of (" + PAIR_MINIMUM + ")"](x, y)
    compare_error[bad_axis, True](x, y)
    compare_error[PAIR_MINIMUM, True](x, jj.Noun(List[Float64]([1.0, 2.0])))
    compare_error[PAIR_MINIMUM, True](jj.Noun(1), x)
    var short = y.copy()
    _ = short.float_values.pop()
    compare_error[PAIR_MINIMUM, True](short, x)
    compare_error[PAIR_MINIMUM, True](x, short)


def check_maximum() raises:
    comptime root = jj.Expr[MAXIMUM].ast.root
    comptime assert _RECIPES[12].phrase == MAXIMUM
    comptime assert _Verb[MAXIMUM, root].dyadic_recipe == 12
    comptime assert _Verb[MAXIMUM, root].recipe == -1
    comptime assert _Verb[MAXIMUM, root, False, False].dyadic_recipe == -1
    for other in [
        "numpy.negative of ((numpy.negative of right) numpy.minimum (numpy.negative of left))",
        "numpy.negative of ((numpy.negative of left) numpy.maximum (numpy.negative of right))",
        "numpy.negative of ((numpy.negative of left) numpy.minimum (numpy.absolute of right))",
    ]:
        var ast = parse(String(other))
        assert_equal(ast.error, "")
        assert_equal(_recipe_index(ast, ast.root, Kind.DYAD), -1)

    var x = jj.Noun(List[Float64]([-1.0, -0.0, 2.0]))
    var y = jj.Noun(List[Float64]([1.0, 0.0])).with_shape([2, 1])
    compare_dyad[MAXIMUM](x, y)
    compare_dyad[MAXIMUM](jj.Noun(-0.0), jj.Noun(0.0))
    compare_dyad[MAXIMUM](jj.Noun(List[Float64]()), y)
    compare_dyad["increment of numpy.negative of ((numpy.negative of left) numpy.minimum (numpy.negative of right))"](x, y)
    compare[MAXIMUM](x)
    compare_error[MAXIMUM, True](x, jj.Noun(List[Float64]([1.0, 2.0])))
    compare_error[MAXIMUM, True](jj.Noun(1), x)
    var bad = x.copy()
    bad.int_values.append(1)
    # Projections copy only active storage. The native validator rejects the
    # unused buffer, so fall back to the phrase and return its result.
    compare_dyad[MAXIMUM](bad, x)
    compare_dyad[MAXIMUM](y, bad)
    var short = y.copy()
    _ = short.float_values.pop()
    compare_error[MAXIMUM, True](short, x)
    compare_error[MAXIMUM, True](x, short)


def check_integer_recipes() raises:
    for other in [
        "(numpy.add insert) of (append bind 1) of ((plus bind 0) of ravel)",
        "(numpy.multiply insert) of (append bind 1.0) of ((plus bind 0) of ravel)",
        "(plus insert) of (append bind 0) of ((plus bind 0) of ravel)",
        "(times insert) of (append bind 1) of ((plus bind 0) of ravel)",
        "(numpy.add insert) of (append bind 0) of ravel",
        "(((numpy.multiply insert) of (append bind 1) of ((plus bind 0) of ravel)) suffix) of ravel",
        "(((numpy.add insert) of (append bind 0) of ((plus bind 0.0) of ravel)) prefix) of ravel",
    ]:
        var ast = parse(String(other))
        assert_equal(ast.error, "")
        assert_equal(_recipe_index(ast, ast.root), -1)
    var short = jj.Noun(List[Int]([7, 8, 9, 10])).with_shape([2, 2])
    _ = short.int_values.pop()
    var extra = jj.Noun(List[Int]([1, 2]))
    extra.bool_values.append(True)
    for y in [
        jj.Noun(Int.MIN), jj.Noun(True), jj.Noun(False),
        jj.Noun(List[Int]([Int.MAX, 1, Int.MIN, -1, 2, 3])).with_shape([2, 3]),
        jj.Noun(List[Bool]([True, True, False, True])).with_shape([2, 1, 2]),
        jj.Noun(List[Int]()).with_shape([1, 0, 2]), jj.Noun(List[Bool]()),
        short^, extra^, jj.Noun(-0.0),
        jj.Noun(List[Float64]([1e16, -1e16, 1.0])),
        jj.Noun(List[Float64]([1e308, 1e308, 0.0])),
    ]:
        compare[INTEGER_SUM](y)
        compare[INTEGER_PRODUCT](y)
        compare[INTEGER_CUMSUM](y)
        compare[INTEGER_CUMPROD](y)


def check_angle_match(phrase: String, index: Int) raises:
    var ast = parse(phrase)
    assert_equal(ast.error, "", phrase)
    assert_equal(_recipe_index(ast, ast.root), index, phrase)
    assert_equal(_recipe_index(ast, ast.root, Kind.DYAD), -1)


def check_angles(data: jj.Noun) raises:
    # The same rounded bits are a hit, including exponent notation. A
    # neighboring factor, reversed binding, or computed value is a miss.
    check_angle_match("times bind 1.7453292519943295e_2", 20)
    check_angle_match("times bind 5729577951308232.0e_14", 21)
    check_angle_match("times bind 0.017453292519943292", -1)
    check_angle_match("times bind 57.29577951308233", -1)
    check_angle_match("0.017453292519943295 bind times", -1)
    check_angle_match("* bind 57.29577951308232", -1)
    check_angle_match("sign bind 57.29577951308232", -1)
    check_angle_match("numpy.multiply bind 57.29577951308232", -1)
    check_angle_match("times bind 57.29577951308232 1.0", -1)
    check_angle_match("times bind (right 57.29577951308232)", -1)
    var extra = jj.Noun(List[Float64]([1.0, -0.0]))
    extra.int_values.append(1)
    for y in [
        data.copy(), data.with_shape([2, 1, 7]), data.at(1),
        jj.Noun(List[Float64]([-1.79e308, 1.79e308])),
        jj.Noun(List[Float64]()).with_shape([2, 0, 3]),
        jj.Noun(1.0).with_shape(List[Int](length=65, fill=1)),
        jj.Noun(List[Int]([Int.MIN, 0, 1, Int.MAX])),
        jj.Noun(List[Bool]([True, False])), extra^,
    ]:
        compare[RADIANS](y)
        compare[DEGREES](y)
    compare_error[RADIANS, True](data, data)
    compare_error[DEGREES, True](data, data)
    compare["(times bind 57.29577951308232) of (times bind 0.017453292519943295)"](data)
    var env = Session()
    env.assign("data", data.copy())
    compare_session["(times bind 0.017453292519943295) data"](env)
    compare_session["(times bind 57.29577951308232) data"](env)


def check_ravel_item(data: jj.Noun) raises:
    check_call["ravel laminate samples", 22]()
    comptime alias = jj.Expr["ravel @: laminate"].ast
    comptime assert _recipe_index(alias, alias.root) == 22
    comptime assert _recipe_index(alias, alias.root, Kind.DYAD) == -1
    for miss in ["ravel atop laminate", "laminate of ravel", "ravel of stitch",
                 "ravel of ,:", ", of laminate", "ravel of (laminate rank 0)"]:
        var ast = parse(miss)
        assert_equal(ast.error, "", miss)
        assert_equal(_recipe_index(ast, ast.root), -1, miss)
    for y in [
        data.copy(), data.with_shape([2, 1, 7]),
        jj.Noun(List[Int]([Int.MAX, 0, Int.MIN])),
        jj.Noun(List[Bool]([True, False])).with_shape([2, 1]),
        jj.Noun(List[Float64]()).with_shape([2, 0, 3]),
        jj.Noun(List[Int]()).with_shape([Int.MAX, Int.MAX, 0]),
        jj.Noun(7).with_shape(List[Int](length=65, fill=1)),
        jj.Noun(7), jj.Noun(True), jj.Noun(-0.0),
    ]:
        compare[RAVEL_ITEM](y)
        var flat = jj.Expr[RAVEL_ITEM].monad(y)
        same(flat, RavelAppend.monad(y))
        # Itemizing then copying also clears the inactive scalar fields.
        assert_equal(flat.int_value, 0)
        assert_equal(flat.bool_value, False)
        assert_equal(bitcast[DType.uint64](flat.float_value), 0)
    var rows = jj.Noun(List[Int]([1, 2, 3, 4])).with_shape([2, 2])
    compare_dyad[RAVEL_ITEM](rows, rows)
    compare["(ravel of laminate) rank 1"](rows)
    compare["(ravel of laminate) repeat 2"](rows)
    compare["reverse of ravel of laminate"](rows)
    compare["ravel of laminate of reverse"](rows)
    var env = Session()
    env.assign("samples", rows.copy())
    compare_session["ravel laminate samples"](env)
    compare_session["ravel (laminate samples)"](env)
    rows.float_values.append(1.0)
    compare[RAVEL_ITEM](rows)
    rows.float_values.clear()
    for dims in [List[Int]([3, 2]), List[Int]([-1, 2]), List[Int]([Int.MAX, 2])]:
        rows._dimensions = dims.copy()
        compare_error[RAVEL_ITEM, False](rows, rows)


def check_signed_grid() raises:
    for other in [
        String(SIGNED_GRID).replace("tail", "head"),
        String(SIGNED_GRID).replace("min bind _1", "min bind 0"),
        String(SIGNED_GRID).replace("plus table", "times table"),
        String(SIGNED_GRID).replace("behead", "curtail"),
    ]:
        var ast = parse(other)
        assert_equal(ast.error, "")
        assert_equal(_recipe_index(ast, ast.root), -1)
    var grid = parse(String(SIGNED_GRID))
    assert_equal(_recipe_index(grid, grid.root, Kind.DYAD), -1)
    var env = Session()
    env.assign("data", jj.Noun(List[Int]([2, -3, 4])))
    compare_session["(" + SIGNED_GRID + ") data"](env)
    for y in [
        jj.Noun(257), jj.Noun(List[Int]([64, -65])), jj.Noun(List[Int]([0, 2, -3])),
        jj.Noun(List[Int]([2, 1, -1, 2])).with_shape([2, 2]),
        jj.Noun(True), jj.Noun(List[Bool]()), jj.Noun(List[Float64]([-2., 3.])),
        jj.Noun(1.5), jj.Noun(Int.MIN),
    ]:
        check_monad_fallback[SIGNED_GRID](y)
    var malformed = jj.Noun(List[Int]([2, 3]))
    malformed.bool_values.append(False)
    check_monad_fallback[SIGNED_GRID](malformed)


def check_axis_fold(data: jj.Noun) raises:
    for other in [
        "((((iota of left) (times table) plus) insert) of ((append bind 0) of reverse of shape)) gather ravel",
        "((((iota of left) (plus table) times) insert) of ((append bind 0) of shape)) gather ravel",
        "((((iota of left) (plus table) times) insert) of ((append bind 1) of reverse of shape)) gather ravel",
    ]:
        var ast = parse(String(other))
        assert_equal(ast.error, "")
        assert_equal(_recipe_index(ast, ast.root), -1)
    var fold = parse(String(FOLD_AXES))
    assert_equal(_recipe_index(fold, fold.root, Kind.DYAD), -1)
    var matrix = data.with_shape([2, 7])
    compare[FOLD_AXES](matrix)
    var env = Session()
    env.assign("data", matrix.copy())
    compare_session["(" + FOLD_AXES + ") data"](env)
    compare["ravel of (" + FOLD_AXES + ")"](matrix)
    compare["(" + FOLD_AXES + ") rank 2"](data.with_shape([2, 1, 7]))
    matrix._dimensions[0] = 3
    compare_error[FOLD_AXES, False](matrix, matrix)


def check_flip_all(data: jj.Noun) raises:
    for other in ["shape reshape (ravel of reverse)", "shape reshape reverse", "shape reshape (reverse of shape)"]:
        var ast = parse(String(other))
        assert_equal(ast.error, "")
        assert_equal(_recipe_index(ast, ast.root), -1)
    for y in [
        data.with_shape([2, 1, 7]), data.at(6), jj.Noun(True), jj.Noun(Int.MIN),
        jj.Noun(List[Int]([Int.MIN, 5, 7, Int.MAX])).with_shape([2, 2]),
        jj.Noun(List[Bool]([True, True, False, True])).with_shape([1, 2, 2]),
        jj.Noun(List[Float64]()).with_shape([2, 0, 3]),
        jj.Noun(0).with_shape(List[Int](length=65, fill=1)),
        jj.Noun(List[Int]()).with_shape([Int.MAX, 0]),
    ]:
        compare[FLIP_ALL](y)
    var short = data.with_shape([2, 7])
    _ = short.float_values.pop()
    compare[FLIP_ALL](short)


def check_flat_take() raises:
    comptime root = jj.Expr[FLAT_TAKE].ast.root
    comptime assert _RECIPES[13].phrase == FLAT_TAKE
    comptime assert _Verb[FLAT_TAKE, root].dyadic_recipe == 13
    comptime assert _Verb[FLAT_TAKE, root].recipe == -1
    comptime assert _Verb[FLAT_TAKE, root, False, False].dyadic_recipe == -1
    for other in [
        "left gather (ravel of right)", "right gather left",
        "right gather (reverse of left)", "right gather (ravel of right)",
    ]:
        var ast = parse(String(other))
        assert_equal(ast.error, "")
        assert_equal(_recipe_index(ast, ast.root, Kind.DYAD), -1)
    var indices = jj.Noun(List[Int]([-4, -1, 0, 2])).with_shape([2, 2])
    var nan = bitcast[DType.float64](UInt64(0xfff8000000000042))
    var signaling = bitcast[DType.float64](UInt64(0x7ff0000000000017))
    var data = jj.Noun(List[Float64]([-0.0, 1.0, signaling, nan])).with_shape([2, 2])
    var empty = jj.Noun(List[Int]()).with_shape([0, 2])
    for x in [
        data^, jj.Noun(List[Int]([Int.MIN, 5, 7, Int.MAX])),
        jj.Noun(List[Bool]([True, False, False, True])),
    ]:
        compare_dyad[FLAT_TAKE](x, indices)
        compare_dyad[FLAT_TAKE](x, empty)
        compare_dyad[FLAT_TAKE](x, jj.Noun(-1))
        compare_dyad[FLAT_TAKE](x, jj.Noun(List[Bool]([True, False])))
        compare_dyad[FLAT_TAKE](x, jj.Noun(-1.0))
        compare_error[FLAT_TAKE, True](x, jj.Noun(0.5))
        compare_error[FLAT_TAKE, True](x, jj.Noun(List[Int]([0, 4])))
        compare_error[FLAT_TAKE, True](x, jj.Noun(Int.MIN))
        compare_error[FLAT_TAKE, True](x, jj.Noun(Int.MAX))
    compare_dyad[FLAT_TAKE](jj.Noun(-0.0), jj.Noun(List[Int]([-1, 0])))
    compare_dyad[FLAT_TAKE](empty, empty)
    compare_error[FLAT_TAKE, True](empty, jj.Noun(0))
    compare[FLAT_TAKE](jj.Noun(List[Int]([2, 0, 1])))
    compare_dyad["increment of (right gather (ravel of left))"](indices, indices)
    # Gather accepts more shapes than NumPy and ravel uses the active
    # length, even if the source's stored dimensions disagree.
    var deep = jj.Noun(0).with_shape(List[Int](length=65, fill=1))
    var wide = jj.Noun(List[Int]()).with_shape([Int.MAX, 0])
    compare_dyad[FLAT_TAKE](deep, deep)
    compare_dyad[FLAT_TAKE](wide, wide)
    var short = indices.copy()
    _ = short.int_values.pop()
    compare_dyad[FLAT_TAKE](short, jj.Noun(-1))
    compare_error[FLAT_TAKE, True](jj.Noun(List[Int]([0, 1, 2, 3])), short)


def check_copy() raises:
    comptime root = jj.Expr[COPY_ITEMS].ast.root
    comptime assert _RECIPES[14].phrase == COPY_ITEMS
    comptime assert _Verb[COPY_ITEMS, root].dyadic_recipe == 14
    comptime assert _Verb[COPY_ITEMS, root].recipe == -1
    comptime assert _Verb[COPY_ITEMS, root, False, False].dyadic_recipe == -1
    for other in [
        String(COPY_ITEMS).replace("prefix", "suffix"),
        String(COPY_ITEMS).replace("less_equal", "less"),
        String(COPY_ITEMS).replace("plus insert prefix", "times insert prefix"),
        String(COPY_ITEMS).replace("of left", "of right"),
    ]:
        var ast = parse(other)
        assert_equal(ast.error, "")
        assert_equal(_recipe_index(ast, ast.root, Kind.DYAD), -1)
    var x = jj.Noun(List[Int]([2, 0, 1]))
    var y = jj.Noun(List[Int]([10, 20, 30]))
    assert_equal(_copy_input(x, y), True)
    compare_dyad[COPY_ITEMS](x, y)
    compare_dyad[COPY_ITEMS](x, jj.Noun(List[Bool]([True, False, True])))
    compare_dyad[COPY_ITEMS](x, jj.Noun(List[Float64]([-0.0, 1.0, 2.0])).with_shape([3, 1, 1]))
    var empty = jj.Noun(List[Int]())
    compare_dyad[COPY_ITEMS](empty, empty)
    compare_dyad[COPY_ITEMS](jj.Noun(List[Int]([0, 0, 0])), y)
    compare_dyad[COPY_ITEMS](jj.Noun(List[Int]([2])), jj.Noun(List[Int]([42])))
    var no_columns = jj.Noun(List[Int]()).with_shape([1, 0])
    var huge = jj.Noun(List[Int]([Int.MAX // 8 + 1]))
    # Copy could return a huge leading extent with zero atoms. The
    # reference first needs an Int64 site vector that cannot fit.
    assert_equal(_copy_input(huge, no_columns), False)
    compare_error[COPY_ITEMS, True](huge, no_columns)
    compare_dyad[COPY_ITEMS](jj.Noun(2), y)
    compare_dyad[COPY_ITEMS](jj.Noun(List[Float64]([0.5, 0.5])), jj.Noun(List[Int]([10, 20])))
    compare_error[COPY_ITEMS, True](jj.Noun(List[Int]([1, 1])), jj.Noun(7))
    assert_equal(_copy_input(x, jj.Noun(4)), False)
    assert_equal(_copy_input(x.with_shape([1, 3]), y), False)
    var malformed = x.copy()
    malformed.bool_values.append(True)
    assert_equal(_copy_input(malformed, y), False)
    assert_equal(_copy_input(x, malformed), False)
    for outside in [
        jj.Noun(1), jj.Noun(List[Int]([1, 0])), jj.Noun(List[Int]([-1, 2, 0])),
        jj.Noun(List[Bool]([True, False, True])), jj.Noun(List[Float64]([1.0, 0.0, 1.0])),
        jj.Noun(List[Int]([Int.MAX, 0, 0])), jj.Noun(List[Int]([Int.MAX // 16, 0, 0])),
    ]:
        assert_equal(_copy_input(outside, y), False)
    compare_dyad[COPY_ITEMS](jj.Noun(List[Int]([1, 0])), y)
    compare_dyad[COPY_ITEMS](jj.Noun(List[Int]([-1, 2, 0])), y)
    compare_error[COPY_ITEMS, True](jj.Noun(List[Int]([0, 0, 0, 1])), y)


def samples() -> jj.Noun:
    var values = List[Float64]()
    var words: List[UInt64] = [
        0, 0x8000000000000000, 1, 0x8000000000000001,
        0x7ff0000000000000, 0xfff0000000000000,
        0x7ff80000000000aa, 0xfff80000000000bb,
        0x7ff00000000000cc, 0xfff00000000000dd,
    ]
    for bits in words:
        values.append(bitcast[DType.float64](bits))
    values.extend([-710., -1., 1., 710.])
    return jj.Noun(values^)


def check_statistics() raises:
    var matrix = jj.Noun(List[Float64]([1., 2., 3., 3., 4., 5.])).with_shape([2, 3])
    assert_equal(jj.Expr[WHOLE_MEAN].monad(matrix).as_float(), 3.)
    assert_equal(jj.Expr[POPULATION_VARIANCE].monad(matrix).as_float(), Float64(10.) / 6.)
    var malformed = jj.Noun(List[Float64]([1., 2.]))
    malformed.int_values.append(9)
    var malformed_shape = jj.Noun(List[Float64]([1., 2.]))
    malformed_shape._dimensions.append(3)
    for y in [
        matrix^, malformed^, malformed_shape^, samples(), jj.Noun(-0.),
        jj.Noun(List[Float64]()).with_shape([0, 3]),
        jj.Noun(List[Float64]([1.])).with_shape(List[Int](length=65, fill=1)),
        jj.Noun(List[Int]([Int.MAX, 1])), jj.Noun(List[Bool]([True, False])),
    ]:
        check_monad_fallback[WHOLE_MEAN](y)
        check_monad_fallback[POPULATION_VARIANCE](y)
    var integers = jj.Noun(List[Int]([1, 2]))
    assert_equal(jj.Expr[WHOLE_MEAN].monad(integers).as_float(), 1.5)


def check_reductions() raises:
    check_statistics()
    var data = samples()
    var empty = jj.Noun(List[Float64]()).with_shape([2, 0, 3])
    for y in [data.copy(), data.with_shape([2, 7]), empty^]:
        classifiers(y)
        compare[SIGMOID](y)
        compare["numpy.sqrt of numpy.var"](y)
        compare["numpy.sqrt of numpy.var axis _1"](y)
        compare["numpy.sqrt of numpy.var axis 0"](y)
        compare_error["numpy.sqrt of numpy.var axis 3", False](y, y)
        compare["numpy.any of ((numpy.isinf)  nor numpy.isnan)"](y)
    for i in range(data.length()):
        classifiers(data.at(i))
        compare[SIGMOID](data.at(i))
        compare["numpy.sqrt of numpy.var"](data.at(i))
        compare_error["numpy.sqrt of numpy.var axis 0", False](data.at(i), data.at(i))

    for y in [data.with_shape([2, 7]), jj.Noun(List[Int]([0, -1])).with_shape([1, 2]),
              jj.Noun(List[Bool]()).with_shape([2, 0])]:
        compare["numpy.count_nonzero axis _1 of (numpy.isinf and numpy.signbit)"](y)
        compare["numpy.all axis 0 of (numpy.isinf and (numpy.logical_not of numpy.signbit))"](y)
        compare_error["numpy.any axis 2 of (numpy.isinf nor numpy.isnan)", False](y, y)

    compare["(numpy.isinf nor numpy.isnan) rank 0"](data.with_shape([2, 7]))
    compare["(numpy.isinf and numpy.signbit) rank 1"](data.with_shape([2, 7]))
    var matrix = jj.Noun(List[Float64]([1., 3., 2., 8., 1., 3.])).with_shape([2, 3])
    compare["numpy.sqrt of numpy.var axis 0"](matrix)
    compare["numpy.sqrt of numpy.var axis _1"](matrix)
    compare["numpy.sqrt of numpy.var axis 1"](matrix)
    compare["(numpy.sqrt of numpy.var) rank 1"](matrix)
    compare_error["numpy.sqrt of numpy.var axis _1", True](matrix, matrix)
    compare_error["numpy.logical_not of numpy.all axis _3 of numpy.logical_not", False](matrix, matrix)
    compare_error["numpy.sum axis 2 of numpy.logical_not of numpy.logical_not", False](matrix, matrix)
    compare_error[ANY, True](matrix, matrix)
    compare_error[COUNT, True](matrix, matrix)
    compare["(numpy.logical_not of numpy.all of numpy.logical_not) rank 1"](matrix)
    truth_recipes(matrix)
    compare["(" + ALL_BY_INSERT + ") rank 1"](matrix)
    compare["(" + COUNT_BY_INSERT + ") rank 1"](matrix)
    # The raw phrases flatten before comparing. Native validation would
    # reject both of these shapes before reaching their elements.
    for unusual in [
        jj.Noun(List[Bool]([True])).with_shape(List[Int](length=65, fill=1)),
        jj.Noun(List[Float64]()).with_shape([0, Int.MAX // 8 + 1]),
    ]:
        compare[ALL_BY_INSERT](unusual)
        compare[COUNT_BY_INSERT](unusual)
    truth_recipes(jj.Noun(List[Bool]([True, False, False, False])).with_shape([2, 2]))
    truth_recipes(jj.Noun(List[Int]()).with_shape([2, 0, 3]))
    truth_recipes(jj.Noun(List[Bool]()).with_shape([0, 3]))
    truth_recipes(jj.Noun(-0.0))
    # Bool masks can fit even when widening empty output strides would overflow.
    var wide = jj.Noun(List[Bool]()).with_shape([0, Int.MAX // 8 + 1])
    compare[COUNT_LAST](wide)
    compare["numpy.sum axis _1 of numpy.signbit"](wide)
    compare_error["numpy.sum axis 0 of numpy.isfinite", False](wide, wide)
    compare_error["numpy.sum axis _3 of numpy.isfinite", False](matrix, matrix)
    compare_error["numpy.sum of numpy.signbit", True](matrix, matrix)
    compare_error["numpy.sum axis 0 of numpy.logical_not of numpy.logical_not", False](wide, wide)
    var malformed = matrix.copy()
    malformed._dimensions[1] = 4
    compare_error[RANGE_LAST, False](malformed, malformed)
    # Ravel discards the inconsistent dimensions and keeps the atoms.
    compare[ALL_BY_INSERT](malformed)
    compare[COUNT_BY_INSERT](malformed)
    compare_error["numpy.sqrt of numpy.var axis _1", False](malformed, malformed)
    var env = Session()
    env.assign("matrix", matrix.copy())
    compare_session["(numpy.sqrt of numpy.var axis _1) matrix"](env)
    for y in [
        data.copy(), data.with_shape([7, 2]), jj.Noun(List[Float64]()).with_shape([2, 0]),
        jj.Noun(List[Int]([Int.MIN, -1, 0, Int.MAX])),
        jj.Noun(List[Bool]([False, True])), jj.Noun(List[Int]()),
        jj.Noun(List[Bool]()), jj.Noun(True), jj.Noun(1),
    ]:
        classifiers(y)
        truth_recipes(y)
        env.assign("samples", y.copy())
        compare_session["(numpy.logical_not of numpy.any of numpy.logical_not) samples"](env)
        compare_session["(numpy.isinf nor numpy.isnan) samples"](env)
        if not y.is_float64():
            compare_error[RANGE, False](y, y)
            compare_error[SIGMOID, False](y, y)
            compare_error["numpy.sqrt of numpy.var", False](y, y)
    data.rank = 4
    for invalid in [jj.Noun(False), jj.Noun(1), jj.Noun(List[Float64]())]:
        compare_error[SKIP_MINIMUM, False](invalid, invalid)
    compare_error[SIGMOID, False](data, data)
    compare_error["numpy.sqrt of numpy.var", False](data, data)
    var foreign = jj.Noun(True)
    foreign.float_values.append(2.)
    var scalar = jj.Noun(5.)
    scalar.float_values.append(0.)
    var negative = jj.Noun(List[Bool]()).with_shape([3, 0])
    negative._dimensions[0] = -1
    for bad in [
        data^, foreign^, scalar^, negative^,
        jj.Noun(-1).with_shape(List[Int](length=65, fill=1)),
        jj.Noun(List[Float64]()).with_shape([0, Int.MAX // 8 + 1]),
    ]:
        compare_error["numpy.sum axis _1 of numpy.isfinite", False](bad, bad)
        compare_error[ANY_LAST, False](bad, bad)
        compare_error[ALL_FIRST, False](bad, bad)
        compare_error[COUNT_LAST, False](bad, bad)
        compare_error["numpy.isinf nor numpy.isnan", False](bad, bad)
        compare_error["numpy.isinf and numpy.signbit", False](bad, bad)
        compare_error["numpy.isinf and (numpy.logical_not of numpy.signbit)", False](bad, bad)
        compare_error["numpy.any of (numpy.isinf nor numpy.isnan)", False](bad, bad)


def main() raises:
    # Run the complete file by default. The Pixi task bounds peak compiler
    # memory by specializing one group per invocation.
    comptime group = get_defined_string["MOJJ_RECIPE_GROUP", "all"]()
    comptime arrays = group == "all" or group == "arrays"
    comptime lookup = group == "all" or group == "lookup"
    comptime numeric = group == "all" or group == "numeric"
    comptime reductions = group == "all" or group == "reductions"
    comptime assert arrays or lookup or numeric or reductions, "Unknown recipe group"
    comptime if arrays:
        check_copy()
        check_flat_take()
        check_pair_minimum()
        check_maximum()
        check_insertion()
        check_join_recipes()
        check_equality_recipe()
        check_addition_recipes()
        check_difference_recipes()
    comptime if lookup:
        check_lookup()
        check_mask_expansions()
        check_pattern_reuse()
        check_prefixes()
        check_calls()
        check_dyadic_calls()
    comptime if numeric:
        var data = samples()
        check_predicate_bodies(data)
        check_signbit_recipe(data)
        check_magnitude_recipes(data)
        check_mask_recipes(data)
        check_integer_recipes()
        check_softplus(data)
        check_flip_all(data)
        check_signed_grid()
        check_axis_fold(data)
        check_ravel_item(data)
        check_angles(data)
        check_range(data)
        check_panels(data)
    comptime if reductions:
        check_reductions()
    print("Checked recipes agree with the written trees.")
