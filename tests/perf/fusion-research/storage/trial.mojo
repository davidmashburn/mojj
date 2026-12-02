from std.benchmark import keep
from std.math import sin
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal
from std.time import perf_counter_ns
from mojj import Expr, Noun, numpy_add, numpy_diff


comptime PUBLIC_EXPR = 0
comptime EAGER = 1
comptime PULL = 2
comptime ROLLING = 3
comptime MATERIALIZED = 4
comptime DOUBLE = "numpy_diff of (numpy_diff of (numpy_add bind 0.125))"


def produce[costly: Bool, counted: Bool](x: Float64, mut calls: Int) -> Float64:
    comptime if counted:
        calls += 1
    comptime if costly:
        return sin(x)
    return x + 0.125


def pull[
    costly: Bool, counted: Bool
](x: List[Float64], i: Int, mut calls: Int) -> Float64:
    return produce[costly, counted](x[i + 1], calls) - produce[costly, counted](
        x[i], calls
    )


def run[
    mode: Int, costly: Bool, counted: Bool
](x: Noun, mut calls: Int) raises -> Noun:
    comptime if mode == PUBLIC_EXPR:
        return Expr[DOUBLE].monad(x)
    elif mode == EAGER:
        return numpy_diff(numpy_diff(numpy_add(x, Noun(0.125))))
    else:
        var n = len(x.float_values)
        var out = List[Float64](length=max(n - 2, 0), fill=0.0)
        if n >= 3:
            comptime if mode == PULL:
                for i in range(n - 2):
                    out[i] = pull[costly, counted](
                        x.float_values, i + 1, calls
                    ) - pull[costly, counted](x.float_values, i, calls)
            elif mode == ROLLING:
                var prev = produce[costly, counted](x.float_values[1], calls)
                var delta = prev - produce[costly, counted](
                    x.float_values[0], calls
                )
                for i in range(n - 2):
                    var current = produce[costly, counted](
                        x.float_values[i + 2], calls
                    )
                    var next_delta = current - prev
                    out[i] = next_delta - delta
                    prev = current
                    delta = next_delta
            else:
                var tmp = List[Float64](length=n, fill=0.0)
                for i in range(n):
                    tmp[i] = produce[costly, counted](x.float_values[i], calls)
                for i in range(n - 2):
                    out[i] = (tmp[i + 2] - tmp[i + 1]) - (tmp[i + 1] - tmp[i])
        return Noun.from_owned_float64(out^)


def check[costly: Bool](x: Noun) raises:
    var tmp = List[Float64]()
    var ignored = 0
    for value in x.float_values:
        tmp.append(produce[costly, False](value, ignored))
    var want = numpy_diff(numpy_diff(Noun.from_owned_float64(tmp^)))
    comptime for mode in range(MATERIALIZED + 1):
        comptime if not costly or mode >= PULL:
            var calls = 0
            var got = run[mode, costly, True](x, calls)
            assert_equal(got.dims(), want.dims())
            assert_equal(got.dtype == want.dtype, True)
            for i in range(len(want.float_values)):
                assert_equal(
                    bitcast[DType.uint64](got.float_values[i]),
                    bitcast[DType.uint64](want.float_values[i]),
                )
            comptime if mode >= PULL:
                var n = x.length()
                assert_equal(
                    calls, (4 * (n - 2) if mode == PULL else n) if n >= 3 else 0
                )


def bench[mode: Int, costly: Bool](mut x: Noun, block: Int, reps: Int) raises:
    var ignored = 0
    var warm = run[mode, costly, False](x, ignored)
    keep(warm.float_values.unsafe_ptr())
    var sink = Float64(0)
    var start = perf_counter_ns()
    for rep in range(reps):
        x.float_values[0] = Float64(rep % 23)
        var out = run[mode, costly, False](x, ignored)
        keep(out.float_values.unsafe_ptr())
        sink += out.float_values[0]
    print(
        x.length(),
        costly,
        mode,
        block,
        reps,
        perf_counter_ns() - start,
        bitcast[DType.uint64](sink),
        sep=",",
    )


def main() raises:
    for n in [0, 1, 2, 3, 4, 7, 17, 32, 1024, 8192]:
        var values = List[Float64]()
        for i in range(n):
            values.append(Float64((17 * i) % 101 - 50) / 7.0)
        var x = Noun.from_owned_float64(values^)
        check[False](x)
        check[True](x)
        if len(argv()) > 1 and n >= 32:
            for block in range(9):
                for shift in range(MATERIALIZED + 1):
                    comptime for mode in range(MATERIALIZED + 1):
                        if (block + shift) % 5 == mode:
                            bench[mode, False](x, block, max(8, 100000 // n))
                            comptime if mode >= PULL:
                                bench[mode, True](x, block, max(8, 100000 // n))
    var special = Noun(
        List[Float64](
            [
                -0.0,
                0.0,
                1.0e16,
                1.0,
                -1.0e16,
                bitcast[DType.float64](UInt64(0x7FF8000000000011)),
                -1.0,
                bitcast[DType.float64](UInt64(0x7FF0000000000000)),
            ]
        )
    )
    check[False](special)
    check[True](special)
    var payloads = Noun(
        List[Float64](
            [
                bitcast[DType.float64](UInt64(0x7FF8000000000011)),
                bitcast[DType.float64](UInt64(0x7FF8000000000022)),
                bitcast[DType.float64](UInt64(0xFFF8000000000033)),
                0.0,
                -0.0,
                1.0,
                2.0,
            ]
        )
    )
    check[False](payloads)
    check[True](payloads)
