"""Trial of positive-width Float64 sum prefix using an existing input view."""
import mojj as jj


def sliding[origin: Origin[mut=False]](
    view: jj.StridedView[origin], width: Int,
) raises -> List[Float64]:
    if width <= 0:
        raise Error("trial requires a positive width")
    if len(view):
        # A monotone stride puts the highest owner position at one end.
        # Match materialize() after shrinkage even when no window fits.
        _ = view[0]
        _ = view[len(view) - 1]
    var count = max(0, len(view) - width + 1)
    var result = List[Float64](capacity=count)
    for start in range(count):
        var fold = jj.SumFold[]()
        for i in reversed(range(start, start + width)):
            fold.update(view[i])
        result.append(fold.finish(width))
    return result^


def write_back(
    mut owner: List[Float64], start: Int, count: Int, stride: Int,
    width: Int, destination: Int,
) raises:
    # The result list stages every output before any potentially aliased write.
    var result = sliding(jj.StridedView(owner, start, count, stride), width)
    if destination < 0 or destination > len(owner) - len(result):
        raise Error("output does not fit")
    for i in range(len(result)):
        owner[destination + i] = result[i]
