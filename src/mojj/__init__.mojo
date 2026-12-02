"""Typed numerical expressions and bounded J phrases."""

from .core import (
    Add, After, Compose, Identity, Input, Map, Mean, Moments, Negate, PopulationMoments,
    ReductionExpr, ScalarOp, Scale, SeriesExpr, Sqrt, Square, Sum,
    evaluate, materialize,
)
from .strings import Expr, jj
from .dense import Diagonal, Matmul, Solve
from .diagonal import diagonal, diagonal_dot
from .matmul import matmul, matmul_native
from .solve import solve
from .spatial_distance import (
    scipy_spatial_distance_braycurtis, scipy_spatial_distance_canberra,
    scipy_spatial_distance_chebyshev, scipy_spatial_distance_cityblock,
    scipy_spatial_distance_euclidean,
)

from .numpy_arrays import numpy_add, numpy_diff, numpy_sum
from .nouns import Noun
from .views import StridedView
from .reductions import MeanFold, SharedReduce, StreamingFold, SumFold
from .modifiers import Repeat
from .scientific import (
    Expit, Expm1, Log1p, binary_repr, cumulative_trapezoid, diff, packbits,
    trapezoid, unpackbits,
)
