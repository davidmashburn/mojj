"""Real Float64 special functions with Float64 noun mapping."""

from std.ffi import external_call
from std.math import fma, inf, isnan, nan

from ._i0 import I0
from ._i0e import I0e
from ._i1 import I1
from ._i1e import I1e
from ._unary_word import _UnaryWord
from .core import ScalarOp
from .nouns import Noun
from .scientific import Expm1, Log1p, _Libm


# Largest binary64 argument for which SciPy 1.18's erfc exponent
# (-x*x) remains inside its Cephes exponential cutoff.
comptime _MAX_ERFC_ARGUMENT: Float64 = 26.641747557046326
comptime _INV_SQRT_TWO: Float64 = 0.7071067811865476
comptime _INV_SQRT_TWO_LOW: Float64 = -4.833646656726457e-17
comptime _INV_SQRT_PI: Float64 = 0.5641895835477563
comptime _EXPREL_UNITY_BOUND: Float64 = 2.220446049250313e-16
comptime _EXPREL_MAX_ARGUMENT: Float64 = 709.782712893384
comptime _LOGIT_CENTRAL_LOW: Float64 = 0.3
comptime _LOGIT_CENTRAL_HIGH: Float64 = 0.65


struct Exprel(ScalarOp):
    """Relative exponential with SciPy's tiny-input and overflow conventions."""

    @staticmethod
    def apply(x: Float64) -> Float64:
        if isnan(x):
            return x
        if abs(x) < _EXPREL_UNITY_BOUND:
            return 1.
        # SciPy overflows expm1 before dividing, even where the ratio is finite.
        if x > _EXPREL_MAX_ARGUMENT:
            return inf[DType.float64]()
        return Expm1.apply(x) / x

    @staticmethod
    def describe() -> String:
        return "exprel"


struct LogExpit(ScalarOp):
    """Natural log of the logistic sigmoid, including its small negative tail."""

    @staticmethod
    def apply(x: Float64) -> Float64:
        var correction = Log1p.apply(external_call["exp", Float64](-abs(x)))
        return x - correction if x < 0 else -correction

    @staticmethod
    def describe() -> String:
        return "log_expit"


struct Logit(ScalarOp):
    """Log odds on [0, 1], with a cancellation-free formula near one half."""

    @staticmethod
    def apply(x: Float64) -> Float64:
        if isnan(x):
            return x + x  # Quiet signaling NaNs; payload and FP flags are unspecified.
        if x < 0.0 or x > 1.0:
            return nan[DType.float64]()
        if x == 0.0:
            return -inf[DType.float64]()
        if x == 1.0:
            return inf[DType.float64]()
        if x == 0.5:
            return 0.0
        # Adapted from XSF log_exp.h at f7b85f505a94fd398024478d2e747b01dd2d7a6d.
        # See THIRD_PARTY_NOTICES.txt for the BSD-3-Clause attribution.
        if x < _LOGIT_CENTRAL_LOW or x > _LOGIT_CENTRAL_HIGH:
            return _Libm["log"].apply(x / (1.0 - x))
        var s = 2.0 * (x - 0.5)
        return Log1p.apply(s) - Log1p.apply(-s)

    @staticmethod
    def describe() -> String:
        return "logit"


struct Softplus(ScalarOp):
    """Stable log(1 + exp(x)), retaining the representable negative tail."""

    @staticmethod
    def apply(x: Float64) -> Float64:
        return -LogExpit.apply(-x)

    @staticmethod
    def describe() -> String:
        return "softplus"


struct Erf(ScalarOp):
    """Real error function."""

    @staticmethod
    def apply(x: Float64) -> Float64:
        return external_call["erf", Float64](x)

    @staticmethod
    def describe() -> String:
        return "erf"


struct Erfc(ScalarOp):
    """Complementary error function with SciPy 1.18's positive-tail cutoff."""

    @staticmethod
    def apply(x: Float64) -> Float64:
        if x > _MAX_ERFC_ARGUMENT:
            return 0.
        return external_call["erfc", Float64](x)

    @staticmethod
    def describe() -> String:
        return "erfc"


struct Ndtr(ScalarOp):
    """Standard normal CDF with SciPy 1.18's negative-tail cutoff."""

    @staticmethod
    def apply(x: Float64) -> Float64:
        var z = -x * _INV_SQRT_TWO
        if z > _MAX_ERFC_ARGUMENT:
            return 0.
        var tail = 0.5 * external_call["erfc", Float64](z)
        if z <= 0:
            return tail
        # Multiplying by a rounded 1/sqrt(2) perturbs the left tail by
        # hundreds of ULP. Recover the argument residual and apply the
        # derivative of erfc(z)/2, -exp(-z*z)/sqrt(pi), at the rounded z.
        var residual = fma(-x, _INV_SQRT_TWO, -z) - x * _INV_SQRT_TWO_LOW
        var derivative = -_INV_SQRT_PI * external_call["exp", Float64](-z * z)
        return fma(derivative, residual, tail)

    @staticmethod
    def describe() -> String:
        return "ndtr"


comptime _WordLogExpit = _UnaryWord["scipy_special_log_expit", LogExpit]
comptime _WordErf = _UnaryWord["scipy_special_erf", Erf]
comptime _WordErfc = _UnaryWord["scipy_special_erfc", Erfc]
comptime _WordNdtr = _UnaryWord["scipy_special_ndtr", Ndtr]
comptime _WordExprel = _UnaryWord["scipy_special_exprel", Exprel]
comptime _WordSoftplus = _UnaryWord["scipy_special_softplus", Softplus]
comptime _WordLogit = _UnaryWord["scipy_special_logit", Logit]


def scipy_special_log_expit(y: Noun) raises -> Noun:
    return _WordLogExpit.monad(y)


def scipy_special_erf(y: Noun) raises -> Noun:
    return _WordErf.monad(y)


def scipy_special_erfc(y: Noun) raises -> Noun:
    return _WordErfc.monad(y)


def scipy_special_ndtr(y: Noun) raises -> Noun:
    return _WordNdtr.monad(y)


def scipy_special_exprel(y: Noun) raises -> Noun:
    return _WordExprel.monad(y)


def scipy_special_softplus(y: Noun) raises -> Noun:
    return _WordSoftplus.monad(y)


def scipy_special_logit(y: Noun) raises -> Noun:
    return _WordLogit.monad(y)


comptime _WordI0e = _UnaryWord["scipy_special_i0e", I0e]


def scipy_special_i0e(y: Noun) raises -> Noun:
    return _WordI0e.monad(y)


comptime _WordScipyI0 = _UnaryWord["scipy_special_i0", I0]


def scipy_special_i0(y: Noun) raises -> Noun:
    return _WordScipyI0.monad(y)


comptime _WordI1e = _UnaryWord["scipy_special_i1e", I1e]


def scipy_special_i1e(y: Noun) raises -> Noun:
    return _WordI1e.monad(y)


comptime _WordScipyI1 = _UnaryWord["scipy_special_i1", I1]


def scipy_special_i1(y: Noun) raises -> Noun:
    return _WordScipyI1.monad(y)


comptime _WordScipyCbrt = _UnaryWord["scipy_special_cbrt", _Libm["cbrt"]]


def scipy_special_cbrt(y: Noun) raises -> Noun:
    return _WordScipyCbrt.monad(y)


comptime _WordScipyLog1p = _UnaryWord["scipy_special_log1p", Log1p]


def scipy_special_log1p(y: Noun) raises -> Noun:
    return _WordScipyLog1p.monad(y)
