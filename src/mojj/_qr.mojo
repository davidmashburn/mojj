"""Givens rotations and pivoted QR for small dense real systems."""

from std.math import isfinite, sqrt


def _hypot(x: Float64, y: Float64) -> Float64:
    # Keep the squares bounded without introducing another libc hypot
    # declaration alongside the symbolic evaluator's math bindings.
    var scale = max(abs(x), abs(y))
    if scale == 0 or not isfinite(scale):
        return scale
    var ratio = min(abs(x), abs(y)) / scale
    return scale * sqrt(1 + ratio * ratio)


def _eliminate(mut a: List[Float64], rows: Int, width: Int, k: Int) raises:
    """Givens rotations clear column k, rotating any appended RHS too."""
    var top = k * width
    for i in range(k + 1, rows):
        var bottom = i * width
        var x = a[top + k]
        var y = a[bottom + k]
        if y == 0:
            continue
        var r = _hypot(x, y)
        if not isfinite(r):
            raise Error("QR overflow")
        var c = x / r
        var s = y / r
        a[top + k] = r
        a[bottom + k] = 0
        for j in range(k + 1, width):
            var u = a[top + j]
            var v = a[bottom + j]
            a[top + j] = c * u + s * v
            a[bottom + j] = c * v - s * u
            if not isfinite(a[top + j]) or not isfinite(a[bottom + j]):
                raise Error("nonfinite QR rotation")


def _pivoted_qr(
    mut a: List[Float64], rows: Int, mut pivots: List[Int], tolerance: Float64,
) raises -> Int:
    """Pivot the first len(pivots) columns, carrying any extra RHS through QR."""
    var terms = len(pivots)
    var width = len(a) // rows
    var threshold = Float64(0)
    for k in range(min(rows, terms)):
        var largest = Float64(0)
        var pivot = k
        for j in range(k, terms):
            var norm = Float64(0)
            for i in range(k, rows):
                norm = _hypot(norm, a[i * width + j])
                if not isfinite(norm):
                    raise Error("nonfinite QR column norm")
            if norm > largest:
                largest = norm
                pivot = j
        if k == 0:
            threshold = tolerance * largest
        if largest <= threshold:
            return k
        if pivot != k:
            var previous = pivots[k]
            pivots[k] = pivots[pivot]
            pivots[pivot] = previous
            for i in range(rows):
                var index = i * width
                var tmp = a[index + k]
                a[index + k] = a[index + pivot]
                a[index + pivot] = tmp
        _eliminate(a, rows, width, k)
    return min(rows, terms)
