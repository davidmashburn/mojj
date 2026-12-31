"""Typed numerical expressions and bounded J phrases."""

from .core import (
    Add, After, Compose, Identity, Input, Map, Mean, Moments, Negate, PopulationMoments,
    ReductionExpr, ScalarOp, Scale, SeriesExpr, Sqrt, Square, Sum,
    evaluate, materialize,
)
from .strings import Expr, jj
from .calculus import Formula, calculus
from .dense import Diagonal, Matmul, Solve
from .diagonal import diagonal, diagonal_dot
from .matmul import matmul, matmul_native
from .openblas import load_openblas_matmul
from .solve import solve
from .spatial_distance import (
    scipy_spatial_distance_braycurtis, scipy_spatial_distance_canberra,
    scipy_spatial_distance_chebyshev, scipy_spatial_distance_cityblock,
    scipy_spatial_distance_euclidean, scipy_spatial_distance_sqeuclidean,
)

from .numpy_unary import (
    numpy_absolute, numpy_acosh, numpy_angle, numpy_arccos, numpy_arcsin, numpy_arctan, numpy_asinh, numpy_atanh, numpy_cos, numpy_cosh, numpy_deg2rad, numpy_exp, numpy_exp2, numpy_expm1, numpy_log, numpy_log10, numpy_log1p, numpy_log2,
    numpy_cbrt, numpy_ceil, numpy_conjugate, numpy_floor, numpy_i0, numpy_imag, numpy_nan_to_num, numpy_negative, numpy_positive, numpy_rad2deg, numpy_real, numpy_reciprocal, numpy_rint, numpy_sign, numpy_sin, numpy_sinc, numpy_sinh, numpy_spacing, numpy_sqrt, numpy_square, numpy_tan, numpy_tanh, numpy_trunc,
    scipy_special_expit,
)
from .scipy_special import (
    I0, I0e, scipy_special_i0, scipy_special_i0e, I1, I1e, scipy_special_i1, scipy_special_i1e, scipy_special_cbrt, scipy_special_log1p, Erf, Erfc, Exprel, LogExpit, Logit, Ndtr, Softplus, scipy_special_erf, scipy_special_erfc,
    scipy_special_exprel, scipy_special_log_expit, scipy_special_logit, scipy_special_ndtr, scipy_special_softplus,
)
from .numpy_argextrema import numpy_argmax, numpy_argmin
from .scipy_logsumexp import scipy_special_logsumexp
from .scipy_softmax import scipy_special_log_softmax, scipy_special_softmax
from .scipy_simpson import scipy_integrate_simpson
from .scipy_entropy import scipy_special_entr, scipy_special_rel_entr, scipy_special_xlog1py, scipy_special_xlogy
from .scipy_cumulative_trapezoid import scipy_integrate_cumulative_trapezoid
from .numpy_trapezoid import numpy_trapezoid, scipy_integrate_trapezoid
from .numpy_extrema import numpy_max, numpy_min, numpy_nanmax, numpy_nanmin, numpy_ptp
from .numpy_permutations import numpy_moveaxis, numpy_swapaxes, numpy_transpose
from .numpy_flip import numpy_flip, numpy_fliplr, numpy_flipud
from .numpy_sort import numpy_argsort, numpy_sort
from .numpy_join import numpy_concatenate, numpy_stack
from .numpy_average import numpy_average
from .numpy_predicates import numpy_isfinite, numpy_isinf, numpy_isnan, numpy_isneginf, numpy_isposinf, numpy_logical_not, numpy_signbit
from .numpy_truth import numpy_all, numpy_any, numpy_count_nonzero
from .numpy_where import numpy_where
from .numpy_searchsorted import NumpySearchSide, numpy_searchsorted
from .numpy_take import NumpyTakeMode, numpy_take
from .numpy_take_along_axis import numpy_take_along_axis
from .sparse_csr import scipy_sparse_csr_matvec
from .numpy_interp import numpy_interp
from .numpy_gradient import numpy_gradient
from .numpy_signal import NumpySignalMode, numpy_convolve, numpy_correlate
from .numpy_statistics import numpy_std, numpy_var
from .numpy_scans import numpy_cumprod, numpy_cumsum
from .numpy_arrays import numpy_add, numpy_arctan2, numpy_copysign, numpy_diff, numpy_divide, numpy_fmod, numpy_heaviside, numpy_hypot, numpy_logaddexp, numpy_maximum, numpy_minimum, numpy_multiply, numpy_nextafter, numpy_power, numpy_subtract
from .numpy_reductions import numpy_mean, numpy_nanmean, numpy_nanprod, numpy_nansum, numpy_prod, numpy_sum
from .nouns import Noun
from .views import StridedView
from .reductions import MeanFold, SharedReduce, StreamingFold, SumFold
from .modifiers import Repeat
from .scientific import (
    Expit, Expm1, Log1p, binary_repr, cumulative_trapezoid, diff, packbits,
    trapezoid, unpackbits,
)
from .autodiff import ArrayGrad, Bindings
from .scalar_rules import Chain, Rule, ScalarRule
