"""Clock-free Op.apply budget check for the timed cell grid; not linked into trial/replay."""
from std.ffi import external_call
from std.memory import bitcast
from std.testing import assert_equal
from mojj import Expr, Noun, numpy_sum, numpy_mean, scipy_special_log_expit
from mojj._mapped_numpy_sum import _mapped_numpy_sum_kernel
from mojj.scipy_special import LogExpit

def reset():
    _ = external_call["diag_reset", Int]()


def make_input(n: Int, case_code: Int) -> Noun:
    var data = List[Float64](length=n, fill=0.375)
    var a = UInt64(0x7ff8000000123456)
    var b = UInt64(0xfff0000000043210)
    if n:
        if case_code == 1:
            data[n - 1] = bitcast[DType.float64](a)
        elif case_code == 2:
            data[n - 1] = bitcast[DType.float64](b)
        elif case_code == 3 or case_code == 4:
            if case_code == 4:
                a, b = b, a
            data[n // 4] = bitcast[DType.float64](a)
            data[3 * n // 4] = bitcast[DType.float64](b)
    return Noun(data^)


@no_inline
def check[mean: Bool](n: Int, case_code: Int) raises:
    var y = make_input(n, case_code)
    reset()
    var probe = _mapped_numpy_sum_kernel[mean, LogExpit](y)
    var probe_ops = external_call["diag_ops", Int]()
    var probe_raws = external_call["diag_raws", Int]()
    reset()
    var mapped = scipy_special_log_expit(y)
    var eager: Float64
    comptime if mean:
        eager = numpy_mean(mapped).as_float()
    else:
        eager = numpy_sum(mapped).as_float()
    var eager_ops = external_call["diag_ops", Int]()
    assert_equal(eager_ops, n, "eager maps each lane once")
    reset()
    var compiled: Float64
    comptime if mean:
        compiled = Expr["numpy_mean of scipy_special_log_expit"].monad(y).as_float()
    else:
        compiled = Expr["numpy_sum of scipy_special_log_expit"].monad(y).as_float()
    var compiled_ops = external_call["diag_ops", Int]()
    var compiled_raws = external_call["diag_raws", Int]()
    assert_equal(bitcast[DType.uint64](eager), bitcast[DType.uint64](compiled), "instrumented expression bits")
    if probe:
        assert_equal(bitcast[DType.uint64](probe.value()), bitcast[DType.uint64](eager), "selected probe bits")
    print(
        "counts", n, case_code, Int(mean), Int(Bool(probe)), probe_ops, probe_raws,
        eager_ops, compiled_ops, compiled_raws, sep=",",
    )


def main() raises:
    print("tag,n,case,mean,selected,probe_ops,probe_raws,eager_ops,compiled_ops,compiled_raws")
    for n in [0, 32, 8192, 65536]:
        var cases = 1 if n == 0 else 5
        for case_code in range(cases):
            check[False](n, case_code)
            check[True](n, case_code)
