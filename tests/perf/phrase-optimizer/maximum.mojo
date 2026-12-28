"""Time negated minimum versus its maximum recipe on dense Float64 inputs."""

from std.benchmark import keep
from std.collections import List
from std.time import perf_counter_ns

from mojj import Expr, Noun
from test_reference_expr import same


comptime MAXIMUM = "numpy.negative of ((numpy.negative of left) numpy.minimum (numpy.negative of right))"


@no_inline
def invoke[optimize: Bool](left: Noun, right: Noun) raises -> Noun:
    return Expr[MAXIMUM, optimize=optimize].dyad(left, right)


def vary(mut left: Noun, mut right: Noun, i: Int):
    left.float_values[0] = Float64(i % 17 - 8) / 11.0
    right.float_values[0] = Float64(8 - i % 17) / 13.0


def sample[optimize: Bool](mut left: Noun, mut right: Noun, reps: Int) raises -> Float64:
    var start = perf_counter_ns()
    for i in range(reps):
        vary(left, right, i)
        keep(left.float_values.unsafe_ptr())
        keep(right.float_values.unsafe_ptr())
        var result = invoke[optimize](left, right)
        keep(result.float_values.unsafe_ptr())
        keep(result.float_values[0])
    return Float64(perf_counter_ns() - start) / Float64(reps)


def run[broadcast: Bool](side: Int) raises:
    var n = side * side
    var input_length = side if broadcast else n
    var left_values = List[Float64](capacity=input_length)
    var right_values = List[Float64](capacity=input_length)
    for i in range(input_length):
        left_values.append(Float64(i % 53 - 26) / 11.0)
        right_values.append(Float64((i * 17) % 59 - 29) / 13.0)
    var left = Noun.from_owned_float64(left_values^)
    var right = Noun.from_owned_float64(right_values^)
    comptime if broadcast:
        left = left.with_shape([side, 1])
        right = right.with_shape([1, side])
    else:
        left = left.with_shape([side, side])
        right = right.with_shape([side, side])
    # The 17 mutations cover every input used by either timed path.
    for i in range(17):
        vary(left, right, i)
        var expected = invoke[False](left, right)
        same(invoke[True](left, right), expected)
        same(Expr["numpy.maximum", optimize=False].dyad(left, right), expected)
    var reps = max(16, 262144 // n)
    for block in range(10):
        var written: Float64
        var compiled: Float64
        if block % 2 == 0:
            written = sample[False](left, right, reps)
            compiled = sample[True](left, right, reps)
        else:
            compiled = sample[True](left, right, reps)
            written = sample[False](left, right, reps)
        print("broadcast" if broadcast else "same_shape", side, side, block, reps,
              written, compiled, sep=",")


def main() raises:
    print("case,rows,cols,block,reps,written_ns,compiled_ns")
    for side in [4, 32, 256]:
        run[False](side)
        run[True](side)
