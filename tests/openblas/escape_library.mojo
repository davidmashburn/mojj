"""Must fail compilation: a retained symbol cannot escape its library."""
from std.ffi import OwnedDLHandle
import mojj as jj
from mojj.openblas import _OpenBLASMatmul


def escaped(ref unrelated: Int) raises -> _OpenBLASMatmul[origin_of(unrelated)]:
    var library = OwnedDLHandle("/unused/compiler-only-provider.so")
    return jj.load_openblas_matmul(library)


def main() raises:
    var unrelated = 1
    var provider = escaped(unrelated)
    var empty = jj.Noun(Float64(0))
    _ = provider.matmul(empty, empty)
