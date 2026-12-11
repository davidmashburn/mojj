"""Trial-local rule pairs; no lookup, inference, or parser registration."""

import mojj as jj


trait ScalarRule:
    comptime Value: jj.ScalarOp
    comptime Slope: jj.ScalarOp


struct Rule[Op: jj.ScalarOp, SlopeOp: jj.ScalarOp](ScalarRule):
    """The author asserts that Slope differentiates Value on a stated domain."""

    comptime Value = Self.Op
    comptime Slope = Self.SlopeOp


struct Product[Left: jj.ScalarOp, Right: jj.ScalarOp](jj.ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return Self.Left.apply(x) * Self.Right.apply(x)

    @staticmethod
    def describe() -> String:
        return "product(" + Self.Left.describe() + ", " + Self.Right.describe() + ")"


struct Chain[Outer: ScalarRule, Inner: ScalarRule](ScalarRule):
    """Keep f(g(x)); associate f'(g(x)) * g'(x), without simplifying either."""

    comptime Value = jj.Compose[Self.Outer.Value, Self.Inner.Value]
    comptime Slope = Product[
        jj.Compose[Self.Outer.Slope, Self.Inner.Value], Self.Inner.Slope
    ]
