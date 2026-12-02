"""Shared contiguous Float64 reduction."""

from std.collections import List


trait _Float64Source:
    def at(self, index: Int) -> Float64:
        ...


struct _ListSource[origin: Origin[mut=False]](_Float64Source):
    var data: Pointer[List[Float64], Self.origin]

    def __init__(out self, ref[Self.origin] values: List[Float64]):
        self.data = Pointer(to=values)

    def at(self, index: Int) -> Float64:
        return self.data[][index]


def _pairwise_sum[S: _Float64Source](source: S, start: Int, count: Int) -> Float64:
    """Fixed grouping matching NumPy's contiguous Float64 pairwise kernel.

    Algorithm reference: numpy/_core/src/umath/loops_utils.h.src.
    No temporary element buffers are allocated by the reduction.
    """
    if count < 8:
        var total = Float64(-0.0)
        for index in range(count):
            total += source.at(start + index)
        return total
    if count <= 128:
        var lane0 = source.at(start)
        var lane1 = source.at(start + 1)
        var lane2 = source.at(start + 2)
        var lane3 = source.at(start + 3)
        var lane4 = source.at(start + 4)
        var lane5 = source.at(start + 5)
        var lane6 = source.at(start + 6)
        var lane7 = source.at(start + 7)
        var block_end = count - count % 8
        for index in range(8, block_end, 8):
            lane0 += source.at(start + index)
            lane1 += source.at(start + index + 1)
            lane2 += source.at(start + index + 2)
            lane3 += source.at(start + index + 3)
            lane4 += source.at(start + index + 4)
            lane5 += source.at(start + index + 5)
            lane6 += source.at(start + index + 6)
            lane7 += source.at(start + index + 7)
        var total = ((lane0 + lane1) + (lane2 + lane3)) + (
            (lane4 + lane5) + (lane6 + lane7)
        )
        for index in range(block_end, count):
            total += source.at(start + index)
        return total
    var split = count // 2
    split -= split % 8
    return _pairwise_sum(source, start, split) + _pairwise_sum(
        source, start + split, count - split
    )
