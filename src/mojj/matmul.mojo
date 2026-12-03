"""Dense Float64 matrix products with optional system-provider dispatch."""

from std.collections import List
from std.memory import Pointer
from std.sys import size_of

from ._accelerate import ACCELERATE_LIBRARY, DenseBackend, try_dgemm
from .nouns import Noun, NounDType, shape_size


comptime _MATRIX_RANK = 2
comptime _SIMD_WIDTH = 4
comptime _TILE = 32
# Packaged public-call crossover on the recorded M4: 32 stays native, 36 is
# marginal, and 40 consistently favors Accelerate. See dispatch-matmul/RESULTS.
comptime _ACCELERATE_MIN_WORK = 40 * 40 * 40


def _fixed_product[size: Int, *, origin: Origin[mut=True]](
    a: Pointer[Float64, _], b: Pointer[Float64, _],
    c: Pointer[Float64, origin],
):
    comptime for i in range(size):
        comptime if size == 8:
            comptime for block in range(size // _SIMD_WIDTH):
                var total = SIMD[DType.float64, _SIMD_WIDTH](0.0)
                comptime for k in range(size):
                    total += a[unsafe_offset=i * size + k] * b.unsafe_load[width=_SIMD_WIDTH](k * size + block * _SIMD_WIDTH)
                c.unsafe_store[width=_SIMD_WIDTH](i * size + block * _SIMD_WIDTH, total)
        else:
            comptime for j in range(size):
                var total: Float64 = 0
                comptime for k in range(size):
                    total += a[unsafe_offset=i * size + k] * b[unsafe_offset=k * size + j]
                c[unsafe_offset=i * size + j] = total


def _native_product[origin: Origin[mut=True]](
    a: Pointer[Float64, _], b: Pointer[Float64, _],
    c: Pointer[Float64, origin], m: Int, k: Int, n: Int,
):
    if m == k and k == n:
        if m == 2:
            _fixed_product[2](a, b, c)
            return
        elif m == 3:
            _fixed_product[3](a, b, c)
            return
        elif m == 4:
            _fixed_product[4](a, b, c)
            return
        elif m == 8:
            _fixed_product[8](a, b, c)
            return
    # C starts at zero. Preserve ascending k order for every result element.
    for ii in range(0, m, _TILE):
        for kk in range(0, k, _TILE):
            for jj in range(0, n, _TILE):
                for i in range(ii, min(ii + _TILE, m)):
                    for t in range(kk, min(kk + _TILE, k)):
                        var av = a[unsafe_offset=i * k + t]
                        var stop = min(jj + _TILE, n)
                        var j = jj
                        while j + _SIMD_WIDTH <= stop:
                            var cv = c.unsafe_load[width=_SIMD_WIDTH](i * n + j)
                            var bv = b.unsafe_load[width=_SIMD_WIDTH](t * n + j)
                            c.unsafe_store[width=_SIMD_WIDTH](i * n + j, cv + av * bv)
                            j += _SIMD_WIDTH
                        while j < stop:
                            c[unsafe_offset=i * n + j] += av * b[unsafe_offset=t * n + j]
                            j += 1


def _matmul_dimensions(x: Noun, y: Noun) raises -> Tuple[Int, Int, Int, Int]:
    """Validate both matrices and the output byte count before allocation."""
    if x.rank != _MATRIX_RANK or y.rank != _MATRIX_RANK:
        raise Error("matmul requires rank-two matrices")
    if x.dtype != NounDType.FLOAT64 or y.dtype != NounDType.FLOAT64:
        raise Error("matmul requires Float64 matrices")
    if len(x._dimensions) != _MATRIX_RANK or len(y._dimensions) != _MATRIX_RANK:
        raise Error("matmul matrix shape metadata is invalid")
    if shape_size(x._dimensions) != len(x.float_values) or shape_size(y._dimensions) != len(y.float_values):
        raise Error("matmul matrix shape does not match storage")
    var m = x.axis_length(0)
    var k = x.axis_length(1)
    if k != y.axis_length(0):
        raise Error("matmul inner dimensions must agree")
    var n = y.axis_length(1)
    # Both dimensions are nonnegative after the input shape checks above.
    if n != 0 and m > Int.MAX // n:
        raise Error("shape atom count overflows Int")
    var count = m * n
    if count > Int.MAX // size_of[Float64]():
        raise Error("matmul output storage byte count overflows Int")
    return m, k, n, count


def _matmul_with_backend(
    x: Noun, y: Noun, backend: DenseBackend,
    library_path: String = ACCELERATE_LIBRARY,
) raises -> Noun:
    var m, k, n, count = _matmul_dimensions(x, y)
    var output = List[Float64](length=count, fill=0.0)
    if m != 0 and k != 0 and n != 0:
        # Divide before multiplying so the policy calculation cannot overflow.
        var use_provider = backend == DenseBackend.ACCELERATE
        if backend == DenseBackend.AUTO:
            use_provider = m > (_ACCELERATE_MIN_WORK - 1) // k // n
        var called = False
        if use_provider:
            called = try_dgemm(m, k, n, x.float_values, y.float_values, output, library_path)
        if not called:
            _native_product(x.float_values.unsafe_ptr(), y.float_values.unsafe_ptr(), output.unsafe_ptr(), m, k, n)
    var result = Noun(Float64(0))
    result.rank = _MATRIX_RANK
    var dims: List[Int] = [m, n]
    result._dimensions = dims^
    result.float_values = output^
    return result^


def matmul(x: Noun, y: Noun) raises -> Noun:
    """Return x @ y for contiguous rank-two Float64 nouns.

    Empty outer dimensions return the corresponding empty matrix; an empty
    inner dimension produces zeros. Inputs remain value-owned and unchanged.
    Larger products may use Accelerate on macOS. Provider reduction order and
    fused arithmetic can differ from the native implementation.
    """
    return _matmul_with_backend(x, y, DenseBackend.AUTO)


def matmul_native(x: Noun, y: Noun) raises -> Noun:
    """Compute a matrix product with native Mojo kernels on every platform."""
    return _matmul_with_backend(x, y, DenseBackend.NATIVE)
