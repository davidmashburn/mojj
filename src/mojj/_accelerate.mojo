"""Optional LP64 Accelerate calls; every callable borrows its live library.

There is deliberately no link-time dependency on Accelerate. Mojo 1.1 has no
supported mutable global storage, so handles are scoped to each operation.
The loader's overhead is part of the measured public dispatch crossover.
"""

from std.collections import List
from std.ffi import OwnedDLHandle, _DLCallable
from std.memory import Pointer
from std.sys.info import CompilationTarget


comptime ACCELERATE_LIBRARY = "/System/Library/Frameworks/Accelerate.framework/Accelerate"
comptime _CBLAS_DDOT = "cblas_ddot"
comptime _CBLAS_DGEMM = "cblas_dgemm"
comptime _DGESV_LP64 = "dgesv$NEWLAPACK"
comptime _DGESV_LEGACY = "dgesv_"
comptime _ROW_MAJOR: Int32 = 101
comptime _NO_TRANSPOSE: Int32 = 111


struct DenseBackend(Equatable, ImplicitlyCopyable):
    """Internal backend choice, also used to reproduce dispatch measurements."""

    var tag: Int

    def __init__(out self, tag: Int):
        self.tag = tag

    def __eq__(self, other: Self) -> Bool:
        return self.tag == other.tag

    comptime AUTO = Self(0)
    comptime NATIVE = Self(1)
    comptime ACCELERATE = Self(2)


def accelerate_available() -> Bool:
    comptime if CompilationTarget.is_macos():
        try:
            var library = OwnedDLHandle(ACCELERATE_LIBRARY)
            return library.check_symbol(_CBLAS_DGEMM)
        except:
            return False
    else:
        return False


def accelerate_solve_available() -> Bool:
    comptime if CompilationTarget.is_macos():
        try:
            var library = OwnedDLHandle(ACCELERATE_LIBRARY)
            return library.check_symbol(_DGESV_LP64) or library.check_symbol(_DGESV_LEGACY)
        except:
            return False
    else:
        return False


def open_ddot_library(path: String = ACCELERATE_LIBRARY) -> Optional[OwnedDLHandle]:
    """Open Accelerate only when its LP64 dot product is available."""
    comptime if CompilationTarget.is_macos():
        try:
            var library = OwnedDLHandle(path)
            if library.check_symbol(_CBLAS_DDOT):
                return Optional[OwnedDLHandle](library^)
        except:
            pass
    return None


@fieldwise_init
struct AccelerateDot[origin: Origin[mut=False]]:
    """Resolved LP64 ddot borrowing the handle for a complete operation."""

    var _call: _DLCallable[Float64, Self.origin]

    def apply(
        self, x: List[Float64], xi: Int, y: List[Float64], yi: Int, count: Int,
    ) raises -> Float64:
        if (
            count < 0 or count > Int(Int32.MAX)
            or xi < 0 or xi > len(x) - count or yi < 0 or yi > len(y) - count
        ):
            raise Error("ddot requires valid contiguous LP64 ranges")
        if count == 0:
            return 0.0
        return 0.0 + self._call(
            Int32(count), x.unsafe_ptr().unsafe_offset(xi), Int32(1),
            y.unsafe_ptr().unsafe_offset(yi), Int32(1),
        )


def load_ddot(ref library: OwnedDLHandle) raises -> AccelerateDot[origin_of(library)]:
    return AccelerateDot[origin_of(library)](library.get_function[Float64](_CBLAS_DDOT))


def try_dgemm(
    m: Int, k: Int, n: Int,
    a: List[Float64], b: List[Float64], mut c: List[Float64],
    library_path: String = ACCELERATE_LIBRARY,
) -> Bool:
    """Overwrite row-major C; return False without mutation if unavailable.

    Only the untransposed contiguous LP64 interface is supported. Buffer sizes
    and dimensions are checked before entering C, including zero dimensions.
    """
    if m < 1 or k < 1 or n < 1:
        return False
    if m > Int(Int32.MAX) or k > Int(Int32.MAX) or n > Int(Int32.MAX):
        return False
    if m > Int.MAX // k or k > Int.MAX // n or m > Int.MAX // n:
        return False
    if len(a) != m * k or len(b) != k * n or len(c) != m * n:
        return False
    comptime if CompilationTarget.is_macos():
        try:
            var library = OwnedDLHandle(library_path)
            var gemm = library.get_function[NoneType](_CBLAS_DGEMM)
            gemm(
                _ROW_MAJOR, _NO_TRANSPOSE, _NO_TRANSPOSE,
                Int32(m), Int32(n), Int32(k), Float64(1),
                a.unsafe_ptr(), Int32(k), b.unsafe_ptr(), Int32(n),
                Float64(0), c.unsafe_ptr(), Int32(n),
            )
            return True
        except:
            return False
    else:
        return False


def try_dgesv(
    n: Int, nrhs: Int,
    mut a: List[Float64], mut b: List[Float64], mut pivots: List[Int32],
    library_path: String = ACCELERATE_LIBRARY,
) -> Tuple[Bool, Int]:
    """Solve in-place column-major buffers, returning (called, LAPACK info).

    False guarantees all buffers are unchanged. New LAPACK and legacy LAPACK
    both use explicit 32-bit integers here; their return signatures differ.
    """
    if n < 1 or nrhs < 1 or n > Int(Int32.MAX) or nrhs > Int(Int32.MAX):
        return False, 0
    if n > Int.MAX // n or n > Int.MAX // nrhs:
        return False, 0
    if len(a) != n * n or len(b) != n * nrhs or len(pivots) != n:
        return False, 0
    comptime if CompilationTarget.is_macos():
        try:
            var library = OwnedDLHandle(library_path)
            var size = Int32(n)
            var rhs_count = Int32(nrhs)
            var lda = Int32(n)
            var ldb = Int32(n)
            var info = Int32(0)
            if library.check_symbol(_DGESV_LP64):
                var solve = library.get_function[NoneType](_DGESV_LP64)
                solve(
                    Pointer(to=size), Pointer(to=rhs_count), a.unsafe_ptr(),
                    Pointer(to=lda), pivots.unsafe_ptr(), b.unsafe_ptr(),
                    Pointer(to=ldb), Pointer(to=info),
                )
            else:
                var solve = library.get_function[Int32](_DGESV_LEGACY)
                _ = solve(
                    Pointer(to=size), Pointer(to=rhs_count), a.unsafe_ptr(),
                    Pointer(to=lda), pivots.unsafe_ptr(), b.unsafe_ptr(),
                    Pointer(to=ldb), Pointer(to=info),
                )
            return True, Int(info)
        except:
            return False, 0
    else:
        return False, 0
