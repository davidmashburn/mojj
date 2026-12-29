"""Lift a Float64 kernel with optional integral semantics into a shape-preserving verb."""

from ._numpy_layout import _validate_float64
from ._noun_storage import _validate_owned
from .numpy_arrays import _multiply_int64, _subtract_int64
from .arrays import _zero_vector
from ._verb_base import ATOM_RANK, Verb
from .core import ScalarOp
from .nouns import Noun
from .verbs import _map_float64_vector


struct _Integral:
    comptime UNSUPPORTED = 0
    comptime IDENTITY = 1
    comptime ABSOLUTE = 2
    comptime NEGATIVE = 3
    comptime SQUARE = 4
    comptime SIGN = 5
    comptime INT64_IDENTITY = 6
    comptime ZERO = 7


@always_inline
def _apply_int[op: Int](value: Int) raises -> Int:
    comptime if op == _Integral.ABSOLUTE:
        return _subtract_int64(0, value) if value < 0 else value
    elif op == _Integral.NEGATIVE:
        return _subtract_int64(0, value)
    elif op == _Integral.SQUARE:
        return _multiply_int64(value, value)
    else:
        comptime assert op == _Integral.SIGN
        return Int(value > 0) - Int(value < 0)


def _validate_integral[op: Int](y: Noun) raises:
    _validate_owned(y)
    comptime if op not in (_Integral.IDENTITY, _Integral.ZERO, _Integral.ABSOLUTE):
        if y.is_bool():
            raise Error("expected an Int64 or Float64 noun")


def _apply_integral[op: Int](y: Noun) raises -> Noun:
    comptime if op == _Integral.IDENTITY or op == _Integral.INT64_IDENTITY:
        return y.copy()
    elif op == _Integral.ZERO:
        if y.is_scalar():
            return Noun(False) if y.is_bool() else Noun(0)
        var zeros = _zero_vector(y.dtype, y.length())
        if not y.is_vector():
            zeros.set_shape(y.dims())
        return zeros^
    else:
        comptime if op == _Integral.ABSOLUTE:
            if y.is_bool():
                return y.copy()
        if y.is_scalar():
            return Noun(_apply_int[op](y.int_value))
        var result = y.copy()
        for i in range(len(result.int_values)):
            result.int_values[i] = _apply_int[op](result.int_values[i])
        return result^


trait _UnaryVerb(Verb):
    @staticmethod
    def validate_input(y: Noun) raises:
        ...


struct _UnaryWord[
    word: StringLiteral, Op: ScalarOp, integral: Int = _Integral.UNSUPPORTED,
](_UnaryVerb):
    @staticmethod
    def validate_input(y: Noun) raises:
        comptime if Self.integral != _Integral.UNSUPPORTED:
            if not y.is_float64():
                _validate_integral[Self.integral](y)
                return
        _validate_float64(y)

    @staticmethod
    def monad(y: Noun) raises -> Noun:
        Self.validate_input(y)
        comptime if Self.integral != _Integral.UNSUPPORTED:
            if not y.is_float64():
                return _apply_integral[Self.integral](y)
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
