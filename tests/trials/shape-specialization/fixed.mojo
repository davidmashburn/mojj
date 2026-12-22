"""One closed Float64 composition with an optional known input extent."""

from mojj.core import Map, Mean, Square
from mojj._float64 import _rounded_intermediate


comptime DYNAMIC = -1
comptime Series = Map[Square]
comptime Generic = Mean[Series]


struct SquareMean[dtype: DType, rank: Int, extent: Int = DYNAMIC]:
    """A vector map preserves rank and element type. Its mean is scalar."""

    comptime element = Self.dtype
    comptime mapped_rank = Self.rank
    comptime output_rank = Self.mapped_rank - 1

    @staticmethod
    def evaluate(source: List[Scalar[Self.dtype]]) raises -> Float64:
        comptime assert Self.element == DType.float64, "square mean requires Float64 elements"
        comptime assert Self.mapped_rank == 1, "square mean requires a vector"
        comptime assert Self.extent >= DYNAMIC, "invalid static extent"
        ref values = rebind[List[Float64]](source)
        comptime if Self.extent == DYNAMIC:
            return Generic.evaluate(values)
        else:
            if len(values) != Self.extent:
                raise Error("input does not match the declared vector extent")
            comptime if Self.extent == 0:
                return Generic.evaluate(values)
            else:
                var total = _rounded_intermediate(Series.read(values, Self.extent - 1))
                for i in reversed(range(Self.extent - 1)):
                    total = _rounded_intermediate(Series.read(values, i)) + total
                return total / Float64(Self.extent)
