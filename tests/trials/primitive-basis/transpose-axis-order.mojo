"""Replay the linear-storage transpose stages with the production evaluator."""

from std.testing import assert_equal, assert_true

from mojj import Noun, numpy_argsort, numpy_searchsorted
from mojj._session import Session, evaluate
from mojj.arrays import Drop, Gather, Head, Iota, RavelAppend, ShapeReshape, Transpose
from mojj.predicates import Less
from mojj.verbs import Insert, Minus, Times
from transpose_axis_checks import check


def retained_order(axes: Noun, source: Noun) raises -> Noun:
    """Exercise the same primitives without specializing session expressions."""
    var axis_count = Head.monad(ShapeReshape.monad(ShapeReshape.monad(source)))
    var axis_range = Iota.monad(axis_count)
    var normalized = Gather.dyad(RavelAppend.monad(axes), axis_range)
    var sorted_axes = Gather.dyad(numpy_argsort(normalized), normalized)
    var bounds = numpy_searchsorted(sorted_axes, RavelAppend.dyad(axis_range, axis_count))
    var counts = Minus.dyad(Drop.monad(bounds), Gather.dyad(axis_range, bounds))
    var distinct = Insert[Times].monad(Less.dyad(counts, Noun(2)))
    var checked_unit = Gather.dyad(Minus.dyad(Noun(True), distinct), Noun(True))
    var remaining = Minus.dyad(axis_count, Head.monad(ShapeReshape.monad(normalized)))
    var keep_order = numpy_argsort(Less.dyad(Noun(False), counts))
    var keep_indices = Iota.monad(Times.dyad(remaining, checked_unit))
    return RavelAppend.dyad(Gather.dyad(keep_indices, keep_order), normalized)


def dyad(axes: Noun, source: Noun) raises -> Noun:
    var env = Session()
    env.assign("source", source.copy())
    env.assign("axes", axes.copy())
    env.assign("sourceShape", evaluate["shape source"](env))
    env.assign("axisCount", evaluate["head shape sourceShape"](env))
    env.assign("axisRange", evaluate["iota axisCount"](env))
    env.assign("normalAxes", evaluate["(ravel axes) gather axisRange"](env))
    env.assign("sortedAxes", evaluate["(numpy.argsort normalAxes) gather normalAxes"](env))
    env.assign("starts", evaluate["sortedAxes numpy.searchsorted (axisRange append axisCount)"](env))
    env.assign("axisCounts", evaluate["(behead starts) minus (axisRange gather starts)"](env))
    env.assign("checkedUnit", evaluate["(1 minus times insert axisCounts less 2) gather 1"](env))
    env.assign("remaining", evaluate["axisCount minus head shape normalAxes"](env))
    env.assign("keepOrder", evaluate["numpy.argsort 0 less axisCounts"](env))
    env.assign("axisOrder", evaluate["((iota (remaining times checkedUnit)) gather keepOrder) append normalAxes"](env))
    env.assign("outShape", evaluate["axisOrder gather sourceShape"](env))
    env.assign("nonempty", evaluate["times insert 0 less sourceShape"](env))
    env.assign("safeSource", evaluate["sourceShape times nonempty"](env))
    env.assign("safeOut", evaluate["outShape times nonempty"](env))
    env.assign("sourceStrides", evaluate["behead reverse numpy.cumprod reverse (safeSource append checkedUnit)"](env))
    env.assign("digitSteps", evaluate["axisOrder gather sourceStrides"](env))
    env.assign("controls", evaluate["(safeOut stitch digitSteps) append (0 stitch 0)"](env))
    env.assign("sourceIndices", evaluate["ravel head (((((1 bind append) of shape) reshape right) of ravel of (((iota of head of left) times (tail of left)) (plus table) (head of right))) insert) controls"](env))
    env.assign("derived", evaluate["outShape reshape sourceIndices gather ravel source"](env))
    return env.lookup("derived")


def main() raises:
    check[dyad]()
