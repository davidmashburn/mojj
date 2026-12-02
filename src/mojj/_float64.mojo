"""Floating-point operations with an explicit intermediate rounding step."""

from std.sys import llvm_intrinsic


@always_inline
def _rounded_intermediate(value: Float64) -> Float64:
    # Preserve the rounding that a separately materialized result would have.
    # The arithmetic fence blocks contraction and emits no runtime call.
    return llvm_intrinsic["llvm.arithmetic.fence", Float64](value)


@always_inline
def _rounded_product(x: Float64, y: Float64) -> Float64:
    return _rounded_intermediate(x * y)
