"""Float64 GEMM experiment; all implementations overwrite C = A @ B.

AoS is ordinary contiguous row-major [batch, rows, columns]. The packed
candidate uses [matrix-cell, padded-batch] and explicit four-wide SIMD across
independent matrices. Every timed sample is validated outside its timer.
"""
from std.benchmark import keep
from std.collections import List
from std.ffi import external_call
from std.memory import Pointer
from std.sys import argv
from std.time import perf_counter_ns


struct Kernel(Equatable, ImplicitlyCopyable):
    var code: Int

    def __init__(out self, code: Int):
        self.code = code

    def __eq__(self, other: Self) -> Bool:
        return self.code == other.code

    comptime FIXED = Self(0)
    comptime PACKED = Self(1)
    comptime ACCELERATE = Self(2)
    comptime GENERIC = Self(3)

    def label(self) -> String:
        if self == Self.FIXED:
            return "mojo_fixed_aos"
        if self == Self.PACKED:
            return "mojo_fixed_soa4"
        if self == Self.ACCELERATE:
            return "accelerate_dgemm_loop"
        return "mojo_generic_blocked"


struct Scope(Equatable, ImplicitlyCopyable):
    var code: Int

    def __init__(out self, code: Int):
        self.code = code

    def __eq__(self, other: Self) -> Bool:
        return self.code == other.code

    comptime PREPARED = Self(0)
    comptime PUBLIC = Self(1)
    comptime PACK = Self(2)
    comptime UNPACK = Self(3)

    def label(self) -> String:
        if self == Self.PREPARED:
            return "prepared"
        if self == Self.PUBLIC:
            return "allocating_aos_wrapper"
        if self == Self.PACK:
            return "pack_two_inputs"
        return "unpack_output"


comptime WIDTH = 4
comptime TILE = 32
comptime GUARD = 1.23456789e99


def data(size: Int, seed: Int) -> List[Float64]:
    var out = List[Float64](length=size, fill=0.0)
    for i in range(size):
        # Dyadic bounded values make all reference products and sums exact for
        # these dimensions, despite different BLAS reduction/FMA strategies.
        out[i] = Float64((i * 17 + seed * 13 + i // 97) % 61 - 30) / 16.0
    return out^


def padded(batch: Int) -> Int:
    return ((batch + WIDTH - 1) // WIDTH) * WIDTH


@no_inline
def pack[n: Int, *, origin: Origin[mut=True]](
    source: Pointer[Float64, _], target: Pointer[Float64, origin], batch: Int
):
    var stride = padded(batch)
    for cell in range(n * n):
        for q in range(batch):
            target[unsafe_offset=cell * stride + q] = source[unsafe_offset=q * n * n + cell]
        for q in range(batch, stride):
            target[unsafe_offset=cell * stride + q] = 0.0


@no_inline
def unpack[n: Int, *, origin: Origin[mut=True]](
    source: Pointer[Float64, _], target: Pointer[Float64, origin], batch: Int
):
    var stride = padded(batch)
    for q in range(batch):
        for cell in range(n * n):
            target[unsafe_offset=q * n * n + cell] = source[unsafe_offset=cell * stride + q]


@no_inline
def fixed[n: Int, *, origin: Origin[mut=True]](
    a: Pointer[Float64, _], b: Pointer[Float64, _], c: Pointer[Float64, origin], batch: Int
):
    for q in range(batch):
        var base = q * n * n
        comptime for i in range(n):
            comptime if n == 8:
                comptime for block in range(n // WIDTH):
                    var acc = SIMD[DType.float64, WIDTH](0.0)
                    comptime for k in range(n):
                        acc += a[unsafe_offset=base + i * n + k] * b.unsafe_load[width=WIDTH](base + k * n + block * WIDTH)
                    c.unsafe_store[width=WIDTH](base + i * n + block * WIDTH, acc)
            else:
                comptime for j in range(n):
                    var acc = 0.0
                    comptime for k in range(n):
                        acc += a[unsafe_offset=base + i * n + k] * b[unsafe_offset=base + k * n + j]
                    c[unsafe_offset=base + i * n + j] = acc


@no_inline
def packed[n: Int, *, origin: Origin[mut=True]](
    a: Pointer[Float64, _], b: Pointer[Float64, _], c: Pointer[Float64, origin], batch: Int
):
    var stride = padded(batch)
    for q in range(0, stride, WIDTH):
        comptime for i in range(n):
            comptime for j in range(n):
                var acc = SIMD[DType.float64, WIDTH](0.0)
                comptime for k in range(n):
                    acc += a.unsafe_load[width=WIDTH]((i * n + k) * stride + q) * b.unsafe_load[width=WIDTH]((k * n + j) * stride + q)
                c.unsafe_store[width=WIDTH]((i * n + j) * stride + q, acc)


@no_inline
def generic[origin: Origin[mut=True]](
    a: Pointer[Float64, _], b: Pointer[Float64, _], c: Pointer[Float64, origin],
    batch: Int, m: Int, k: Int, n: Int
):
    # Dynamic dimensions, cache tiles, and explicit SIMD across output columns.
    # This is a bounded experiment kernel, not a BLAS-quality implementation.
    for q in range(batch):
        var aa = q * m * k
        var bb = q * k * n
        var cc = q * m * n
        for idx in range(m * n):
            c[unsafe_offset=cc + idx] = 0.0
        for ii in range(0, m, TILE):
            for kk in range(0, k, TILE):
                for jj in range(0, n, TILE):
                    for i in range(ii, min(ii + TILE, m)):
                        for t in range(kk, min(kk + TILE, k)):
                            var av = a[unsafe_offset=aa + i * k + t]
                            var stop = min(jj + TILE, n)
                            var j = jj
                            while j + WIDTH <= stop:
                                var cv = c.unsafe_load[width=WIDTH](cc + i * n + j)
                                var bv = b.unsafe_load[width=WIDTH](bb + t * n + j)
                                c.unsafe_store[width=WIDTH](cc + i * n + j, cv + av * bv)
                                j += WIDTH
                            while j < stop:
                                c[unsafe_offset=cc + i * n + j] += av * b[unsafe_offset=bb + t * n + j]
                                j += 1


@no_inline
def accelerate[origin: Origin[mut=True]](
    a: Pointer[Float64, _], b: Pointer[Float64, _], c: Pointer[Float64, origin],
    batch: Int, m: Int, k: Int, n: Int
):
    _ = external_call["gemm_accelerate", Int32](a, b, c, Int64(batch), Int64(m), Int64(k), Int64(n))


def reference(a: List[Float64], b: List[Float64], batch: Int, m: Int, k: Int, n: Int) -> List[Float64]:
    var c = List[Float64](length=batch * m * n, fill=0.0)
    for q in range(batch):
        for i in range(m):
            for j in range(n):
                var acc = 0.0
                for t in range(k):
                    acc += a[q * m * k + i * k + t] * b[q * k * n + t * n + j]
                c[q * m * n + i * n + j] = acc
    return c^


def validate(expected: List[Float64], actual: List[Float64], offset: Int = 0) raises:
    for i in range(len(expected)):
        if expected[i] != actual[i + offset]:
            raise Error("GEMM mismatch at " + String(i) + ": expected " + String(expected[i]) + ", actual " + String(actual[i + offset]))


def guarded_check[n: Int](batch: Int) raises:
    var a = data(batch * n * n, 7)
    var b = data(batch * n * n, 11)
    var expected = reference(a, b, batch, n, n, n)
    var c = List[Float64](length=len(expected) + 2, fill=GUARD)
    fixed[n](a.unsafe_ptr(), b.unsafe_ptr(), c.unsafe_ptr().unsafe_offset(1), batch)
    validate(expected, c, 1)
    if c[0] != GUARD or c[len(c) - 1] != GUARD:
        raise Error("fixed overwrote a guard")
    accelerate(a.unsafe_ptr(), b.unsafe_ptr(), c.unsafe_ptr().unsafe_offset(1), batch, n, n, n)
    validate(expected, c, 1)
    generic(a.unsafe_ptr(), b.unsafe_ptr(), c.unsafe_ptr().unsafe_offset(1), batch, n, n, n)
    validate(expected, c, 1)
    if c[0] != GUARD or c[len(c) - 1] != GUARD:
        raise Error("generic or Accelerate overwrote a guard")
    var pa = List[Float64](length=padded(batch) * n * n + 2, fill=GUARD)
    var pb = List[Float64](length=padded(batch) * n * n + 2, fill=GUARD)
    var pc = List[Float64](length=padded(batch) * n * n + 2, fill=GUARD)
    pack[n](a.unsafe_ptr(), pa.unsafe_ptr().unsafe_offset(1), batch)
    pack[n](b.unsafe_ptr(), pb.unsafe_ptr().unsafe_offset(1), batch)
    packed[n](pa.unsafe_ptr().unsafe_offset(1), pb.unsafe_ptr().unsafe_offset(1), pc.unsafe_ptr().unsafe_offset(1), batch)
    unpack[n](pc.unsafe_ptr().unsafe_offset(1), c.unsafe_ptr().unsafe_offset(1), batch)
    validate(expected, c, 1)
    if c[0] != GUARD or c[len(c) - 1] != GUARD or pa[0] != GUARD or pa[len(pa) - 1] != GUARD or pb[0] != GUARD or pb[len(pb) - 1] != GUARD or pc[0] != GUARD or pc[len(pc) - 1] != GUARD:
        raise Error("packed pipeline overwrote a guard")


def execute[n: Int, kernel: Kernel, scope: Scope](a: List[Float64], b: List[Float64], mut c: List[Float64], mut pa: List[Float64], mut pb: List[Float64], mut pc: List[Float64], batch: Int, m: Int, k: Int, cols: Int) raises -> Float64:
    if scope == Scope.PACK:
        pack[n](a.unsafe_ptr(), pa.unsafe_ptr(), batch)
        pack[n](b.unsafe_ptr(), pb.unsafe_ptr(), batch)
        keep(pa.unsafe_ptr())
        keep(pb.unsafe_ptr())
        return pa[0] + pb[len(pb) - 1]
    if scope == Scope.UNPACK:
        unpack[n](pc.unsafe_ptr(), c.unsafe_ptr(), batch)
        keep(c.unsafe_ptr())
        return c[0]
    if scope == Scope.PUBLIC:
        var result = List[Float64](length=batch * m * cols, fill=0.0)
        if kernel == Kernel.PACKED:
            var ppa = List[Float64](length=padded(batch) * n * n, fill=0.0)
            var ppb = List[Float64](length=padded(batch) * n * n, fill=0.0)
            var ppc = List[Float64](length=padded(batch) * n * n, fill=0.0)
            pack[n](a.unsafe_ptr(), ppa.unsafe_ptr(), batch)
            pack[n](b.unsafe_ptr(), ppb.unsafe_ptr(), batch)
            packed[n](ppa.unsafe_ptr(), ppb.unsafe_ptr(), ppc.unsafe_ptr(), batch)
            unpack[n](ppc.unsafe_ptr(), result.unsafe_ptr(), batch)
        elif kernel == Kernel.FIXED:
            fixed[n](a.unsafe_ptr(), b.unsafe_ptr(), result.unsafe_ptr(), batch)
        elif kernel == Kernel.ACCELERATE:
            accelerate(a.unsafe_ptr(), b.unsafe_ptr(), result.unsafe_ptr(), batch, m, k, cols)
        else:
            generic(a.unsafe_ptr(), b.unsafe_ptr(), result.unsafe_ptr(), batch, m, k, cols)
        keep(result.unsafe_ptr())
        var value = result[0] + result[len(result) - 1]
        c = result^
        return value
    if kernel == Kernel.PACKED:
        packed[n](pa.unsafe_ptr(), pb.unsafe_ptr(), pc.unsafe_ptr(), batch)
        keep(pc.unsafe_ptr())
        return pc[0] + pc[(n * n - 1) * padded(batch) + batch - 1]
    elif kernel == Kernel.FIXED:
        fixed[n](a.unsafe_ptr(), b.unsafe_ptr(), c.unsafe_ptr(), batch)
    elif kernel == Kernel.ACCELERATE:
        accelerate(a.unsafe_ptr(), b.unsafe_ptr(), c.unsafe_ptr(), batch, m, k, cols)
    else:
        generic(a.unsafe_ptr(), b.unsafe_ptr(), c.unsafe_ptr(), batch, m, k, cols)
    keep(c.unsafe_ptr())
    return c[0] + c[len(c) - 1]


def trial[n: Int, kernel: Kernel, scope: Scope](a: List[Float64], b: List[Float64], mut c: List[Float64], mut pa: List[Float64], mut pb: List[Float64], mut pc: List[Float64], expected: List[Float64], batch: Int, m: Int, k: Int, cols: Int, sample: Int, smoke: Bool) raises:
    var ops = 2 * batch * m * k * cols
    var reps = max(1, min(100_000, 8_000_000 // ops))
    if smoke:
        reps = 1
    # Warm the same path, including allocations, outside its measured sample.
    for _ in range(2):
        keep(execute[n, kernel, scope](a, b, c, pa, pb, pc, batch, m, k, cols))
    var sink = 0.0
    var start = perf_counter_ns()
    for _ in range(reps):
        sink += execute[n, kernel, scope](a, b, c, pa, pb, pc, batch, m, k, cols)
    var elapsed = perf_counter_ns() - start
    keep(sink)
    # Keep the actual final allocating result for complete validation.
    if kernel == Kernel.PACKED and scope == Scope.PREPARED:
        unpack[n](pc.unsafe_ptr(), c.unsafe_ptr(), batch)
    elif scope == Scope.PACK:
        packed[n](pa.unsafe_ptr(), pb.unsafe_ptr(), pc.unsafe_ptr(), batch)
        unpack[n](pc.unsafe_ptr(), c.unsafe_ptr(), batch)
    validate(expected, c)
    print(sample, m, k, cols, batch, kernel.label(), scope.label(), reps, elapsed, Float64(elapsed) / Float64(reps), sink, len(expected), sep=",")


def run_case[n: Int](batch: Int, m: Int, k: Int, cols: Int, sample: Int, smoke: Bool, small: Bool) raises:
    var a = data(batch * m * k, 7)
    var b = data(batch * k * cols, 11)
    var c = List[Float64](length=batch * m * cols, fill=0.0)
    var expected = reference(a, b, batch, m, k, cols)
    var pa = List[Float64](length=padded(batch) * n * n, fill=0.0)
    var pb = List[Float64](length=padded(batch) * n * n, fill=0.0)
    var pc = List[Float64](length=padded(batch) * n * n, fill=0.0)
    var kernels = List[Kernel]([Kernel.GENERIC, Kernel.ACCELERATE])
    if small:
        kernels = [Kernel.FIXED, Kernel.PACKED, Kernel.ACCELERATE]
        pack[n](a.unsafe_ptr(), pa.unsafe_ptr(), batch)
        pack[n](b.unsafe_ptr(), pb.unsafe_ptr(), batch)
        packed[n](pa.unsafe_ptr(), pb.unsafe_ptr(), pc.unsafe_ptr(), batch)
    for idx in range(len(kernels)):
        var kernel = kernels[(idx + sample) % len(kernels)]
        for ss in range(2):
            var scope = Scope((ss + sample) % 2)
            if scope == Scope.PREPARED:
                if kernel == Kernel.FIXED:
                    trial[n, Kernel.FIXED, Scope.PREPARED](a, b, c, pa, pb, pc, expected, batch, m, k, cols, sample, smoke)
                elif kernel == Kernel.PACKED:
                    trial[n, Kernel.PACKED, Scope.PREPARED](a, b, c, pa, pb, pc, expected, batch, m, k, cols, sample, smoke)
                elif kernel == Kernel.ACCELERATE:
                    trial[n, Kernel.ACCELERATE, Scope.PREPARED](a, b, c, pa, pb, pc, expected, batch, m, k, cols, sample, smoke)
                else:
                    trial[n, Kernel.GENERIC, Scope.PREPARED](a, b, c, pa, pb, pc, expected, batch, m, k, cols, sample, smoke)
            else:
                if kernel == Kernel.FIXED:
                    trial[n, Kernel.FIXED, Scope.PUBLIC](a, b, c, pa, pb, pc, expected, batch, m, k, cols, sample, smoke)
                elif kernel == Kernel.PACKED:
                    trial[n, Kernel.PACKED, Scope.PUBLIC](a, b, c, pa, pb, pc, expected, batch, m, k, cols, sample, smoke)
                elif kernel == Kernel.ACCELERATE:
                    trial[n, Kernel.ACCELERATE, Scope.PUBLIC](a, b, c, pa, pb, pc, expected, batch, m, k, cols, sample, smoke)
                else:
                    trial[n, Kernel.GENERIC, Scope.PUBLIC](a, b, c, pa, pb, pc, expected, batch, m, k, cols, sample, smoke)
    if small:
        trial[n, Kernel.PACKED, Scope.PACK](a, b, c, pa, pb, pc, expected, batch, m, k, cols, sample, smoke)
        trial[n, Kernel.PACKED, Scope.UNPACK](a, b, c, pa, pb, pc, expected, batch, m, k, cols, sample, smoke)


def main() raises:
    var args = argv()
    if len(args) != 3:
        raise Error("Expected [smoke|bench] [sample-index]")
    var smoke = args[1] == "smoke"
    var sample = Int(args[2])
    if external_call["gemm_single_thread", Int32]() != 0:
        raise Error("Accelerate single-thread setup or query failed")
    for batch in List[Int]([1, 2, 3, 4, 5, 7, 8, 9, 17]):
        guarded_check[3](batch)
        guarded_check[8](batch)
    print("sample,m,k,n,batch,kernel,scope,reps,total_ns,ns_per_call,checksum,validated_elements")
    var batches = List[Int]([1, 4, 16, 64, 256, 1024, 4096, 16384])
    if smoke:
        batches = [1, 5, 16]
    for batch in batches:
        run_case[3](batch, 3, 3, 3, sample, smoke, True)
        run_case[8](batch, 8, 8, 8, sample, smoke, True)
    if smoke:
        run_case[1](1, 3, 5, 7, sample, smoke, False)
        run_case[1](1, 33, 35, 37, sample, smoke, False)
    else:
        run_case[1](1, 128, 128, 128, sample, smoke, False)
        run_case[1](1, 512, 512, 512, sample, smoke, False)
        run_case[1](1, 1024, 1024, 1024, sample, smoke, False)
        run_case[1](1, 64, 1024, 128, sample, smoke, False)
        run_case[1](1, 512, 64, 768, sample, smoke, False)
