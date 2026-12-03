"""Mojj words for NumPy operations with their own broadcasting and reduction rules."""

from ._syntax import Kind
from ._verb_base import Verb, WHOLE_NOUN_RANK
from .nouns import Noun
from .numpy_extrema import numpy_max, numpy_min
from .numpy_statistics import numpy_var, numpy_std
from .numpy_scans import numpy_cumprod, numpy_cumsum
from .numpy_arrays import numpy_add, numpy_diff, numpy_divide, numpy_multiply, numpy_subtract
from .numpy_flip import numpy_flip, numpy_fliplr, numpy_flipud
from .numpy_permutations import numpy_transpose
from .numpy_sort import numpy_argsort, numpy_sort
from .numpy_average import numpy_average
from .numpy_reductions import numpy_mean, numpy_prod, numpy_sum
from .numpy_gradient import numpy_gradient
from .numpy_searchsorted import numpy_searchsorted
from .numpy_signal import numpy_convolve, numpy_correlate
from .numpy_take import numpy_take
from .numpy_take_along_axis import numpy_take_along_axis
from .scipy_logsumexp import scipy_special_logsumexp
from .scipy_cumulative_trapezoid import scipy_integrate_cumulative_trapezoid
from .scipy_simpson import scipy_integrate_simpson
from .numpy_trapezoid import numpy_trapezoid
from .scipy_softmax import scipy_special_log_softmax, scipy_special_softmax


def _statistic(kind: Kind, y: Noun, axis: Optional[Int]) raises -> Noun:
    if kind == Kind.NUMPY_VAR:
        return numpy_var(y, axis)
    if kind == Kind.NUMPY_STD:
        return numpy_std(y, axis)
    if kind == Kind.NUMPY_MIN:
        return numpy_min(y, axis)
    if kind == Kind.NUMPY_MAX:
        return numpy_max(y, axis)
    raise Error("invalid scientific reduction")


struct NumpyVerb[kind: Kind, has_axis: Bool = False, axis: Int = 0](Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        comptime if Self.kind == Kind.NUMPY_DIFF:
            return numpy_diff(y, Self.axis if Self.has_axis else -1)
        elif Self.kind == Kind.NUMPY_FLIP:
            comptime if Self.has_axis:
                return numpy_flip(y, Self.axis)
            else:
                return numpy_flip(y)
        elif Self.kind == Kind.NUMPY_SORT:
            comptime if Self.has_axis:
                return numpy_sort(y, Self.axis)
            else:
                return numpy_sort(y)
        elif Self.kind == Kind.NUMPY_ARGSORT:
            comptime if Self.has_axis:
                return numpy_argsort(y, Self.axis)
            else:
                return numpy_argsort(y)
        elif Self.kind == Kind.NUMPY_AVERAGE:
            comptime if Self.has_axis:
                return numpy_average(y, Self.axis)
            else:
                return numpy_average(y)
        elif Self.kind == Kind.SCIPY_SPECIAL_LOGSUMEXP:
            comptime if Self.has_axis:
                return scipy_special_logsumexp(y, Self.axis)
            else:
                return scipy_special_logsumexp(y)
        elif Self.kind == Kind.SCIPY_SPECIAL_SOFTMAX:
            comptime if Self.has_axis:
                return scipy_special_softmax(y, Self.axis)
            else:
                return scipy_special_softmax(y)
        elif Self.kind == Kind.SCIPY_SPECIAL_LOG_SOFTMAX:
            comptime if Self.has_axis:
                return scipy_special_log_softmax(y, Self.axis)
            else:
                return scipy_special_log_softmax(y)
        elif Self.kind == Kind.SCIPY_INTEGRATE_SIMPSON:
            comptime if Self.has_axis:
                return scipy_integrate_simpson(y, axis=Self.axis)
            else:
                return scipy_integrate_simpson(y)
        elif Self.kind == Kind.SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID:
            comptime if Self.has_axis:
                return scipy_integrate_cumulative_trapezoid(y, axis=Self.axis)
            else:
                return scipy_integrate_cumulative_trapezoid(y)
        elif Self.kind == Kind.NUMPY_TRAPEZOID or Self.kind == Kind.SCIPY_INTEGRATE_TRAPEZOID:
            comptime if Self.has_axis:
                return numpy_trapezoid(y, axis=Self.axis)
            else:
                return numpy_trapezoid(y)
        elif Self.kind == Kind.NUMPY_CUMSUM:
            comptime if Self.has_axis:
                return numpy_cumsum(y, Self.axis)
            else:
                return numpy_cumsum(y)
        elif Self.kind == Kind.NUMPY_CUMPROD:
            comptime if Self.has_axis:
                return numpy_cumprod(y, Self.axis)
            else:
                return numpy_cumprod(y)
        elif (
            Self.kind == Kind.NUMPY_MEAN or Self.kind == Kind.NUMPY_PROD
            or Self.kind.is_statistic()
        ):
            var axis: Optional[Int] = None
            comptime if Self.has_axis:
                axis = Self.axis
            comptime if Self.kind == Kind.NUMPY_MEAN:
                return numpy_mean(y, axis)
            elif Self.kind == Kind.NUMPY_PROD:
                return numpy_prod(y, axis)
            else:
                return _statistic(Self.kind, y, axis)
        elif Self.kind == Kind.NUMPY_SUM:
            comptime if Self.has_axis:
                return numpy_sum(y, Self.axis)
            else:
                return numpy_sum(y)
        elif Self.kind == Kind.NUMPY_GRADIENT:
            return numpy_gradient(y)
        elif Self.kind == Kind.NUMPY_FLIPUD:
            return numpy_flipud(y)
        elif Self.kind == Kind.NUMPY_FLIPLR:
            return numpy_fliplr(y)
        elif Self.kind == Kind.NUMPY_TRANSPOSE:
            return numpy_transpose(y)
        else:
            raise Error(Self.describe() + " requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        comptime if Self.kind == Kind.NUMPY_ADD:
            return numpy_add(x, y)
        elif Self.kind == Kind.NUMPY_SUBTRACT:
            return numpy_subtract(x, y)
        elif Self.kind == Kind.NUMPY_MULTIPLY:
            return numpy_multiply(x, y)
        elif Self.kind == Kind.NUMPY_DIVIDE:
            return numpy_divide(x, y)
        elif Self.kind == Kind.NUMPY_CONVOLVE:
            return numpy_convolve(x, y)
        elif Self.kind == Kind.NUMPY_CORRELATE:
            return numpy_correlate(x, y)
        elif Self.kind == Kind.NUMPY_SEARCHSORTED:
            return numpy_searchsorted(x, y)
        elif Self.kind == Kind.NUMPY_TAKE:
            return numpy_take(x, y)
        elif Self.kind == Kind.NUMPY_TAKE_ALONG_AXIS:
            comptime if Self.has_axis:
                return numpy_take_along_axis(x, y, Self.axis)
            else:
                return numpy_take_along_axis(x, y)
        elif Self.kind == Kind.NUMPY_AVERAGE:
            comptime if Self.has_axis:
                return numpy_average(x, Self.axis, weights=y)
            else:
                return numpy_average(x, weights=y)
        else:
            raise Error(Self.describe() + " requires one argument")

    @staticmethod
    def describe() -> String:
        var name: String
        comptime if Self.kind == Kind.NUMPY_ADD:
            name = "numpy_add"
        elif Self.kind == Kind.NUMPY_SUBTRACT:
            name = "numpy_subtract"
        elif Self.kind == Kind.NUMPY_MULTIPLY:
            name = "numpy_multiply"
        elif Self.kind == Kind.NUMPY_DIVIDE:
            name = "numpy_divide"
        elif Self.kind == Kind.NUMPY_CONVOLVE:
            name = "numpy_convolve"
        elif Self.kind == Kind.NUMPY_CORRELATE:
            name = "numpy_correlate"
        elif Self.kind == Kind.NUMPY_GRADIENT:
            name = "numpy_gradient"
        elif Self.kind == Kind.NUMPY_SEARCHSORTED:
            name = "numpy_searchsorted"
        elif Self.kind == Kind.NUMPY_FLIPUD:
            name = "numpy_flipud"
        elif Self.kind == Kind.NUMPY_FLIPLR:
            name = "numpy_fliplr"
        elif Self.kind == Kind.NUMPY_TRANSPOSE:
            name = "numpy_transpose"
        elif Self.kind == Kind.NUMPY_TAKE:
            name = "numpy_take"
        else:
            name = Self.kind.axis_name()
        comptime if Self.has_axis:
            name += " axis " + String(Self.axis).replace("-", "_")
        return name^

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK
