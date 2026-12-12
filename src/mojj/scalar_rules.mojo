"""Explicit author-supplied first slopes for typed Float64 composition.

Authors own the real-valued identities and compatible input domains. These
types neither prove those identities nor guard inputs or register parser rules.
"""

from .core import Compose, ScalarOp


trait ScalarRule:
    """Associate ordinary scalar value and first-slope operation types."""

    comptime Value: ScalarOp
    comptime Slope: ScalarOp


struct Rule[Op: ScalarOp, SlopeOp: ScalarOp](ScalarRule):
    """Assert that SlopeOp differentiates Op on the author's chosen domain.

    The association leaves Op's evaluation and description unchanged. A false
    slope still compiles; callers must check the mathematics and finite inputs
    and intermediates required by both operations.
    """

    comptime Value = Self.Op
    comptime Slope = Self.SlopeOp


struct _Product[Left: ScalarOp, Right: ScalarOp](ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return Self.Left.apply(x) * Self.Right.apply(x)

    @staticmethod
    def describe() -> String:
        return "product(" + Self.Left.describe() + ", " + Self.Right.describe() + ")"


struct Chain[Outer: ScalarRule, Inner: ScalarRule](ScalarRule):
    """Associate f(g(x)) with f'(g(x)) * g'(x), preserving both structures.

    Inner's values must lie in Outer's value/slope domain. This is an explicit
    first-slope construction; nesting composes functions, not higher derivatives.
    """

    comptime Value = Compose[Self.Outer.Value, Self.Inner.Value]
    comptime Slope = _Product[
        Compose[Self.Outer.Slope, Self.Inner.Value], Self.Inner.Slope
    ]
