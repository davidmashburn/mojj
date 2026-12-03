"""Opt-in retained LP64 OpenBLAS prototype; serial callers only.

The caller selects a trusted OpenBLAS 0.3.x shared library. Loading native
code is a trust boundary: the configuration check is ABI negotiation with
that library, not validation of arbitrary or malicious native code.
"""

from std.collections import List
from std.ffi import OwnedDLHandle, _DLCallable
from std.memory import Pointer

from ._accelerate import _ROW_MAJOR, _NO_TRANSPOSE
from .matmul import _matmul_dimensions
from .nouns import Noun


comptime _GET_CONFIG = "openblas_get_config"
comptime _DGEMM = "cblas_dgemm"
comptime _SUPPORTED_CONFIG_PREFIX = "OpenBLAS 0.3."
comptime _ILP64_FLAG = "USE64BITINT"
comptime _NO_CBLAS_FLAG = "NO_CBLAS"
comptime _MAX_CONFIG_BYTES = 256


def _checked_configuration(ref library: OwnedDLHandle) raises -> String:
    if not library.check_symbol(_GET_CONFIG):
        raise Error("OpenBLAS provider is missing openblas_get_config; ABI unverified")
    # This no-argument C-string interface does not depend on blasint width.
    var get_config = library.get_function[Pointer[UInt8, ImmutAnyOrigin]](_GET_CONFIG)
    var data = get_config()
    if Int(data) == 0:
        raise Error("OpenBLAS provider returned a null configuration; ABI unverified")
    var config = String()
    for i in range(_MAX_CONFIG_BYTES):
        var byte = data[unsafe_offset=i]
        if byte == 0:
            if not config.startswith(_SUPPORTED_CONFIG_PREFIX):
                raise Error("OpenBLAS prototype requires a verified OpenBLAS 0.3.x configuration")
            if _ILP64_FLAG in config:
                raise Error("OpenBLAS ILP64 (USE64BITINT) is incompatible; LP64 is required")
            if _NO_CBLAS_FLAG in config:
                raise Error("OpenBLAS provider was built without CBLAS")
            return config^
        config += String(chr(Int(byte)))
    raise Error("OpenBLAS configuration is not terminated within 256 bytes; ABI unverified")


@fieldwise_init
struct _OpenBLASMatmul[origin: Origin[mut=False]]:
    """Check the ABI and resolve DGEMM once, borrowing a caller-owned library.

    Obtain only through load_openblas_matmul with a handle for a trusted
    OpenBLAS 0.3.x path. The symbol cannot outlive that owner. Calls borrow
    inputs and return fresh value-owned storage; no matrix pointers are kept.
    Missing symbols or incompatible configurations raise at construction.
    There is no global cache, thread change, threshold or native fallback.

    A mutable receiver serializes uses of this object. Construction and use
    of ALL instances must also be externally serialized with every other
    OpenBLAS operation in this process. The native configuration getter uses
    shared mutable storage. Parallel callers are outside this prototype's
    contract, including distinct objects or handles for the same library.
    """

    var _gemm: _DLCallable[NoneType, Self.origin]
    var _configuration: String

    def configuration(self) -> String:
        """Return an owned copy of the negotiated provider configuration."""
        return self._configuration

    def matmul(mut self, x: Noun, y: Noun) raises -> Noun:
        """Multiply contiguous rank-two Float64 nouns using retained LP64 DGEMM.

        Shape/storage checks match matmul_native. All dimensions, including
        empty axes, must fit signed 32-bit BLAS integers. Empty products never
        enter C. Nonempty products use provider reduction/FMA semantics.
        """
        var m, k, n, count = _matmul_dimensions(x, y)
        if max(m, max(k, n)) > Int(Int32.MAX):
            raise Error("OpenBLAS matmul requires LP64 dimensions (at most Int32.MAX)")
        var output = List[Float64](length=count, fill=0.0)
        if m != 0 and k != 0 and n != 0:
            self._gemm(
                _ROW_MAJOR, _NO_TRANSPOSE, _NO_TRANSPOSE,
                Int32(m), Int32(n), Int32(k), Float64(1),
                x.float_values.unsafe_ptr(), Int32(k),
                y.float_values.unsafe_ptr(), Int32(n), Float64(0),
                output.unsafe_ptr(), Int32(n),
            )
        var result = Noun(Float64(0))
        result.rank = 2
        var dims: List[Int] = [m, n]
        result._dimensions = dims^
        result.float_values = output^
        return result^


def load_openblas_matmul(ref library: OwnedDLHandle) raises -> _OpenBLASMatmul[origin_of(library)]:
    """Negotiate LP64 and retain DGEMM, borrowing the caller's live handle.

    Open the caller-selected path with std.ffi.OwnedDLHandle first. Keep it
    alive through the provider's last call; Mojo enforces this borrow. All
    constructors and calls into this provider/library must be serial across
    the process. No unsafe DGEMM call is made to probe the integer ABI.
    """
    var configuration = _checked_configuration(library)
    if not library.check_symbol(_DGEMM):
        raise Error("OpenBLAS provider is missing LP64 cblas_dgemm")
    return _OpenBLASMatmul[origin_of(library)](
        library.get_function[NoneType](_DGEMM), configuration^,
    )
