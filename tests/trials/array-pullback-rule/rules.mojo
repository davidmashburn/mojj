"""Trial-local pairing of a real row logsumexp with an author-supplied VJP."""

from std.math import isfinite
import mojj as jj


comptime MAX_LOGIT = 10000.0
comptime MAX_SEED = 16.0


def check_logits(z: jj.Noun) raises:
    if not z.is_float64() or z.rank != 2:
        raise Error("row logsumexp requires a Float64 matrix")
    if z.axis_length(0) == 0 or z.axis_length(1) == 0:
        raise Error("row logsumexp requires nonempty rows and classes")
    for value in z.float_values:
        if not isfinite(value) or abs(value) > MAX_LOGIT:
            raise Error("row logsumexp requires finite logits with abs <= 10000")


def check_seed(z: jj.Noun, seed: jj.Noun) raises:
    if not seed.is_float64() or seed.rank != 1:
        raise Error("row seed must be a Float64 vector")
    if seed.length() != z.axis_length(0):
        raise Error("row seed must match the row count")
    for value in seed.float_values:
        if not isfinite(value) or abs(value) > MAX_SEED:
            raise Error("row seed requires finite values with abs <= 16")


def softmax_reverse(z: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
    # Mojj prefix agreement extends [rows] over the trailing class axis.
    return jj.Expr["times"].dyad(jj.scipy_special_softmax(z, 1), seed)


struct RowLogSumExp[reverse: def(jj.Noun, jj.Noun) raises thin -> jj.Noun]:
    """The author asserts reverse(z, seed) = J_logsumexp(z).T @ seed.

    Validate representation and this trial's bounded domain, not that assertion.
    There is no registry, parser hook, inferred rule, or saved forward tape.
    """

    @staticmethod
    def value(z: jj.Noun) raises -> jj.Noun:
        check_logits(z)
        return jj.scipy_special_logsumexp(z, 1)

    @staticmethod
    def pullback(z: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
        check_logits(z)
        check_seed(z, seed)
        var cotangent = Self.reverse(z, seed)
        if not cotangent.is_float64() or not cotangent.same_shape(z):
            raise Error("supplied reverse must return a Float64 logit-shaped cotangent")
        for value in cotangent.float_values:
            if not isfinite(value):
                raise Error("supplied reverse must return finite cotangents")
        return cotangent^
