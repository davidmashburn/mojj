"""Shape-preserving Float64 unary words with statically selected scalar kernels."""

from std.ffi import external_call

from ._verb_base import ATOM_RANK, Verb
from .core import ScalarOp, Sqrt
from .nouns import Noun
from .numpy_arrays import _validate_float64
from .scientific import Expm1, Log1p
from .verbs import _map_float64_vector


struct _Libm[symbol: StringLiteral](ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return external_call[Self.symbol, Float64](x)

    @staticmethod
    def describe() -> String:
        return String(Self.symbol)


struct _Absolute(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return abs(x)

    @staticmethod
    def describe() -> String:
        return "absolute"


struct _ScipyExpit(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        # SciPy returns zero once exp(-x) overflows, including at x=-710.
        return 1.0 / (1.0 + external_call["exp", Float64](-x))

    @staticmethod
    def describe() -> String:
        return "expit"


struct _UnaryWord[word: StringLiteral, Op: ScalarOp](Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        _validate_float64(y)
        if y.is_scalar():
            return Noun(Self.Op.apply(y.float_value))
        var result = _map_float64_vector[Self](y.float_values)
        if not y.is_vector():
            result.set_shape(y.dims())
        return result^

    @staticmethod
    def has_float64_monad() -> Bool:
        return True

    @staticmethod
    def float64_monad(value: Float64) -> Float64:
        return Self.Op.apply(value)

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error(Self.describe() + " requires one argument")

    @staticmethod
    def describe() -> String:
        return String(Self.word)

    @staticmethod
    def monad_rank() -> Int:
        return ATOM_RANK

    @staticmethod
    def left_rank() -> Int:
        return ATOM_RANK

    @staticmethod
    def right_rank() -> Int:
        return ATOM_RANK


comptime _WordExpm1 = _UnaryWord["numpy_expm1", Expm1]
comptime _WordLog1p = _UnaryWord["numpy_log1p", Log1p]
comptime _WordExp = _UnaryWord["numpy_exp", _Libm["exp"]]
comptime _WordLog = _UnaryWord["numpy_log", _Libm["log"]]
comptime _WordSqrt = _UnaryWord["numpy_sqrt", Sqrt]
comptime _WordAbsolute = _UnaryWord["numpy_absolute", _Absolute]
comptime _WordSin = _UnaryWord["numpy_sin", _Libm["sin"]]
comptime _WordCos = _UnaryWord["numpy_cos", _Libm["cos"]]
comptime _WordTanh = _UnaryWord["numpy_tanh", _Libm["tanh"]]
comptime _WordExpit = _UnaryWord["scipy_special_expit", _ScipyExpit]


struct _Registry[*words: Verb]:
    @staticmethod
    def index(name: String) -> Int:
        comptime for i in range(len(Self.words)):
            if name == Self.words[i].describe():
                return i
        return -1

    @staticmethod
    def run(index: Int, y: Noun) raises -> Noun:
        comptime for i in range(len(Self.words)):
            if index == i:
                return Self.words[i].monad(y)
        raise Error("unknown scientific unary operation")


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


def numpy_absolute(y: Noun) raises -> Noun:
    return _WordAbsolute.monad(y)


def numpy_sin(y: Noun) raises -> Noun:
    return _WordSin.monad(y)


def numpy_cos(y: Noun) raises -> Noun:
    return _WordCos.monad(y)


def numpy_tanh(y: Noun) raises -> Noun:
    return _WordTanh.monad(y)


def scipy_special_expit(y: Noun) raises -> Noun:
    return _WordExpit.monad(y)
