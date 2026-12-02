from std.benchmark import keep
from std.math import sin
from std.memory import bitcast
from std.sys import argv
from std.time import perf_counter_ns
from std.testing import assert_equal
from mojj import Expr, Noun


@always_inline
def producer[expensive: Bool](x: Float64) -> Float64:
    comptime if expensive:
        return sin(x)
    else:
        return x * x


# Zero means inline. A positive tile stores its producer values (including
# the halo); setting the tile to the output length materializes the producer.
def schedule[expensive: Bool](
    x: List[Float64], weights: List[Float64], tile: Int,
) -> List[Float64]:
    var k = len(weights)
    var count = len(x) - k + 1  # trial requires 1 <= k <= n
    var result = List[Float64](capacity=count)
    var step = tile if tile > 0 else count
    var scratch = List[Float64](capacity=min(tile, count) + k - 1 if tile else 0)
    for start in range(0, count, step):
        var stop = min(start + step, count)
        if tile:
            scratch.clear()
            for j in range(start, stop + k - 1):
                scratch.append(producer[expensive](x[j]))
        for i in range(start, stop):
            # Mojj inserts plus from the right, seeded by the last product.
            var total = Float64(0)
            for j in range(k - 1, -1, -1):
                var a = scratch[i - start + j] if tile else producer[expensive](x[i + j])
                var term = a * weights[k - 1 - j]
                total = term if j == k - 1 else term + total
            result.append(total)
    return result^


def oracle[expensive: Bool](x: List[Float64], w: List[Float64]) raises:
    var transformed = List[Float64](capacity=len(x))
    for value in x:
        transformed.append(producer[expensive](value))
    var want = Expr["((# @ [) ]\\ ]) (+/ . *) (|. @ [)"].dyad(
        Noun(w), Noun.from_owned_float64(transformed^)
    )
    for tile in [0, 64, len(x)]:
        var got = schedule[expensive](x, w, tile)
        assert_equal(len(got), want.length())
        for i in range(len(got)):
            assert_equal(bitcast[DType.uint64](got[i]), bitcast[DType.uint64](want.float_values[i]))


def run[expensive: Bool](n: Int, k: Int, tile: Int, reps: Int, verify: Bool) raises:
    var x = List[Float64](capacity=n)
    var w = List[Float64](capacity=k)
    for i in range(n):
        x.append(Float64((i * 17) % 67 - 33) / 7.0)
    for j in range(k):
        w.append(Float64((j * 7) % 23 - 11) / 11.0)
    if verify:
        oracle[expensive](x, w)
        return
    var out = schedule[expensive](x, w, tile)
    keep(out.unsafe_ptr())
    var checksum = Float64(0)
    var start = perf_counter_ns()
    for i in range(reps):
        x[0] = Float64(i % 11) / 9.0
        out = schedule[expensive](x, w, tile)
        keep(out.unsafe_ptr())
        checksum += out[0]
    print(perf_counter_ns() - start, bitcast[DType.uint64](checksum), sep=",")


def main() raises:
    var args = argv()
    var n = Int(args[2])
    var k = Int(args[3])
    var tile = Int(args[4])
    var reps = Int(args[5])
    if k < 1 or n < k or tile < 0 or reps < 1:
        raise Error("invalid window or measurement dimensions")
    if args[1] == "sin":
        run[True](n, k, tile, reps, args[6] == "check")
    elif args[1] == "square":
        run[False](n, k, tile, reps, args[6] == "check")
    else:
        raise Error("unknown producer")
