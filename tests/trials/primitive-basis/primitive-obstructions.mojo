"""Check fixed inline replacements against the parser depth and primitive census."""

from std.collections import List
from std.testing import assert_equal, assert_true

from mojj import Expr, Noun
from mojj._syntax import Part, parse
from mojj._verb_base import WHOLE_NOUN_RANK
from mojj.strings import _Verb
from transpose_basis_cells import numpy_rejects


def depth(phrase: String, accepted: Bool) raises:
    var source = phrase.copy()
    for _ in range(16):
        source = "plus of (" + source + ")"
    var tree = parse(source)
    if accepted:
        assert_equal(tree.error, "")
        assert_true(tree.part == Part.VERB)
        assert_equal(tree.nodes[tree.root].depth, 16)
    else:
        assert_true("expression nesting exceeds" in tree.error)


def filled(result: Noun, rows: Int, columns: Int, atom: Int) raises -> Bool:
    if not result.is_int() or result.dims() != List[Int]([rows, columns]):
        return False
    for value in result.int_values:
        if value != atom:
            return False
    return True


def monad[phrase: StringLiteral](matrix: Noun) raises:
    comptime transposes = phrase == "transpose" or phrase == "numpy.transpose"
    var result = Noun(0)
    try:
        result = Expr[phrase].monad(matrix)
    except:
        assert_true(not (transposes or phrase == "square" or phrase == "double" or phrase == "tally"))
        return
    assert_equal(filled(result, 2, 3, 9), phrase == "square")
    assert_equal(filled(result, 2, 3, 6), phrase == "double")
    assert_equal(result.is_int() and result.is_scalar() and result.as_int() == 2, phrase == "tally")
    assert_equal(filled(result, 3, 2, 3), transposes)


def shape_dyad[phrase: StringLiteral](control: Noun, matrix: Noun, rows: Int, columns: Int) raises -> Bool:
    try:
        var result = Expr[phrase].dyad(control, matrix)
        return filled(result, rows, columns, 3)
    except:
        return False


def diagonal[phrase: StringLiteral](value: Int, expected: Bool) -> Bool:
    try:
        var result = Expr[phrase].dyad(Noun(value), Noun(value))
        return result.is_scalar() and result.is_bool() and result.as_bool() == expected
    except:
        return False


def dyad[phrase: StringLiteral](matrix: Noun) raises:
    comptime Op = _Verb[phrase, Expr[phrase].ast.root]
    comptime target = phrase == "nand" or phrase == "nor"
    comptime if Op.left_rank() == 0 and Op.right_rank() == 0:
        assert_equal(diagonal[phrase](0, True) and diagonal[phrase](1, False), target)
    else:
        assert_true(not target)

    comptime if Op.left_rank() == 1 and Op.right_rank() == WHOLE_NOUN_RANK:
        assert_equal(shape_dyad[phrase](Noun(2), matrix, 4, 3), phrase == "copy")
        assert_equal(shape_dyad[phrase](Noun(List[Int]([1, 0])), matrix, 3, 2), phrase == "transpose")
    else:
        assert_true(phrase != "copy" and phrase != "transpose")


def accepts[phrase: StringLiteral](x: Noun, y: Noun) -> Bool:
    try:
        _ = Expr[phrase].dyad(x, y)
        return True
    except:
        return False


def prototype[phrase: StringLiteral, native: Bool]() raises:
    comptime Op = _Verb[phrase, Expr[phrase].ast.root]
    assert_equal(Op.left_rank(), 0)
    assert_equal(Op.right_rank(), 0)
    var invalid = Noun(3)
    var zero = Noun(0.0)
    var empty = Noun(List[Float64]())
    assert_true(not accepts[phrase](invalid, zero))
    assert_true(not accepts[phrase](zero, invalid))
    assert_equal(accepts[phrase](invalid, empty), native)
    assert_equal(accepts[phrase](empty, invalid), native)
    comptime if native:
        for result in [Expr[phrase].dyad(invalid, empty), Expr[phrase].dyad(empty, invalid)]:
            assert_true(result.is_bool())
            assert_equal(result.dims(), List[Int]([0]))


def main() raises:
    for name in [String("square"), String("double"), String("tally"), String("transpose"), String("nand"), String("nor"), String("copy")]:
        depth(name, True)
    depth("times reflex", False)
    depth("plus of right", False)

    var matrix = Noun(List[Int](length=6, fill=3)).with_shape([2, 3])
    # One spelling per primitive arm, checked against the parser ledger.
    monad["ravel"](matrix)
    monad["ceiling"](matrix)
    monad["circle"](matrix)
    monad["complement"](matrix)
    monad["curtail"](matrix)
    monad["diagonal"](matrix)
    monad["divide"](matrix)
    monad["double"](matrix)
    monad["behead"](matrix)
    monad["floor"](matrix)
    monad["increment"](matrix)
    monad["halve"](matrix)
    monad["head"](matrix)
    monad["iota"](matrix)
    monad["laminate"](matrix)
    monad["left"](matrix)
    monad["decrement"](matrix)
    monad["logarithm"](matrix)
    monad["minus"](matrix)
    monad["numpy.absolute"](matrix)
    monad["numpy.acosh"](matrix)
    monad["numpy.all"](matrix)
    monad["numpy.angle"](matrix)
    monad["numpy.any"](matrix)
    monad["numpy.arccos"](matrix)
    monad["numpy.arcsin"](matrix)
    monad["numpy.arctan"](matrix)
    monad["numpy.argmax"](matrix)
    monad["numpy.argmin"](matrix)
    monad["numpy.argsort"](matrix)
    monad["numpy.asinh"](matrix)
    monad["numpy.atanh"](matrix)
    monad["numpy.average"](matrix)
    monad["numpy.cbrt"](matrix)
    monad["numpy.ceil"](matrix)
    monad["numpy.conjugate"](matrix)
    monad["numpy.cos"](matrix)
    monad["numpy.cosh"](matrix)
    monad["numpy.count_nonzero"](matrix)
    monad["numpy.cumprod"](matrix)
    monad["numpy.cumsum"](matrix)
    monad["numpy.deg2rad"](matrix)
    monad["numpy.diff"](matrix)
    monad["numpy.exp"](matrix)
    monad["numpy.exp2"](matrix)
    monad["numpy.expm1"](matrix)
    monad["numpy.flip"](matrix)
    monad["numpy.fliplr"](matrix)
    monad["numpy.flipud"](matrix)
    monad["numpy.floor"](matrix)
    monad["numpy.gradient"](matrix)
    monad["numpy.i0"](matrix)
    monad["numpy.imag"](matrix)
    monad["numpy.isfinite"](matrix)
    monad["numpy.isinf"](matrix)
    monad["numpy.isnan"](matrix)
    monad["numpy.isneginf"](matrix)
    monad["numpy.isposinf"](matrix)
    monad["numpy.log"](matrix)
    monad["numpy.log10"](matrix)
    monad["numpy.log1p"](matrix)
    monad["numpy.log2"](matrix)
    monad["numpy.logical_not"](matrix)
    monad["numpy.max"](matrix)
    monad["numpy.mean"](matrix)
    monad["numpy.min"](matrix)
    monad["numpy.nan_to_num"](matrix)
    monad["numpy.nanmax"](matrix)
    monad["numpy.nanmean"](matrix)
    monad["numpy.nanmin"](matrix)
    monad["numpy.nanprod"](matrix)
    monad["numpy.nansum"](matrix)
    monad["numpy.negative"](matrix)
    monad["numpy.positive"](matrix)
    monad["numpy.prod"](matrix)
    monad["numpy.ptp"](matrix)
    monad["numpy.rad2deg"](matrix)
    monad["numpy.real"](matrix)
    monad["numpy.reciprocal"](matrix)
    monad["numpy.rint"](matrix)
    monad["numpy.sign"](matrix)
    monad["numpy.signbit"](matrix)
    monad["numpy.sin"](matrix)
    monad["numpy.sinc"](matrix)
    monad["numpy.sinh"](matrix)
    monad["numpy.sort"](matrix)
    monad["numpy.spacing"](matrix)
    monad["numpy.sqrt"](matrix)
    monad["numpy.square"](matrix)
    monad["numpy.std"](matrix)
    monad["numpy.sum"](matrix)
    monad["numpy.tan"](matrix)
    monad["numpy.tanh"](matrix)
    monad["numpy.transpose"](matrix)
    monad["numpy.trapezoid"](matrix)
    monad["numpy.trunc"](matrix)
    monad["numpy.var"](matrix)
    monad["plus"](matrix)
    monad["power"](matrix)
    monad["shape"](matrix)
    monad["abs"](matrix)
    monad["reverse"](matrix)
    monad["right"](matrix)
    monad["root"](matrix)
    monad["scipy.integrate.cumulative_trapezoid"](matrix)
    monad["scipy.integrate.simpson"](matrix)
    monad["scipy.integrate.trapezoid"](matrix)
    monad["scipy.special.cbrt"](matrix)
    monad["scipy.special.entr"](matrix)
    monad["scipy.special.erf"](matrix)
    monad["scipy.special.erfc"](matrix)
    monad["scipy.special.expit"](matrix)
    monad["scipy.special.exprel"](matrix)
    monad["scipy.special.i0"](matrix)
    monad["scipy.special.i0e"](matrix)
    monad["scipy.special.i1"](matrix)
    monad["scipy.special.i1e"](matrix)
    monad["scipy.special.log1p"](matrix)
    monad["scipy.special.log_expit"](matrix)
    monad["scipy.special.log_softmax"](matrix)
    monad["scipy.special.logit"](matrix)
    monad["scipy.special.logsumexp"](matrix)
    monad["scipy.special.ndtr"](matrix)
    monad["scipy.special.softmax"](matrix)
    monad["scipy.special.softplus"](matrix)
    monad["sign"](matrix)
    monad["square"](matrix)
    monad["stitch"](matrix)
    monad["tail"](matrix)
    monad["tally"](matrix)
    monad["times"](matrix)
    monad["transpose"](matrix)
    dyad["and"](matrix)
    dyad["append"](matrix)
    dyad["maximum"](matrix)
    dyad["circle"](matrix)
    dyad["copy"](matrix)
    dyad["divide"](matrix)
    dyad["nor"](matrix)
    dyad["drop"](matrix)
    dyad["equal"](matrix)
    dyad["minimum"](matrix)
    dyad["gather"](matrix)
    dyad["greater"](matrix)
    dyad["greater_equal"](matrix)
    dyad["take"](matrix)
    dyad["laminate"](matrix)
    dyad["left"](matrix)
    dyad["less"](matrix)
    dyad["less_equal"](matrix)
    dyad["logarithm"](matrix)
    dyad["match"](matrix)
    dyad["matmul"](matrix)
    dyad["minus"](matrix)
    dyad["numpy.add"](matrix)
    dyad["numpy.arctan2"](matrix)
    dyad["numpy.average"](matrix)
    dyad["numpy.convolve"](matrix)
    dyad["numpy.copysign"](matrix)
    dyad["numpy.correlate"](matrix)
    dyad["numpy.divide"](matrix)
    dyad["numpy.fmod"](matrix)
    dyad["numpy.heaviside"](matrix)
    dyad["numpy.hypot"](matrix)
    dyad["numpy.logaddexp"](matrix)
    dyad["numpy.maximum"](matrix)
    dyad["numpy.minimum"](matrix)
    dyad["numpy.multiply"](matrix)
    dyad["numpy.nextafter"](matrix)
    dyad["numpy.power"](matrix)
    dyad["numpy.searchsorted"](matrix)
    dyad["numpy.subtract"](matrix)
    dyad["numpy.take"](matrix)
    dyad["numpy.take_along_axis"](matrix)
    dyad["or"](matrix)
    dyad["plus"](matrix)
    dyad["power"](matrix)
    dyad["reshape"](matrix)
    dyad["residue"](matrix)
    dyad["rotate"](matrix)
    dyad["right"](matrix)
    dyad["root"](matrix)
    dyad["scipy.special.rel_entr"](matrix)
    dyad["scipy.special.xlog1py"](matrix)
    dyad["scipy.special.xlogy"](matrix)
    dyad["solve"](matrix)
    dyad["nand"](matrix)
    dyad["stitch"](matrix)
    dyad["times"](matrix)
    dyad["transpose"](matrix)
    dyad["unequal"](matrix)
    var singleton = Noun(3).with_shape(List[Int](length=65, fill=1))
    assert_true(numpy_rejects(singleton))
    assert_equal(Expr["transpose"].monad(singleton).dims(), singleton.dims())
    print("Parser depth and primitive monad and dyad checks passed")

    prototype["nand", True]()
    prototype["nor", True]()
    prototype["(complement of and) rank 0", False]()
    prototype["complement atop or", False]()
    prototype["and bind plus", False]()
    prototype["(or bind plus) reflex", False]()
    print("Boolean rank obstruction: primitive diagonal and two-sided empty frames passed")
