"""Direct compiled control: the same phrase, with native-owned inputs/results."""
import mojj as jj
from phrase import billable_rows
from std.benchmark import keep
from std.sys import argv
from std.testing import assert_equal, assert_raises
from std.time import perf_counter_ns


def numbers(text: StringSlice) raises -> List[Float64]:
    var result = List[Float64]()
    for token in text.split():
        result.append(Float64(Int(token)))
    return result^


def main() raises:
    var args = argv()
    if args[1] == "check":
        var mask = jj.Noun.from_owned_float64(numbers(args[4]))
        var sales = jj.Noun.from_owned_float64(numbers(args[5]))
        sales.set_shape([Int(args[2]), Int(args[3])])
        var result = billable_rows(mask, sales)
        print(result.dims())
        print(result.float_values)
        # The direct result owns its storage; mutating it cannot alter inputs.
        if result.length():
            var first = sales.float_values[0]
            result.float_values[0] = -999.0
            assert_equal(sales.float_values[0], first)
        return
    if args[1] == "recover":
        var sales = jj.Noun.from_owned_float64(List[Float64]([11.0, 22.0, 33.0, 44.0]))
        sales.set_shape([2, 2])
        with assert_raises(contains="lengths disagree"):
            _ = billable_rows(jj.Noun(List[Float64]([1.0])), sales)
        with assert_raises(contains="only zero or one"):
            _ = billable_rows(jj.Noun(List[Float64]([1.0, 2.0])), sales)
        var recovered = billable_rows(jj.Noun(List[Float64]([0.0, 1.0])), sales)
        assert_equal(recovered.dims(), List[Int]([1, 2]))
        assert_equal(recovered.float_values, List[Float64]([33.0, 44.0]))
        print("direct recovery passed")
        return
    var rows = Int(args[2])
    var cols = Int(args[3])
    var reps = Int(args[4])
    var copies = Int(args[5]) != 0
    var bits = List[Float64]()
    var data = List[Float64]()
    for row in range(rows):
        bits.append(Float64(Int(row % 3 != 1)))
        for col in range(cols):
            data.append(Float64(row * cols + col + 1))
    var mask = jj.Noun.from_owned_float64(bits^)
    var sales = jj.Noun.from_owned_float64(data^)
    sales.set_shape([rows, cols])
    _ = billable_rows(mask, sales)
    var checksum = Float64(0)
    var started = perf_counter_ns()
    for iteration in range(reps):
        # Same changing input and rotating result element as the Python driver.
        sales.float_values[0] = Float64(iteration % 7 + 1)
        keep(sales.float_values.unsafe_ptr())
        var result: jj.Noun
        if copies:
            var mask_copy = mask.copy()
            var sales_copy = sales.copy()
            result = billable_rows(mask_copy, sales_copy)
        else:
            result = billable_rows(mask, sales)
        keep(result.float_values.unsafe_ptr())
        checksum += result.float_values[iteration % result.length()]
    var elapsed = perf_counter_ns() - started
    print(elapsed, checksum)
