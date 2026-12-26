"""Shape-preserving unary words with statically selected scalar kernels."""

from std.ffi import external_call
from std.math import isinf, isnan, nan
from std.memory import bitcast
from std.sys import llvm_intrinsic

from ._unary_word import _Integral, _UnaryWord
from ._scientific_names import scientific_name
from ._verb_base import Verb
from .core import ScalarOp, Sqrt
from .nouns import Noun
from ._i0 import I0
from .scipy_special import _WordI0e, _WordI1e, _WordScipyCbrt, _WordScipyLog1p, _WordScipyI0, _WordScipyI1, _WordErf, _WordErfc, _WordExprel, _WordLogExpit, _WordLogit, _WordNdtr, _WordSoftplus
from .scientific import Expm1, Log1p, _Libm
from .scipy_entropy import _WordEntr


struct _RoundEven(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return llvm_intrinsic["llvm.roundeven.f64", Float64](x)

    @staticmethod
    def describe() -> String:
        return "rint"


struct _Absolute(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return abs(x)

    @staticmethod
    def describe() -> String:
        return "absolute"


struct _Sign(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        if x > 0.0:
            return 1.0
        if x < 0.0:
            return -1.0
        return x

    @staticmethod
    def describe() -> String:
        return "sign"


struct _Square(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return x * x

    @staticmethod
    def describe() -> String:
        return "square"


struct _Deg2Rad(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return x * 0.017453292519943295

    @staticmethod
    def describe() -> String:
        return "deg2rad"


struct _Rad2Deg(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return x * 57.29577951308232

    @staticmethod
    def describe() -> String:
        return "rad2deg"


struct _Sinc(ScalarOp):
    comptime _Pi = bitcast[DType.float64](UInt64(0x400921fb54442d18))
    comptime _One = bitcast[DType.float64](UInt64(0x3ff0000000000000))

    @staticmethod
    def apply(x: Float64) -> Float64:
        if isnan(x):
            return x
        if isinf(x):
            return nan[DType.float64]()
        if x == 0.0:
            return Self._One
        var px = Self._Pi * x
        return external_call["sin", Float64](px) / px

    @staticmethod
    def describe() -> String:
        return "sinc"


struct _Spacing(ScalarOp):
    comptime _Subnormal = bitcast[DType.float64](UInt64(0x1))
    comptime _PosInf = bitcast[DType.float64](UInt64(0x7ff0000000000000))

    @staticmethod
    def apply(x: Float64) -> Float64:
        if isnan(x):
            return x
        if isinf(x):
            return nan[DType.float64]()
        if x == 0.0:
            return Self._Subnormal
        var toward = external_call["copysign", Float64](Self._PosInf, x)
        var next_x = external_call["nextafter", Float64](x, toward)
        return next_x - x

    @staticmethod
    def describe() -> String:
        return "spacing"


struct _NanToNum(ScalarOp):
    comptime _PosZero = bitcast[DType.float64](UInt64(0x0))
    comptime _LargestFinite = bitcast[DType.float64](UInt64(0x7fefffffffffffff))
    comptime _MostNegativeFinite = bitcast[DType.float64](UInt64(0xffefffffffffffff))

    @staticmethod
    def apply(x: Float64) -> Float64:
        if isnan(x):
            return Self._PosZero
        if isinf(x):
            if x > 0.0:
                return Self._LargestFinite
            return Self._MostNegativeFinite
        return x

    @staticmethod
    def describe() -> String:
        return "nan_to_num"


struct _Angle(ScalarOp):
    comptime _Pi = bitcast[DType.float64](UInt64(0x400921fb54442d18))
    comptime _PosZero = bitcast[DType.float64](UInt64(0x0))

    @staticmethod
    def apply(x: Float64) -> Float64:
        if isnan(x):
            return x
        if bitcast[DType.uint64](x) >> 63:
            return Self._Pi
        return Self._PosZero

    @staticmethod
    def describe() -> String:
        return "angle"


struct _Negative(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return -x

    @staticmethod
    def describe() -> String:
        return "negative"


struct _Positive(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return x

    @staticmethod
    def describe() -> String:
        return "positive"


struct _Real(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return x

    @staticmethod
    def describe() -> String:
        return "real"


struct _Imag(ScalarOp):
    comptime _PosZero = bitcast[DType.float64](UInt64(0x0))

    @staticmethod
    def apply(x: Float64) -> Float64:
        return Self._PosZero

    @staticmethod
    def describe() -> String:
        return "imag"


struct _Reciprocal(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return 1.0 / x

    @staticmethod
    def describe() -> String:
        return "reciprocal"


struct _ScipyExpit(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        # SciPy returns zero once exp(-x) overflows, including at x=-710.
        return 1.0 / (1.0 + external_call["exp", Float64](-x))

    @staticmethod
    def describe() -> String:
        return "expit"


comptime _WordExpm1 = _UnaryWord["numpy_expm1", Expm1]
comptime _WordLog1p = _UnaryWord["numpy_log1p", Log1p]
comptime _WordExp = _UnaryWord["numpy_exp", _Libm["exp"]]
comptime _WordLog = _UnaryWord["numpy_log", _Libm["log"]]
comptime _WordSqrt = _UnaryWord["numpy_sqrt", Sqrt]
comptime _WordAbsolute = _UnaryWord["numpy_absolute", _Absolute, integral=_Integral.ABSOLUTE]
comptime _WordSin = _UnaryWord["numpy_sin", _Libm["sin"]]
comptime _WordCos = _UnaryWord["numpy_cos", _Libm["cos"]]
comptime _WordTanh = _UnaryWord["numpy_tanh", _Libm["tanh"]]
comptime _WordExpit = _UnaryWord["scipy_special_expit", _ScipyExpit]
comptime _WordSign = _UnaryWord["numpy_sign", _Sign, integral=_Integral.SIGN]
comptime _WordFloor = _UnaryWord["numpy_floor", _Libm["floor"], integral=_Integral.IDENTITY]
comptime _WordCeil = _UnaryWord["numpy_ceil", _Libm["ceil"], integral=_Integral.IDENTITY]
comptime _WordTrunc = _UnaryWord["numpy_trunc", _Libm["trunc"], integral=_Integral.IDENTITY]
comptime _WordRint = _UnaryWord["numpy_rint", _RoundEven]
comptime _WordCbrt = _UnaryWord["numpy_cbrt", _Libm["cbrt"]]
comptime _WordLog2 = _UnaryWord["numpy_log2", _Libm["log2"]]
comptime _WordLog10 = _UnaryWord["numpy_log10", _Libm["log10"]]
comptime _WordExp2 = _UnaryWord["numpy_exp2", _Libm["exp2"]]
comptime _WordSquare = _UnaryWord["numpy_square", _Square, integral=_Integral.SQUARE]
comptime _WordReciprocal = _UnaryWord["numpy_reciprocal", _Reciprocal]
comptime _WordNegative = _UnaryWord["numpy_negative", _Negative, integral=_Integral.NEGATIVE]
comptime _WordPositive = _UnaryWord["numpy_positive", _Positive, _Integral.INT64_IDENTITY]
comptime _WordSinh = _UnaryWord["numpy_sinh", _Libm["sinh"]]
comptime _WordCosh = _UnaryWord["numpy_cosh", _Libm["cosh"]]
comptime _WordAsinh = _UnaryWord["numpy_asinh", _Libm["asinh"]]
comptime _WordAtanh = _UnaryWord["numpy_atanh", _Libm["atanh"]]
comptime _WordAcosh = _UnaryWord["numpy_acosh", _Libm["acosh"]]
comptime _WordArctan = _UnaryWord["numpy_arctan", _Libm["atan"]]
comptime _WordArcsin = _UnaryWord["numpy_arcsin", _Libm["asin"]]
comptime _WordArccos = _UnaryWord["numpy_arccos", _Libm["acos"]]
comptime _WordTan = _UnaryWord["numpy_tan", _Libm["tan"]]
comptime _WordDeg2Rad = _UnaryWord["numpy_deg2rad", _Deg2Rad]
comptime _WordRad2Deg = _UnaryWord["numpy_rad2deg", _Rad2Deg]
comptime _WordSinc = _UnaryWord["numpy_sinc", _Sinc]
comptime _WordSpacing = _UnaryWord["numpy_spacing", _Spacing]
comptime _WordNanToNum = _UnaryWord["numpy_nan_to_num", _NanToNum, _Integral.IDENTITY]
comptime _WordAngle = _UnaryWord["numpy_angle", _Angle]
# On Float64 nouns conjugation shares the real kernel.
comptime _WordConjugate = _UnaryWord["numpy_conjugate", _Real, _Integral.INT64_IDENTITY]
comptime _WordReal = _UnaryWord["numpy_real", _Real, _Integral.IDENTITY]
comptime _WordImag = _UnaryWord["numpy_imag", _Imag, _Integral.ZERO]
comptime _WordNumpyI0 = _UnaryWord["numpy_i0", I0]


struct _Registry[*words: Verb]:
    @staticmethod
    def index(name: String) -> Int:
        var canonical = scientific_name(name)
        comptime for i in range(len(Self.words)):
            if canonical == Self.words[i].describe():
                return i
        return -1

    @staticmethod
    def run(index: Int, y: Noun) raises -> Noun:
        comptime for i in range(len(Self.words)):
            if index == i:
                return Self.words[i].monad(y)
        raise Error("unknown scientific unary operation")


# The checked pairwise sum can read these maps without a temporary noun.
comptime _MappedUnaryRegistry = _Registry[_WordAbsolute, _WordEntr, _WordSquare]


comptime UnaryRegistry = _Registry[
    _WordExpm1,
    _WordLog1p,
    _WordExp,
    _WordLog,
    _WordSqrt,
    _WordAbsolute,
    _WordSin,
    _WordCos,
    _WordTanh,
    _WordExpit,
    _WordErf, _WordErfc, _WordLogExpit, _WordNdtr,
    _WordEntr,
    _WordSign,
    _WordFloor,
    _WordCeil,
    _WordTrunc,
    _WordRint,
    _WordCbrt,
    _WordLog2,
    _WordLog10,
    _WordExp2,
    _WordSquare,
    _WordReciprocal,
    _WordNegative,
    _WordPositive,
    _WordSinh,
    _WordCosh,
    _WordAsinh,
    _WordAtanh,
    _WordAcosh,
    _WordArctan,
    _WordArcsin,
    _WordArccos,
    _WordTan,
    _WordDeg2Rad,
    _WordRad2Deg,
    _WordSinc,
    _WordSpacing,
    _WordNanToNum,
    _WordAngle,
    _WordConjugate,
    _WordReal,
    _WordImag,
    # Indices are serialized by installed prepare; append new words only.
    _WordExprel,
    _WordSoftplus,
    _WordLogit,
    _WordI0e,
    _WordI1e,
    _WordNumpyI0,
    _WordScipyI0,
    _WordScipyI1,
    _WordScipyCbrt,
    _WordScipyLog1p,
]


def numpy_expm1(y: Noun) raises -> Noun:
    return _WordExpm1.monad(y)


def numpy_log1p(y: Noun) raises -> Noun:
    return _WordLog1p.monad(y)


def numpy_exp(y: Noun) raises -> Noun:
    return _WordExp.monad(y)


def numpy_log(y: Noun) raises -> Noun:
    return _WordLog.monad(y)


def numpy_sqrt(y: Noun) raises -> Noun:
    return _WordSqrt.monad(y)


def numpy_square(y: Noun) raises -> Noun:
    return _WordSquare.monad(y)


def numpy_tan(y: Noun) raises -> Noun:
    return _WordTan.monad(y)


def numpy_absolute(y: Noun) raises -> Noun:
    return _WordAbsolute.monad(y)


def numpy_sin(y: Noun) raises -> Noun:
    return _WordSin.monad(y)


def numpy_sinc(y: Noun) raises -> Noun:
    return _WordSinc.monad(y)


def numpy_cos(y: Noun) raises -> Noun:
    return _WordCos.monad(y)


def numpy_tanh(y: Noun) raises -> Noun:
    return _WordTanh.monad(y)


def scipy_special_expit(y: Noun) raises -> Noun:
    return _WordExpit.monad(y)


def numpy_sign(y: Noun) raises -> Noun:
    return _WordSign.monad(y)


def numpy_floor(y: Noun) raises -> Noun:
    return _WordFloor.monad(y)


def numpy_imag(y: Noun) raises -> Noun:
    return _WordImag.monad(y)


def numpy_nan_to_num(y: Noun) raises -> Noun:
    return _WordNanToNum.monad(y)


def numpy_ceil(y: Noun) raises -> Noun:
    return _WordCeil.monad(y)


def numpy_conjugate(y: Noun) raises -> Noun:
    return _WordConjugate.monad(y)


def numpy_trunc(y: Noun) raises -> Noun:
    return _WordTrunc.monad(y)


def numpy_reciprocal(y: Noun) raises -> Noun:
    return _WordReciprocal.monad(y)


def numpy_negative(y: Noun) raises -> Noun:
    return _WordNegative.monad(y)


def numpy_positive(y: Noun) raises -> Noun:
    return _WordPositive.monad(y)


def numpy_rint(y: Noun) raises -> Noun:
    return _WordRint.monad(y)


def numpy_cbrt(y: Noun) raises -> Noun:
    return _WordCbrt.monad(y)


def numpy_log2(y: Noun) raises -> Noun:
    return _WordLog2.monad(y)


def numpy_log10(y: Noun) raises -> Noun:
    return _WordLog10.monad(y)


def numpy_exp2(y: Noun) raises -> Noun:
    return _WordExp2.monad(y)


def numpy_sinh(y: Noun) raises -> Noun:
    return _WordSinh.monad(y)


def numpy_spacing(y: Noun) raises -> Noun:
    return _WordSpacing.monad(y)


def numpy_cosh(y: Noun) raises -> Noun:
    return _WordCosh.monad(y)


def numpy_deg2rad(y: Noun) raises -> Noun:
    return _WordDeg2Rad.monad(y)


def numpy_rad2deg(y: Noun) raises -> Noun:
    return _WordRad2Deg.monad(y)


def numpy_real(y: Noun) raises -> Noun:
    return _WordReal.monad(y)


def numpy_asinh(y: Noun) raises -> Noun:
    return _WordAsinh.monad(y)


def numpy_atanh(y: Noun) raises -> Noun:
    return _WordAtanh.monad(y)


def numpy_acosh(y: Noun) raises -> Noun:
    return _WordAcosh.monad(y)


def numpy_angle(y: Noun) raises -> Noun:
    return _WordAngle.monad(y)


def numpy_arctan(y: Noun) raises -> Noun:
    return _WordArctan.monad(y)


def numpy_arcsin(y: Noun) raises -> Noun:
    return _WordArcsin.monad(y)


def numpy_arccos(y: Noun) raises -> Noun:
    return _WordArccos.monad(y)


def numpy_i0(y: Noun) raises -> Noun:
    return _WordNumpyI0.monad(y)
