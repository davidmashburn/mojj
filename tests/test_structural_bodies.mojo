"""Contract probes for structural reference bodies; no large allocations.

The written laminate and stitch bodies construct fresh scalar slots.
The names preserve the active scalar slot when reshaping a scalar. The malformed-input tests preserve the native word's
behavior and record where direct body execution needs a guard.
"""

from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.sys import size_of
from std.testing import assert_equal, assert_true

import mojj as jj
from mojj._numpy_verbs import NumpyVerb
from mojj._optimizer import _Syntax
from mojj._recipes import _IOTA
from mojj._syntax import Kind
from mojj._verb_base import Verb
from mojj.arrays import Curtail, Drop, Head, Tail, Iota, Laminate, ReverseRotate, Stitch, Transpose
from mojj.nouns import NounDType
from mojj.strings import _Verb, _fits_iota_fold, _fits_reverse_indices, _fits_transpose_grid
from mojj.verbs import Tally
from test_reference_expr import same
from test_composed_folds import compare_error


comptime BEHEAD_BODY = "1 bind drop"
comptime CURTAIL_BODY = "_1 bind drop"
comptime HEAD_BODY = "(0 bind gather) of (1 bind take)"
comptime TAIL_BODY = "(0 bind gather) of (_1 bind take)"
comptime TALLY_BODY = "head of (append bind 1) of shape"
comptime LAMINATE_BODY = "((1 bind append) of shape) reshape ravel"
comptime STITCH_BODY = "(tally append ((times insert) of behead of shape)) reshape ravel"
comptime DIFF_NUMERIC_BODY = "(behead minus curtail) rank 1"
comptime DIFF_BOOL_BODY = "(behead unequal curtail) rank 1"
comptime NUMPY_TRANSPOSE_BODY = "transpose"
comptime NUMPY_FLIP_BODY = "shape reshape (reverse of ravel)"
comptime NUMPY_FLIPUD_BODY = "reverse"
comptime NUMPY_FLIPLR_BODY = "reverse rank _1"


def same_storage(actual: jj.Noun, expected: jj.Noun) raises:
    """Check public storage too: visible equality alone misses scalar fields."""
    same(actual, expected)
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual._dimensions, expected._dimensions)
    assert_equal(actual.int_value, expected.int_value)
    assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    assert_equal(actual.bool_value, expected.bool_value)
    assert_equal(actual.int_values, expected.int_values)
    assert_equal(actual.bool_values, expected.bool_values)
    assert_equal(len(actual.float_values), len(expected.float_values))
    for i in range(len(actual.float_values)):
        assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def check[word: StringLiteral, body: StringLiteral, Native: Verb](y: jj.Noun) raises:
    comptime V = _Verb[word, jj.Expr[word].ast.root, False, False]
    comptime assert V.definition >= 0
    assert_equal(V.monad_rank(), Native.monad_rank())
    assert_equal(V.left_rank(), Native.left_rank())
    assert_equal(V.right_rank(), Native.right_rank())
    var native = Native.monad(y)
    var written = jj.Expr[body, optimize=False].monad(y)
    same_storage(jj.Expr[word, optimize=False].monad(y), native)
    same_storage(jj.Expr[word].monad(y), native)
    assert_equal(jj.Expr[word].describe(), jj.Expr[word, optimize=False].describe())
    same(written, native)
    comptime if word in ("head", "tail"):
        same_storage(jj.Expr[body].monad(y), written)
        assert_equal(jj.Expr[body].describe(), jj.Expr[body, optimize=False].describe())
    comptime if word in ("laminate", "stitch"):
        if y.is_scalar():
            # with_shape retains the old active scalar field after itemizing;
            # reshape builds a fresh vector whose inactive scalars are zero.
            assert_equal(written.int_value, 0)
            assert_equal(bitcast[DType.uint64](written.float_value), UInt64(0))
            assert_equal(written.bool_value, False)
            if y.is_int():
                assert_equal(native.int_value, y.int_value)
            elif y.is_float64():
                assert_equal(bitcast[DType.uint64](native.float_value), bitcast[DType.uint64](y.float_value))
            else:
                assert_equal(native.bool_value, y.bool_value)
        else:
            same_storage(written, native)
    else:
        same_storage(written, native)


def check_all(y: jj.Noun) raises:
    check["behead", BEHEAD_BODY, Drop](y)
    check["curtail", CURTAIL_BODY, Curtail](y)
    check["head", HEAD_BODY, Head](y)
    check["tail", TAIL_BODY, Tail](y)
    check["tally", TALLY_BODY, Tally](y)
    check["laminate", LAMINATE_BODY, Laminate](y)
    check["stitch", STITCH_BODY, Stitch](y)
    check_permutations(y)


def check_valid_inputs() raises:
    for y in [
        jj.Noun(7), jj.Noun(0), jj.Noun(Int.MIN), jj.Noun(Int.MAX),
        jj.Noun(True), jj.Noun(False), jj.Noun(-0.), jj.Noun(0.),
        jj.Noun(bitcast[DType.float64](UInt64(0x7ff8000000000011))),
        jj.Noun(bitcast[DType.float64](UInt64(0xfff0000000000022))),
        jj.Noun(List[Int]()), jj.Noun(List[Float64]()), jj.Noun(List[Bool]()),
        jj.Noun(List[Int]([7])), jj.Noun(List[Float64]([-0.])), jj.Noun(List[Bool]([True])),
        jj.Noun(List[Int]([Int.MIN, -1, 0, Int.MAX])),
        jj.Noun(List[Bool]([True, False, False, True])),
        jj.Noun(List[Int]([1, 2, 3, 4])).with_shape([2, 2]),
        jj.Noun(List[Bool]([True, False, False, True])).with_shape([2, 2]),
        jj.Noun(List[Int]([1, 2, 3, 4])).with_shape([1, 2, 2]),
        jj.Noun(List[Int]([7])).with_shape([1, 1, 1]),
        jj.Noun(List[Int]()).with_shape([0, 2]),
        jj.Noun(List[Float64]()).with_shape([2, 0]),
        jj.Noun(List[Bool]()).with_shape([0, 0]),
        jj.Noun(List[Float64]()).with_shape([0, 2, 3]),
        jj.Noun(List[Int]()).with_shape([2, 0, 3]),
        jj.Noun(List[Bool]()).with_shape([2, 3, 0]),
    ]:
        check_all(y)

    var special = jj.Noun(List[Float64]([
        0., -0., 5e-324, -5e-324, inf[DType.float64](), -inf[DType.float64](),
        bitcast[DType.float64](UInt64(0x7ff8000000000011)),
        bitcast[DType.float64](UInt64(0xfff0000000000022)),
    ]))
    check_all(special)
    check_all(special.with_shape([2, 4]))
    check_all(special.with_shape([2, 2, 2]))

    # Inactive scalar slots are public and accepted by storage validation.
    var extra_scalar_fields = jj.Noun(7)
    extra_scalar_fields.float_value = -0.
    extra_scalar_fields.bool_value = True
    check_all(extra_scalar_fields)
    extra_scalar_fields = jj.Noun(List[Int]([4, 8]))
    extra_scalar_fields.int_value = 91
    extra_scalar_fields.float_value = -0.
    extra_scalar_fields.bool_value = True
    check_all(extra_scalar_fields)
    extra_scalar_fields = jj.Noun(-0.)
    extra_scalar_fields.int_value = 91
    extra_scalar_fields.bool_value = True
    check_all(extra_scalar_fields)


def monad_error[source: StringLiteral, optimize: Bool = False](y: jj.Noun) -> String:
    try:
        _ = jj.Expr[source, optimize=optimize].monad(y)
    except e:
        return String(e)
    return ""


def native_monad_error[Native: Verb](y: jj.Noun) -> String:
    try:
        _ = Native.monad(y)
    except e:
        return String(e)
    return ""


def malformed[word: StringLiteral, body: StringLiteral, Native: Verb](
    y: jj.Noun, expected_native_error: String, expected_body_error: String,
) raises:
    assert_equal(native_monad_error[Native](y), expected_native_error)
    assert_equal(monad_error[word](y), expected_native_error)
    assert_equal(monad_error[body](y), expected_body_error)
    comptime if word in ("head", "tail"):
        assert_equal(monad_error[body, True](y), expected_body_error)
    if expected_native_error == "":
        same_storage(jj.Expr[word, optimize=False].monad(y), Native.monad(y))
    if expected_body_error == "" and expected_native_error == "":
        same(jj.Expr[body, optimize=False].monad(y), Native.monad(y))


def check_malformed_inputs() raises:
    var empty = jj.Noun(List[Int]()).with_shape([0, Int.MAX, 2])
    var overflow = "shape atom count overflows Int"
    var product = "Int overflow in multiplication"
    malformed["stitch", STITCH_BODY, Stitch](empty, overflow, product)
    # The trailing zero factor saves the native product, but comes too
    # late for the right fold. No allocation depends on the large extent.
    for rows in [0, 1, Int.MAX]:
        var matrix = jj.Noun(List[Int]()).with_shape([rows, 0, Int.MAX, 2])
        malformed["stitch", STITCH_BODY, Stitch](matrix, "", product)
        same_storage(jj.Expr[",.", optimize=False].monad(matrix),
                     jj.Noun(List[Int]()).with_shape([rows, 0]))
    malformed["head", HEAD_BODY, Head](empty, overflow, overflow)
    malformed["tail", TAIL_BODY, Tail](empty, overflow, overflow)

    # Native scalar head/tail copy and normalize storage. Taking a scalar
    # validates active storage, so the written bodies reject this input.
    var y = jj.Noun(7)
    y.int_values.append(99)
    malformed["head", HEAD_BODY, Head](y, "", "malformed Int64 noun storage")
    malformed["tail", TAIL_BODY, Tail](y, "", "malformed Int64 noun storage")
    malformed["behead", BEHEAD_BODY, Drop](y, "malformed Int64 noun storage", "malformed Int64 noun storage")
    malformed["curtail", CURTAIL_BODY, Curtail](y, "malformed Int64 noun storage", "malformed Int64 noun storage")
    malformed["tally", TALLY_BODY, Tally](y, "", "")
    malformed["laminate", LAMINATE_BODY, Laminate](y, "", "")

    # Nonempty stale vector dimensions are ignored by dims() and by with_shape;
    # selecting an item validates and rejects them before reading storage.
    y = jj.Noun(List[Int]([4, 8]))
    y._dimensions = [2]
    malformed["behead", BEHEAD_BODY, Drop](y, "malformed Int64 noun shape", "malformed Int64 noun shape")
    malformed["curtail", CURTAIL_BODY, Curtail](y, "malformed Int64 noun shape", "malformed Int64 noun shape")
    malformed["head", HEAD_BODY, Head](y, "malformed Int64 noun shape", "malformed Int64 noun shape")
    malformed["tail", TAIL_BODY, Tail](y, "malformed Int64 noun shape", "malformed Int64 noun shape")
    malformed["tally", TALLY_BODY, Tally](y, "", "")
    malformed["laminate", LAMINATE_BODY, Laminate](y, "", "")

    # Shape and active atom count disagree, but all metadata accesses are safe.
    y = jj.Noun(List[Int]([4, 8])).with_shape([1, 2])
    y._dimensions = [2, 2]
    malformed["behead", BEHEAD_BODY, Drop](y, "malformed Int64 noun shape", "malformed Int64 noun shape")
    malformed["curtail", CURTAIL_BODY, Curtail](y, "malformed Int64 noun shape", "malformed Int64 noun shape")
    malformed["head", HEAD_BODY, Head](y, "malformed Int64 noun shape", "malformed Int64 noun shape")
    malformed["tail", TAIL_BODY, Tail](y, "malformed Int64 noun shape", "malformed Int64 noun shape")
    malformed["tally", TALLY_BODY, Tally](y, "", "")
    malformed["laminate", LAMINATE_BODY, Laminate](y, "shape does not match noun atom count", "")

    y = jj.Noun(7)
    y._dimensions = [2]
    malformed["behead", BEHEAD_BODY, Drop](y, "malformed Int64 noun shape", "malformed Int64 noun shape")
    malformed["curtail", CURTAIL_BODY, Curtail](y, "malformed Int64 noun shape", "malformed Int64 noun shape")
    malformed["head", HEAD_BODY, Head](y, "", "malformed Int64 noun shape")
    malformed["tail", TAIL_BODY, Tail](y, "", "malformed Int64 noun shape")
    malformed["laminate", LAMINATE_BODY, Laminate](y, "shape does not match noun atom count", "")
    same_storage(jj.Expr["tally", optimize=False].monad(y), Tally.monad(y))
    same_storage(Tally.monad(y), jj.Noun(1))
    same_storage(jj.Expr[TALLY_BODY, optimize=False].monad(y), jj.Noun(2))

    # Negative rank is safe here: buffers and dimensions are tiny, and no
    # test permits an unchecked source access. Tally's rank shortcut differs.
    y = jj.Noun(List[Int]([4, 8]))
    y.rank = -1
    malformed["head", HEAD_BODY, Head](y, "take/drop count has too many axes", "take/drop count has too many axes")
    malformed["tail", TAIL_BODY, Tail](y, "take/drop count has too many axes", "take/drop count has too many axes")
    same_storage(jj.Expr["tally", optimize=False].monad(y), Tally.monad(y))
    same_storage(Tally.monad(y), jj.Noun(2))
    same_storage(jj.Expr[TALLY_BODY, optimize=False].monad(y), jj.Noun(1))
    malformed["laminate", LAMINATE_BODY, Laminate](y, "shape does not match noun atom count", "")
    y._dimensions = [2]
    malformed["behead", BEHEAD_BODY, Drop](y, "malformed Int64 noun rank", "take/drop count has too many axes")
    malformed["curtail", CURTAIL_BODY, Curtail](y, "malformed Int64 noun rank", "take/drop count has too many axes")
    malformed["head", HEAD_BODY, Head](y, "malformed Int64 noun rank", "take/drop count has too many axes")
    malformed["tail", TAIL_BODY, Tail](y, "malformed Int64 noun rank", "take/drop count has too many axes")


def dyad_error[source: StringLiteral](x: jj.Noun, y: jj.Noun) -> String:
    try:
        _ = jj.Expr[source, optimize=False].dyad(x, y)
    except e:
        return String(e)
    return ""


def has_body[word: StringLiteral]() -> Bool:
    return _Verb[word, jj.Expr[word].ast.root, False, False].definition >= 0


def check_roles_and_aliases() raises:
    comptime assert has_body["}."]() and has_body["}:"]()
    comptime assert has_body["{."]() and has_body["{:"]()
    comptime assert has_body["#"]() and has_body[",:"]()
    comptime assert not has_body["drop"]() and not has_body["take"]()
    comptime assert not has_body["copy"]() and not has_body["filter"]()
    var y = jj.Noun(List[Int]([4, 8, 12, 16])).with_shape([2, 2])
    same_storage(jj.Expr["}.", optimize=False].monad(y), Drop.monad(y))
    same_storage(jj.Expr["}:", optimize=False].monad(y), Curtail.monad(y))
    same_storage(jj.Expr["{.", optimize=False].monad(y), Head.monad(y))
    same_storage(jj.Expr["{:", optimize=False].monad(y), Tail.monad(y))
    same_storage(jj.Expr["#", optimize=False].monad(y), Tally.monad(y))
    same_storage(jj.Expr[",:", optimize=False].monad(y), Laminate.monad(y))
    same_storage(jj.Expr[",.", optimize=False].monad(y), Stitch.monad(y))
    same_storage(jj.Expr[",.", optimize=False].dyad(y, y), Stitch.dyad(y, y))
    same_storage(jj.Expr["stitch", optimize=False].dyad(y, y), Stitch.dyad(y, y))
    var one = jj.Noun(1)
    var pair = jj.Noun(List[Int]([1, 2]))
    same_storage(jj.Expr["drop", optimize=False].dyad(one, y), Drop.dyad(one, y))
    same_storage(jj.Expr["}.", optimize=False].dyad(one, y), Drop.dyad(one, y))
    same_storage(jj.Expr["take", optimize=False].dyad(one, y), Head.dyad(one, y))
    same_storage(jj.Expr["{.", optimize=False].dyad(one, y), Head.dyad(one, y))
    same_storage(jj.Expr["copy", optimize=False].dyad(pair, y), Tally.dyad(pair, y))
    same_storage(jj.Expr["filter", optimize=False].dyad(pair, y), Tally.dyad(pair, y))
    same_storage(jj.Expr["#", optimize=False].dyad(pair, y), Tally.dyad(pair, y))
    same_storage(jj.Expr["laminate", optimize=False].dyad(one, y), Laminate.dyad(one, y))
    same_storage(jj.Expr[",:", optimize=False].dyad(one, y), Laminate.dyad(one, y))
    for diagnostic in [
        dyad_error["behead"](one, y), dyad_error["head"](one, y),
        dyad_error["tally"](one, y),
    ]:
        assert_true("takes one argument" in diagnostic)
    assert_equal(dyad_error["tail"](one, y), "unsupported array dyad")
    assert_equal(dyad_error["{:"](one, y), "unsupported array dyad")
    assert_equal(dyad_error["curtail"](one, y), "unsupported array dyad")
    assert_equal(dyad_error["}:"](one, y), "unsupported array dyad")
    for diagnostic in [monad_error["drop"](y), monad_error["take"](y), monad_error["copy"](y)]:
        assert_true("takes two arguments" in diagnostic)


comptime LEADING = "shape reshape ((ravel of iota of ((negate of tally) append (behead of shape))) gather ravel)"


comptime FOLD_AXES = "((((iota of left) (plus table) times) insert) of ((append bind 0) of reverse of shape)) gather ravel"


def check_iota() raises:
    comptime V = _Verb["iota", jj.Expr["iota"].ast.root, False, False]
    comptime assert has_body["iota"]() and has_body["i."]()
    comptime Fast = _Verb[_IOTA.phrase, _Syntax[_IOTA.phrase].ast.root]
    comptime assert Fast.recipe >= 0
    assert_true(_fits_iota_fold([256, -16]))
    assert_true(_fits_iota_fold[False]([257, -17]))
    for extent in [Int.MIN, Int.MAX, 0]:
        assert_true(not _fits_iota_fold[False]([extent]))
    assert_true(not _fits_iota_fold[False]([2, Int.MAX // size_of[jj.Noun]()]))
    for extent in [257, -257, 0, Int.MIN]:
        assert_true(not _fits_iota_fold([extent]))
    assert_true(not _fits_iota_fold([256, 17]))
    assert_true(not _fits_iota_fold([Int.MAX, 0]))
    # Every signed control vector of length 0...4 over -3...3. Include
    # raw folds on bounded empty axes even when the name skips the grid.
    var cases = 1
    for rank in range(5):
        for code in range(cases):
            var rest = code
            var dims = List[Int]()
            for _ in range(rank):
                dims.append(rest % 7 - 3)
                rest //= 7
            var y = jj.Noun(dims^)
            var native = Iota.monad(y)
            same_storage(jj.Expr["iota", optimize=False].monad(y), native)
            same_storage(V._evaluate_body[_IOTA.phrase](y), native)
            same_storage(Fast.monad(y), native)
        cases *= 7
    for y in [
        jj.Noun(True), jj.Noun(False), jj.Noun(-4), jj.Noun(256), jj.Noun(-257),
        jj.Noun(List[Int]([256, -16])), jj.Noun(List[Int]([256, -17])),
        jj.Noun(List[Float64]([-2.0000000000000004, 3.])), jj.Noun(List[Float64]()),
        jj.Noun(List[Bool]([True, True])), jj.Noun(List[Bool]([True, False])),
        jj.Noun(List[Int]([2, 3, -2, 3])).with_shape([2, 2]),
        jj.Noun(List[Int]([0, Int.MAX, Int.MAX])), jj.Noun(List[Int]([Int.MAX, 2, 0])),
        jj.Noun(List[Int](length=65, fill=-1)),
    ]:
        same_storage(jj.Expr["i.", optimize=False].monad(y), Iota.monad(y))
    for y in [jj.Noun(2.5), jj.Noun(inf[DType.float64]()), jj.Noun(List[Float64]([0., 1.5]))]:
        named_failure["iota", Iota](y, "iota requires an integer within Int64 range")
    named_failure["iota", Iota](jj.Noun(List[Int]([0, Int.MIN])), "array extent exceeds Int64 range")
    named_failure["iota", Iota](jj.Noun(List[Int]([Int.MAX, 2])), "shape atom count overflows Int")
    named_failure["iota", Iota](jj.Noun(Int.MAX), "array storage byte count overflows Int")


def check_axis_order(y: jj.Noun, bounded: Bool = True) raises:
    var native = Transpose.monad(y)
    same_storage(jj.Expr["transpose", optimize=False].monad(y), native)
    same_storage(jj.Expr["|:", optimize=False].monad(y), native)
    if bounded:
        same_storage(jj.Expr["numpy.transpose", optimize=False].monad(y), native)
        var written = jj.Expr[FOLD_AXES, optimize=False].monad(y)
        same_storage(written, native)
        same_storage(jj.Expr[FOLD_AXES].monad(y), written)
        same_storage(jj.Expr[FOLD_AXES, optimize=False].monad(written), y)


def check_rearrangements(y: jj.Noun, bounded: Bool = True) raises:
    check_axis_order(y, bounded)
    var native = ReverseRotate.monad(y)
    var written = jj.Expr[LEADING, optimize=False].monad(y)
    same_storage(written, native)
    same_storage(jj.Expr[LEADING].monad(y), native)
    same_storage(jj.Expr["reverse", optimize=False].monad(y), native)
    same_storage(jj.Expr["|.", optimize=False].monad(y), native)
    same_storage(jj.Expr[LEADING, optimize=False].monad(written), y)


def check_permutation_shapes() raises:
    comptime assert _Verb[LEADING, jj.Expr[LEADING].ast.root].recipe >= 0
    comptime assert _Verb["reverse", jj.Expr["reverse"].ast.root, False, False].definition >= 0
    comptime assert _Verb["rotate", jj.Expr["rotate"].ast.root, False, False].definition == -1
    comptime assert _fits_reverse_indices(Int.MAX // 8)
    comptime assert not _fits_reverse_indices(Int.MAX // 8 + 1)
    comptime assert has_body["transpose"]()
    comptime assert _Verb[FOLD_AXES, jj.Expr[FOLD_AXES].ast.root].recipe >= 0
    comptime assert not _fits_transpose_grid(0) and not _fits_transpose_grid(Int.MAX)
    comptime assert _fits_transpose_grid(1)
    # Enumerate ranks zero through four, with each axis in 0...3.
    for rank in range(5):
        for code in range(1 << (2 * rank)):
            var dims = List[Int]()
            var n = 1
            for axis in range(rank):
                var dim = (code >> (2 * axis)) % 4
                dims.append(dim)
                n *= dim
            var ints = List[Int]()
            var floats = List[Float64]()
            var bools = List[Bool]()
            for i in range(n):
                ints.append(Int.MAX - i if i % 2 else Int.MIN + i)
                floats.append(-0. if i % 3 == 0 else bitcast[DType.float64](UInt64(0x7ff8000000000000) + UInt64(i)))
                bools.append(i % 3 == 1)
            check_rearrangements(jj.Noun(ints^).with_shape(dims))
            check_rearrangements(jj.Noun(floats^).with_shape(dims))
            check_rearrangements(jj.Noun(bools^).with_shape(dims))
    check_rearrangements(jj.Noun(List[Int]()).with_shape([Int.MAX, 2, 0]), False)
    check_rearrangements(jj.Noun(List[Bool]()).with_shape([0, Int.MAX, Int.MAX, 0]), False)
    check_rearrangements(jj.Noun(List[Float64]()).with_shape([Int.MAX, 0]), False)
    var stale = jj.Noun(List[Int]()).with_shape([0, 3])
    stale._dimensions = [0, -1]
    # The empty native operation copies these dimensions. The written
    # reshape rejects them, so both directions must retain their own checks.
    same_storage(jj.Expr["reverse", optimize=False].monad(stale), ReverseRotate.monad(stale))
    compare_error[LEADING, False](stale, stale)
    var rows = jj.Noun(List[Int]([0, 1, 2, 3])).with_shape([2, 2])
    var one = jj.Noun(1)
    same_storage(jj.Expr["|:", optimize=False].dyad(one, rows), Transpose.dyad(one, rows))
    var vector = jj.Noun(List[Int]([4, 8]))
    vector.int_value = 73
    check_axis_order(vector, False)
    same_storage(jj.Expr[FOLD_AXES].monad(vector), jj.Expr[FOLD_AXES, optimize=False].monad(vector))
    rows._dimensions[0] = 3
    named_failure["transpose", Transpose](rows, "malformed Int64 noun shape")
    rows._dimensions[0] = 2
    same_storage(jj.Expr["|.", optimize=False].dyad(one, rows), ReverseRotate.dyad(one, rows))
    same_storage(jj.Expr["rotate", optimize=False].dyad(one, rows), ReverseRotate.dyad(one, rows))


def check_named[word: StringLiteral, body: StringLiteral, Native: Verb](
    y: jj.Noun, check_body: Bool = True,
) raises:
    comptime Reference = _Verb[word, jj.Expr[word].ast.root, False, False]
    comptime assert Reference.definition >= 0
    comptime assert Reference.dyadic_definition == -1
    assert_equal(Reference.monad_rank(), Native.monad_rank())
    assert_equal(Reference.left_rank(), Native.left_rank())
    assert_equal(Reference.right_rank(), Native.right_rank())
    for rank in [0, 1, 3]:
        assert_equal(Reference.monad_cell_rank(rank), Native.monad_cell_rank(rank))
        assert_equal(Reference.left_cell_rank(rank), Native.left_cell_rank(rank))
        assert_equal(Reference.right_cell_rank(rank), Native.right_cell_rank(rank))
    var native = Native.monad(y)
    same_storage(jj.Expr[word, optimize=False].monad(y), native)
    same_storage(jj.Expr[word].monad(y), native)
    assert_equal(jj.Expr[word].describe(), String(word))
    assert_equal(jj.Expr[word].describe(), jj.Expr[word, optimize=False].describe())
    if check_body:
        var written = jj.Expr[body, optimize=False].monad(y)
        same(written, native)
        assert_equal(written.rank, native.rank)
        same(jj.Expr[body].monad(y), native)
        assert_equal(jj.Expr[body].describe(), jj.Expr[body, optimize=False].describe())


def selected_axis[word: StringLiteral, axis: Int, name: StringLiteral = "numpy.flip"](
    y: jj.Noun, expected_error: String = "",
) raises:
    comptime syntax = jj.Expr[name].ast
    comptime Native = NumpyVerb[syntax.nodes[syntax.root].kind, True, axis]
    comptime Explicit = _Verb[word, jj.Expr[word].ast.root, False, False]
    comptime Inherited = _Verb[name, syntax.root, False, False, Optional[Int](axis)]
    # A default-axis body must never intercept an explicit or inherited axis.
    comptime assert Explicit.definition == -1 and Inherited.definition == -1
    comptime assert Explicit.dyadic_definition == -1 and Inherited.dyadic_definition == -1
    comptime assert Explicit.has_axis and Explicit.axis == axis
    comptime assert Inherited.has_axis and Inherited.axis == axis
    assert_equal(native_monad_error[Native](y), expected_error)
    assert_equal(monad_error[word](y), expected_error)
    assert_equal(monad_error[word, True](y), expected_error)
    assert_equal(native_monad_error[Inherited](y), expected_error)
    if expected_error == "":
        var native = Native.monad(y)
        same_storage(jj.Expr[word, optimize=False].monad(y), native)
        same_storage(jj.Expr[word].monad(y), native)
        same_storage(Inherited.monad(y), native)
        assert_equal(jj.Expr[word].describe(), String(word))
        assert_equal(jj.Expr[word].describe(), jj.Expr[word, optimize=False].describe())


def check_permutations(y: jj.Noun, check_body: Bool = True) raises:
    check_named["numpy.transpose", NUMPY_TRANSPOSE_BODY, NumpyVerb[Kind.NUMPY_TRANSPOSE]](y, check_body)
    check_named["numpy.flip", NUMPY_FLIP_BODY, NumpyVerb[Kind.NUMPY_FLIP]](y, check_body)
    if y.rank >= 1:
        check_named["numpy.flipud", NUMPY_FLIPUD_BODY, NumpyVerb[Kind.NUMPY_FLIPUD]](y, check_body)
        selected_axis["numpy.flip axis 0", 0](y)
        selected_axis["numpy.flip axis _1", -1](y)
    if y.rank >= 2:
        check_named["numpy.fliplr", NUMPY_FLIPLR_BODY, NumpyVerb[Kind.NUMPY_FLIPLR]](y, check_body)
        selected_axis["numpy.flip axis 1", 1](y)
        selected_axis["numpy.flip axis _2", -2](y)
    if y.rank >= 3:
        selected_axis["numpy.flip axis 2", 2](y)
        selected_axis["numpy.flip axis _3", -3](y)


def named_failure[word: StringLiteral, Native: Verb](y: jj.Noun, expected: String) raises:
    assert_true(expected != "")
    assert_equal(native_monad_error[Native](y), expected)
    assert_equal(monad_error[word](y), expected)
    assert_equal(monad_error[word, True](y), expected)


def permutation_failures(y: jj.Noun, expected: String) raises:
    named_failure["numpy.transpose", NumpyVerb[Kind.NUMPY_TRANSPOSE]](y, expected)
    named_failure["numpy.flip", NumpyVerb[Kind.NUMPY_FLIP]](y, expected)
    named_failure["numpy.flipud", NumpyVerb[Kind.NUMPY_FLIPUD]](y, expected)
    named_failure["numpy.fliplr", NumpyVerb[Kind.NUMPY_FLIPLR]](y, expected)
    selected_axis["numpy.flip axis 0", 0](y, expected)
    selected_axis["numpy.flip axis _1", -1](y, expected)


def named_valence[word: StringLiteral, Native: Verb]() raises:
    comptime if word in ("numpy.flip", "numpy.diff"):
        comptime assert jj.Expr[word + " axis 0"].ast.error == ""
        comptime assert jj.Expr[word + " axis _1", optimize=False].ast.error == ""
    else:
        comptime assert jj.Expr[word + " axis 0"].ast.error != ""
        comptime assert jj.Expr[word + " axis _1", optimize=False].ast.error != ""
    var y = jj.Noun(List[Int]([1, 2]))
    var expected = Native.describe() + " requires one argument"
    assert_equal(dyad_error[word](y, y), expected)
    compare_error[word, True](y, y)
    # These modifiers need a dyad; a monadic body must not supply one.
    assert_equal(monad_error[word + " insert"](y), expected)
    assert_equal(monad_error[word + " reflex"](y), expected)
    assert_equal(dyad_error[word + " rank 1"](y, y), expected)
    compare_error[word + " insert", False](y, y)
    compare_error[word + " reflex", False](y, y)
    compare_error[word + " rank 1", True](y, y)


def check_permutation_values() raises:
    # check_all supplies scalar, vector, special Float64 bits, Bool, and
    # bounded empty fixtures. These nonsquare shapes distinguish the axes.
    var matrix = jj.Noun(List[Int]([0, 1, 2, 3, 4, 5])).with_shape([2, 3])
    check_permutations(matrix)
    same_storage(jj.Expr["numpy.flip", optimize=False].monad(matrix), jj.Noun(List[Int]([5, 4, 3, 2, 1, 0])).with_shape([2, 3]))
    same_storage(jj.Expr["numpy.flip axis 0", optimize=False].monad(matrix), jj.Noun(List[Int]([3, 4, 5, 0, 1, 2])).with_shape([2, 3]))
    same_storage(jj.Expr["numpy.flip axis 1", optimize=False].monad(matrix), jj.Noun(List[Int]([2, 1, 0, 5, 4, 3])).with_shape([2, 3]))
    check_permutations(matrix.with_shape([1, 2, 3]))
    check_permutations(matrix.with_shape([3, 1, 2]))
    check_permutations(matrix.with_shape([2, 3, 1]))
    var cube = jj.Noun(List[Int]([0, 1, 2, 3, 4, 5, 6, 7])).with_shape([2, 2, 2])
    check_permutations(cube)
    same_storage(jj.Expr["numpy.transpose", optimize=False].monad(cube), jj.Noun(List[Int]([0, 4, 2, 6, 1, 5, 3, 7])).with_shape([2, 2, 2]))
    same_storage(jj.Expr["numpy.flipud", optimize=False].monad(cube), jj.Noun(List[Int]([4, 5, 6, 7, 0, 1, 2, 3])).with_shape([2, 2, 2]))
    same_storage(jj.Expr["numpy.fliplr", optimize=False].monad(cube), jj.Noun(List[Int]([2, 3, 0, 1, 6, 7, 4, 5])).with_shape([2, 2, 2]))
    var decorated = matrix.copy()
    decorated.int_value = 91
    decorated.float_value = -0.
    decorated.bool_value = True
    check_permutations(decorated)
    decorated = jj.Noun(List[Bool]()).with_shape([0, 2])
    decorated.int_value = 91
    decorated.float_value = -0.
    decorated.bool_value = True
    check_permutations(decorated)
    for y in [jj.Noun(List[Int]([7])), jj.Noun(List[Float64]([-0.])), jj.Noun(List[Bool]([True]))]:
        check_permutations(y.with_shape(List[Int](length=64, fill=1)))

    # Mutating either execution mode's owned result leaves its input intact.
    var reference = jj.Expr["numpy.transpose", optimize=False].monad(matrix)
    reference.int_values[0] = 99
    reference = jj.Expr["numpy.flip", optimize=False].monad(matrix)
    reference.int_values[0] = 99
    reference = jj.Expr["numpy.flip axis 1", optimize=False].monad(matrix)
    reference.int_values[0] = 99
    comptime Inherited = _Verb["numpy.flip", jj.Expr["numpy.flip"].ast.root, False, False, Optional[Int](1)]
    reference = Inherited.monad(matrix)
    reference.int_values[0] = 99
    reference = jj.Expr["numpy.flipud", optimize=False].monad(matrix)
    reference.int_values[0] = 99
    reference = jj.Expr["numpy.fliplr", optimize=False].monad(matrix)
    reference.int_values[0] = 99
    var optimized = jj.Expr["numpy.transpose"].monad(matrix)
    optimized.int_values[0] = 99
    optimized = jj.Expr["numpy.flip"].monad(matrix)
    optimized.int_values[0] = 99
    optimized = jj.Expr["numpy.flip axis 1"].monad(matrix)
    optimized.int_values[0] = 99
    optimized = jj.Expr["numpy.flipud"].monad(matrix)
    optimized.int_values[0] = 99
    optimized = jj.Expr["numpy.fliplr"].monad(matrix)
    optimized.int_values[0] = 99
    assert_equal(matrix.int_values, [0, 1, 2, 3, 4, 5])


def check_permutation_boundaries() raises:
    for y in [jj.Noun(7), jj.Noun(False), jj.Noun(-0.)]:
        selected_axis["numpy.flip axis 0", 0](y, "numpy axis out of range")
        selected_axis["numpy.flip axis _1", -1](y, "numpy axis out of range")
    var vector = jj.Noun(List[Int]([1, 2]))
    selected_axis["numpy.flip axis 1", 1](vector, "numpy axis out of range")
    selected_axis["numpy.flip axis _2", -2](vector, "numpy axis out of range")
    var matrix = vector.with_shape([1, 2])
    selected_axis["numpy.flip axis 2", 2](matrix, "numpy axis out of range")
    selected_axis["numpy.flip axis _3", -3](matrix, "numpy axis out of range")
    named_failure["numpy.flipud", NumpyVerb[Kind.NUMPY_FLIPUD]](jj.Noun(7), "numpy axis out of range")
    named_failure["numpy.fliplr", NumpyVerb[Kind.NUMPY_FLIPLR]](jj.Noun(False), "numpy axis out of range")
    named_failure["numpy.fliplr", NumpyVerb[Kind.NUMPY_FLIPLR]](jj.Noun(List[Bool]()), "numpy axis out of range")
    named_failure["numpy.fliplr", NumpyVerb[Kind.NUMPY_FLIPLR]](jj.Noun(List[Int]([1, 2])), "numpy axis out of range")

    # Public validation must precede both the fixed-axis check and body.
    var malformed = jj.Noun(7)
    malformed.int_values.append(99)
    permutation_failures(malformed, "malformed Int64 noun storage")
    malformed = jj.Noun(List[Float64]([1., 2.]))
    malformed.bool_values.append(True)
    permutation_failures(malformed, "malformed Float64 noun storage")
    malformed = jj.Noun(List[Int]([1, 2]))
    malformed._dimensions = [2]
    permutation_failures(malformed, "malformed Int64 noun shape")
    malformed = jj.Noun(List[Int]([1, 2])).with_shape([1, 2])
    malformed._dimensions = [2, 2]
    permutation_failures(malformed, "malformed Int64 noun shape")
    malformed = jj.Noun(List[Bool]([True, False]))
    malformed.rank = -1
    permutation_failures(malformed, "malformed Bool noun rank")
    malformed = jj.Noun(List[Bool]()).with_shape([0, 2])
    malformed._dimensions = [0, -1]
    permutation_failures(malformed, "shape axes must be nonnegative")
    malformed = jj.Noun(List[Int]([1, 2])).with_shape([1, 2])
    malformed._dimensions = [Int.MAX, 2]
    permutation_failures(malformed, "shape atom count overflows Int")
    malformed = jj.Noun(List[Bool]([True, False]))
    malformed.dtype = NounDType(99)
    permutation_failures(malformed, "numpy kernel requires a Bool noun")

    var axes = List[Int](length=65, fill=1)
    permutation_failures(jj.Noun(True).with_shape(axes), "numpy axis permutation supports at most 64 dimensions")
    axes[0] = 0
    permutation_failures(jj.Noun(List[Bool]()).with_shape(axes), "numpy axis permutation supports at most 64 dimensions")
    for y in [jj.Noun(List[Int]()), jj.Noun(List[Float64]())]:
        permutation_failures(y.with_shape([0, Int.MAX // 8 + 1]), "numpy axis permutation shape byte count overflows Int")
        permutation_failures(y.with_shape([Int.MAX // 8 + 1, 0]), "numpy axis permutation shape byte count overflows Int")
        check_permutations(y.with_shape([0, Int.MAX // 8]), False)
        check_permutations(y.with_shape([Int.MAX // 8, 0]), False)
    var bools = jj.Noun(List[Bool]())
    permutation_failures(bools.with_shape([0, Int.MAX, 2]), "numpy axis permutation shape byte count overflows Int")
    # Never execute raw rank bodies on these: prototype allocation or empty
    # cell iteration would scale with a huge extent despite zero atoms.
    check_permutations(bools.with_shape([0, Int.MAX]), False)
    check_permutations(bools.with_shape([Int.MAX, 0]), False)
    named_valence["numpy.transpose", NumpyVerb[Kind.NUMPY_TRANSPOSE]]()
    named_valence["numpy.flip", NumpyVerb[Kind.NUMPY_FLIP]]()
    named_valence["numpy.flip axis 0", NumpyVerb[Kind.NUMPY_FLIP, True, 0]]()
    named_valence["numpy.flip axis _1", NumpyVerb[Kind.NUMPY_FLIP, True, -1]]()
    named_valence["numpy.flipud", NumpyVerb[Kind.NUMPY_FLIPUD]]()
    named_valence["numpy.fliplr", NumpyVerb[Kind.NUMPY_FLIPLR]]()


def check_reshape_storage() raises:
    for y in [jj.Noun(7), jj.Noun(List[Int]([4, 8]))]:
        var original = y.copy()
        original.int_value = 91
        original.float_value = -0.
        original.bool_value = True
        same_storage(jj.Expr["stitch", optimize=False].monad(original), Stitch.monad(original))
        same_storage(jj.Expr["laminate", optimize=False].monad(original), Laminate.monad(original))
    var wrong = jj.Noun(List[Int]([4, 8])).with_shape([1, 2])
    wrong._dimensions = [2, 2]
    malformed["stitch", STITCH_BODY, Stitch](wrong, "shape does not match noun atom count", "")


def check_differences() raises:
    comptime Native = NumpyVerb[Kind.NUMPY_DIFF]
    named_valence["numpy.diff", Native]()
    var qnan = bitcast[DType.float64](UInt64(0x7FF8000000000042))
    var negative_qnan = bitcast[DType.float64](UInt64(0xFFF8000000000081))
    var snan = bitcast[DType.float64](UInt64(0x7FF0000000000033))
    var infinity = inf[DType.float64]()
    for y in [
        jj.Noun(List[Int]([7])),
        jj.Noun(List[Int]([1, 4, 9, -2, -1, 7])).with_shape([2, 3]),
        jj.Noun(List[Int]([1, 2, 4, 8, 16, 32, -1, -2, -4, -8, -16, -32])).with_shape([2, 2, 3]),
        jj.Noun(List[Int]([7, 8])).with_shape([2, 1]),
        jj.Noun(List[Bool]([False, False, True, True, False])),
        jj.Noun(List[Bool]([False, True, True, True, False, True])).with_shape([2, 3]),
        jj.Noun(List[Bool]([True, False])).with_shape([2, 1]),
        jj.Noun(List[Float64]([7., 8.])).with_shape([2, 1]),
        jj.Noun(List[Float64]([-0., 0., -0., -0., 0.])),
        jj.Noun(List[Float64]([-infinity, -infinity, 0., infinity, infinity, -infinity])),
        jj.Noun(List[Float64]([0., qnan, negative_qnan, 1., snan, -0.])),
        jj.Noun(List[Float64]([qnan, negative_qnan, infinity, infinity, -0., 0.])).with_shape([2, 3]),
    ]:
        if y.is_bool():
            check_named["numpy.diff", DIFF_BOOL_BODY, Native](y)
        else:
            check_named["numpy.diff", DIFF_NUMERIC_BODY, Native](y)
        if y.rank > 1:
            selected_axis["numpy.diff axis 0", 0, "numpy.diff"](y)
            selected_axis["numpy.diff axis _1", -1, "numpy.diff"](y)
    for y in [jj.Noun(List[Int]()), jj.Noun(List[Float64]()), jj.Noun(List[Bool]())]:
        check_named["numpy.diff", DIFF_NUMERIC_BODY, Native](y, False)
        for dims in [List[Int]([2, 0]), List[Int]([0, Int.MAX]), List[Int]([Int.MAX, Int.MAX, 0])]:
            check_named["numpy.diff", DIFF_NUMERIC_BODY, Native](y.with_shape(dims), False)
    var vector = jj.Noun(List[Int]([Int.MAX, Int.MIN, Int.MAX]))
    var matrix = jj.Noun(List[Int]([0, Int.MAX, Int.MIN, 0, Int.MIN, Int.MAX])).with_shape([2, 3])
    for y in [vector.copy(), matrix.copy()]:
        check_named["numpy.diff", DIFF_NUMERIC_BODY, Native](y, False)
        assert_equal(monad_error[DIFF_NUMERIC_BODY](y), "Int overflow in subtraction")
        assert_equal(monad_error[DIFF_NUMERIC_BODY, True](y), "Int overflow in subtraction")
    same_storage(jj.numpy_diff(vector), jj.Noun(List[Int]([1, -1])))
    same_storage(jj.numpy_diff(matrix), jj.Noun(List[Int]([Int.MAX, 1, Int.MIN, -1])).with_shape([2, 2]))
    selected_axis["numpy.diff axis 2", 2, "numpy.diff"](matrix, "numpy axis out of range")
    for y in [jj.Noun(7), jj.Noun(-0.), jj.Noun(True)]:
        named_failure["numpy.diff", Native](y, "numpy_diff requires an array with at least one axis")
    var bad = jj.Noun(7)
    bad.int_values.append(99)
    named_failure["numpy.diff", Native](bad, "malformed Int64 noun storage")
    bad = jj.Noun(List[Int]([4, 8]))
    bad._dimensions = [2]
    named_failure["numpy.diff", Native](bad, "malformed Int64 noun shape")
    bad = jj.Noun(List[Float64]([1., 2.]))
    bad.bool_values.append(True)
    named_failure["numpy.diff", Native](bad, "malformed Float64 noun storage")
    bad = jj.Noun(List[Bool]([False, True]))
    bad.rank = -1
    named_failure["numpy.diff", Native](bad, "malformed Bool noun rank")
    bad = jj.Noun(List[Bool]([False, True]))
    bad.dtype = NounDType(99)
    named_failure["numpy.diff", Native](bad, "numpy kernels require Float64 nouns")


def main() raises:
    check_differences()
    check_reshape_storage()
    check_iota()
    check_permutation_shapes()
    check_valid_inputs()
    check_malformed_inputs()
    check_roles_and_aliases()
    check_permutation_values()
    check_permutation_boundaries()
    print("Structural body contracts passed: visible bits, native storage, aliases, valence, and bounded malformed inputs.")
