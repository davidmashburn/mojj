"""One isolated arm per process. `check` never reads a performance clock."""
from std.benchmark import keep
from std.collections import List
from std.ffi import OwnedDLHandle, _DLCallable
from std.sys import argv, size_of
from std.sys.info import CompilationTarget
from std.testing import assert_equal
from std.time import perf_counter_ns
import mojj as jj
from mojj.nouns import Noun, NounDType, shape_size
from dense import matrix, reference, verify, openblas_product, _DGEMM, _THREADS, _ROW_MAJOR, _NO_TRANSPOSE


struct Arm(Equatable, ImplicitlyCopyable):
    var tag: Int

    def __init__(out self, tag: Int):
        self.tag = tag

    def __eq__(self, other: Self) -> Bool:
        return self.tag == other.tag

    comptime NATIVE = Self(0)
    comptime SCOPED = Self(1)
    comptime RETAINED = Self(2)


trait Product:
    def apply(self, x: Noun, y: Noun) raises -> Noun:
        ...


@fieldwise_init
struct Native(Product):
    @no_inline
    def apply(self, x: Noun, y: Noun) raises -> Noun:
        return jj.matmul_native(x, y)


@fieldwise_init
struct Scoped(Product):
    var path: String

    @always_inline
    def apply(self, x: Noun, y: Noun) raises -> Noun:
        # Unmodified seed arm: the handle is destroyed on EVERY call.
        return openblas_product(x, y, self.path)


@fieldwise_init
struct Retained[origin: Origin[mut=False]](Product):
    var gemm: _DLCallable[NoneType, Self.origin]

    @no_inline
    def apply(self, x: Noun, y: Noun) raises -> Noun:
        # Same validation/allocation/result construction as dense.openblas_product.
        if x.rank != 2 or y.rank != 2:
            raise Error("matmul requires rank-two matrices")
        if x.dtype != NounDType.FLOAT64 or y.dtype != NounDType.FLOAT64:
            raise Error("matmul requires Float64 matrices")
        if len(x._dimensions) != 2 or len(y._dimensions) != 2:
            raise Error("matmul matrix shape metadata is invalid")
        if shape_size(x._dimensions) != len(x.float_values) or shape_size(y._dimensions) != len(y.float_values):
            raise Error("matmul matrix shape does not match storage")
        var m = x.axis_length(0)
        var k = x.axis_length(1)
        if k != y.axis_length(0):
            raise Error("matmul inner dimensions must agree")
        var n = y.axis_length(1)
        var dims: List[Int] = [m, n]
        var count = shape_size(dims)
        if count > Int.MAX // size_of[Float64]():
            raise Error("matmul output storage byte count overflows Int")
        var output = List[Float64](length=count, fill=0.0)
        if max(m, max(k, n)) > Int(Int32.MAX):
            raise Error("OpenBLAS requires LP64 dimensions")
        if m and k and n:
            self.gemm(_ROW_MAJOR, _NO_TRANSPOSE, _NO_TRANSPOSE,
                      Int32(m), Int32(n), Int32(k), Float64(1),
                      x.float_values.unsafe_ptr(), Int32(k),
                      y.float_values.unsafe_ptr(), Int32(n), Float64(0),
                      output.unsafe_ptr(), Int32(n))
        var result = Noun(Float64(0))
        result.rank = 2
        result._dimensions = dims^
        result.float_values = output^
        return result^


def rejected[P: Product](provider: P, x: Noun, y: Noun) raises:
    var failed = False
    try:
        var unused = provider.apply(x, y)
    except:
        failed = True
    assert_equal(failed, True)


def measure[timed: Bool, P: Product](provider: P, a: List[Noun], b: List[Noun],
                                    expected: List[List[Float64]], reps: Int,
                                    variant: Int) raises -> Tuple[Int, Float64, Float64]:
    var sink: Float64 = 0
    var wanted: Float64 = 0
    var count = len(expected[0])
    var start: Int = 0
    comptime if timed:
        start = Int(perf_counter_ns())
    for rep in range(reps):
        var v = (rep + variant) % 7
        var result = provider.apply(a[v], b[v])
        var pos = (rep * 23) % count
        sink += result.float_values[pos]
        wanted += expected[v][pos]
        keep(sink)
    var ns: Int = 0
    comptime if timed:
        ns = Int(perf_counter_ns()) - start
    assert_equal(sink, wanted)
    return ns, sink, wanted


def run[P: Product](provider: P, m: Int, k: Int, n: Int, arm: String,
                    reps: Int, variant: Int, check_only: Bool, threads: Int32) raises:
    var a = List[Noun]()
    var b = List[Noun]()
    var expected = List[List[Float64]]()
    for v in range(7):
        a.append(matrix(m, k, v + 1))
        b.append(matrix(k, n, v + 11))
        expected.append(reference(a[v], b[v]))
        var result = provider.apply(a[v], b[v])
        assert_equal(result.rank, 2)
        verify(m, n, expected[v], result)
    # Metadata/shape failures and empty products are outside the clock.
    rejected(provider, Noun(Float64(1)), b[0])
    var integers = matrix(2, 3, 1)
    integers.dtype = NounDType.INT
    rejected(provider, integers, matrix(3, 2, 2))
    rejected(provider, matrix(2, 3, 1), matrix(4, 2, 2))
    var malformed = matrix(2, 3, 1)
    malformed._dimensions[0] = 3
    rejected(provider, malformed, matrix(3, 2, 2))
    malformed._dimensions.append(1)
    rejected(provider, malformed, matrix(3, 2, 2))
    for empty in range(3):
        var em = 0 if empty == 0 else 2
        var ek = 0 if empty == 1 else 3
        var en = 0 if empty == 2 else 4
        var x = matrix(em, ek, 1)
        var y = matrix(ek, en, 2)
        var result = provider.apply(x, y)
        assert_equal(result.rank, 2)
        verify(em, en, reference(x, y), result)
    var ns: Int
    var sink: Float64
    var wanted: Float64
    if check_only:
        ns, sink, wanted = measure[False](provider, a, b, expected, reps, variant)
    else:
        ns, sink, wanted = measure[True](provider, a, b, expected, reps, variant)
    print("arm,m,k,n,reps,variant,ns,sink,wanted,verified_variants,actual_threads")
    print(arm, m, k, n, reps, variant, ns, sink, wanted, 7, threads, sep=",")


def checked_threads(path: String) raises -> Int32:
    var library = OwnedDLHandle(path)
    var threads = library.get_function[Int32](_THREADS)()
    assert_equal(threads, Int32(1))
    # No handle from this probe survives into the scoped measurement.
    return threads


def main() raises:
    var args = argv()
    if len(args) != 9:
        raise Error("m k n library arm reps variant check|time required")
    var m = Int(args[1])
    var k = Int(args[2])
    var n = Int(args[3])
    var path = String(args[4])
    var arm_text = String(args[5])
    var arm = Arm.NATIVE
    if arm_text == "scoped":
        arm = Arm.SCOPED
    elif arm_text == "retained":
        arm = Arm.RETAINED
    elif arm_text != "native":
        raise Error("unknown arm")
    var reps = Int(args[6])
    var variant = Int(args[7])
    var check_only = args[8] == "check"
    if not check_only and args[8] != "time":
        raise Error("unknown mode")
    if min(m, min(k, n)) <= 0 or reps < 7 or reps > 140000 or reps % 7 or variant < 0 or variant >= 7:
        raise Error("invalid shape/reps/variant")
    if not check_only:
        comptime if not CompilationTarget.is_linux():
            raise Error("Linux timing only; use check for ABI/sink validation")
    var threads = checked_threads(path)
    if arm == Arm.NATIVE:
        run(Native(), m, k, n, arm_text, reps, variant, check_only, threads)
    elif arm == Arm.SCOPED:
        run(Scoped(path), m, k, n, arm_text, reps, variant, check_only, threads)
    else:
        var library = OwnedDLHandle(path)
        var provider = Retained[origin_of(library)](library.get_function[NoneType](_DGEMM))
        # Resolve once for the whole child process, outside all timed work.
        run(provider, m, k, n, arm_text, reps, variant, check_only, threads)
