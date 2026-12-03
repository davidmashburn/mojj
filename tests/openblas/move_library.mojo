"""Must fail compilation: moving the owner invalidates a live provider."""
from std.ffi import OwnedDLHandle
import mojj as jj


def main() raises:
    var library = OwnedDLHandle("/unused/compiler-only-provider.so")
    var provider = jj.load_openblas_matmul(library)
    var moved = library^
    var empty = jj.Noun(Float64(0))
    _ = provider.matmul(empty, empty)
    _ = moved.check_symbol("unused")
