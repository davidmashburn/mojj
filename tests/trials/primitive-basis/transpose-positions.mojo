"""Replay the stable-position transpose with the production evaluator."""

from mojj import Noun
from mojj._session import Session, evaluate
from transpose_axis_checks import check


def dyad(axes: Noun, source: Noun) raises -> Noun:
    var env = Session()
    env.assign("source", source.copy())
    env.assign("axes", axes.copy())
    env.assign("sourceShape", evaluate["shape source"](env))
    env.assign("axisCount", evaluate["head shape sourceShape"](env))
    env.assign("axisRange", evaluate["iota axisCount"](env))
    env.assign("normalAxes", evaluate["(ravel axes) gather axisRange"](env))
    env.assign("boundaries", evaluate["axisRange append axisCount"](env))
    env.assign("positions", evaluate["numpy.argsort numpy.argsort boundaries append normalAxes"](env))
    env.assign("starts", evaluate["(boundaries gather positions) minus boundaries"](env))
    env.assign("axisCounts", evaluate["(behead starts) minus (axisRange gather starts)"](env))
    env.assign("checkedUnit", evaluate["(plus insert 1 less axisCounts) gather 1"](env))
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
