"""Experimental public wrapper preserving generic results when a diagonal is NaN."""
from std.math import isnan
from mojj import Noun
from trial import Method, generic, public


@no_inline
def guarded(a: Noun, b: Noun) raises -> Noun:
    var result = public[Method.DIRECT.code](a, b)
    # The public direct wrapper already falls back for unsupported dtype,
    # shape, empty dimensions and malformed storage. Float64 operations do not
    # raise Mojj domain errors. Off-diagonal NaNs need not force a full scan.
    for value in result.float_values:
        if isnan(value):
            return generic(a, b)
    return result^
