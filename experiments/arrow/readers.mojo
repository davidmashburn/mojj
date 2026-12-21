"""Two fixed, synchronous readers. Only scalar observations leave the borrow."""

from std.math import isfinite
from mojj import MeanFold, Square
from moxi_plot.plot_point import PlotScale


@export
def mojj_read(
    source: Pointer[Float64, ImmutAnyOrigin],
    count: Int,
    expected_address: UInt,
    result: Pointer[Float64, MutAnyOrigin],
) abi("C") -> Int32:
    var values = Span(unsafe_ptr=source, length=count)
    var mean = MeanFold[Square]()
    for i in reversed(range(len(values))):
        mean.update(values[i])
    try:
        result[] = mean.finish(len(values))
    except:
        return 0
    return Int32(UInt(Pointer(to=values[0])) == expected_address)


@export
def moxi_read(
    source: Pointer[Float64, ImmutAnyOrigin],
    count: Int,
    expected_address: UInt,
    result: Pointer[Float64, MutAnyOrigin],
) abi("C") -> Int32:
    var values = Span(unsafe_ptr=source, length=count)
    var scale = PlotScale(-8, 8, 0, 160)
    var pixels = Float64(0)
    for i in range(len(values)):
        var point = Float32(values[i])
        if not isfinite(point):
            return 0
        pixels += Float64(scale.map(point)) * Float64(i + 1)
    result[] = pixels
    return Int32(UInt(Pointer(to=values[0])) == expected_address)
