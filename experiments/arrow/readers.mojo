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


@export
def read_column(
    sources_ptr: Pointer[Pointer[Float64, ImmutAnyOrigin], ImmutAnyOrigin],
    lengths_ptr: Pointer[Int, ImmutAnyOrigin],
    expected_ptr: Pointer[UInt, ImmutAnyOrigin],
    chunks: Int,
    count: Int,
    result: Pointer[Float64, MutAnyOrigin],
) abi("C") -> Int32:
    """Read one validated column while the caller owns every export."""
    var remaining = count
    if chunks <= 0 or count <= 0:
        return 0
    var sources = Span(unsafe_ptr=sources_ptr, length=chunks)
    var lengths = Span(unsafe_ptr=lengths_ptr, length=chunks)
    var expected = Span(unsafe_ptr=expected_ptr, length=chunks)
    for k in range(chunks):
        if lengths[k] <= 0 or lengths[k] > remaining:
            return 0
        if UInt(sources[k]) != expected[k]:
            return 0
        remaining -= lengths[k]
    if remaining != 0:
        return 0

    # Keep the right fold across boundaries. Combining per-chunk means
    # would introduce extra rounding even with exact chunk lengths.
    var mean = MeanFold[Square]()
    for k in reversed(range(chunks)):
        var values = Span(unsafe_ptr=sources[k], length=lengths[k])
        for i in reversed(range(len(values))):
            mean.update(values[i])

    var scale = PlotScale(-8, 8, 0, 160)
    var pixels = Float64(0)
    var position = 0
    for k in range(chunks):
        var values = Span(unsafe_ptr=sources[k], length=lengths[k])
        for i in range(len(values)):
            var point = Float32(values[i])
            if not isfinite(point):
                return 0
            position += 1
            pixels += Float64(scale.map(point)) * Float64(position)
    try:
        result[] = mean.finish(count)
    except:
        return 0
    result[unsafe_offset=1] = pixels
    return 1
