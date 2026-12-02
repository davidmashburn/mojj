"""Virtual row-broadcast addition and difference, feeding the native reducer."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal
from mojj import Noun
from mojj.numpy_arrays import _Float64Source, _source_axis_sum, numpy_add, numpy_diff, numpy_sum


struct Difference[origin: Origin[mut=False], bias_origin: Origin[mut=False]](_Float64Source):
    var values: Pointer[List[Float64], Self.origin]
    var bias: Pointer[List[Float64], Self.bias_origin]
    var width: Int
    var height: Int
    var transpose: Bool
    var inner: Int
    var block_size: Int

    def __init__(out self, ref[Self.origin] x: List[Float64], ref[Self.bias_origin] b: List[Float64], rows: Int, cols: Int, axis: Int, transpose: Bool):
        self.values = Pointer(to=x)
        self.bias = Pointer(to=b)
        self.width = cols
        self.height = rows
        self.transpose = transpose
        self.inner = cols if axis == 0 else 1
        self.block_size = (max(rows - 1, 0) * cols) if axis == 0 else max(cols - 1, 0)

    def position(self, flat: Int) -> Int:
        if self.transpose:
            return (flat % self.width) * self.height + flat // self.width
        return flat

    def at(self, index: Int) -> Float64:
        var left = index + (index // self.block_size) * self.inner
        var right = left + self.inner
        return (self.values[][self.position(right)] + self.bias[][right % self.width]) - (
            self.values[][self.position(left)] + self.bias[][left % self.width]
        )


def fused(x: Noun, b: Noun, rows: Int, cols: Int, diff_axis: Int, sum_axis: Int, transpose: Bool = False) raises -> Noun:
    var source = Difference(x.float_values, b.float_values, rows, cols, diff_axis, transpose)
    var height = max(rows - Int(diff_axis == 0), 0)
    var width = max(cols - Int(diff_axis == 1), 0)
    var extent = height if sum_axis == 0 else width
    var inner = width if sum_axis == 0 else 1
    var count = width if sum_axis == 0 else height
    var result = List[Float64](capacity=count)
    for idx in range(count):
        var start = idx if sum_axis == 0 else idx * width
        result.append(_source_axis_sum(source, start, extent, inner))
    return Noun.from_owned_float64(result^)


def sample(i: Int, special: Bool) -> Float64:
    if special:
        if i % 17 == 1:
            return bitcast[DType.float64](UInt64(0x7ff8000000000017))
        if i % 17 == 2:
            return bitcast[DType.float64](UInt64(0x7ff0000000000000))
        return -0.0
    if i % 7 == 0:
        return 1e16
    if i % 7 == 3:
        return -1e16
    return Float64((i * 19) % 23 - 11) / 8


def verify(rows: Int, cols: Int, transpose: Bool, special: Bool) raises:
    var data = List[Float64]()
    var physical = List[Float64]()
    for i in range(rows * cols):
        physical.append(sample(i, special))
    var backing = Noun.from_owned_float64(physical^)
    for row in range(rows):
        for col in range(cols):
            var i = col * rows + row if transpose else row * cols + col
            data.append(sample(i, special))
    var x = Noun.from_owned_float64(data^)
    x.set_shape(List[Int]([rows, cols]))
    var bias = List[Float64]()
    for col in range(cols):
        bias.append(-0.0 if special else Float64(col % 5 - 2) / 4)
    var b = Noun.from_owned_float64(bias^)
    for d in range(2):
        for a in range(2):
            var expected = numpy_sum(numpy_diff(numpy_add(x, b), d), a)
            var actual = fused(backing, b, rows, cols, d, a, transpose)
            assert_equal(expected.dims(), actual.dims())
            print(rows, cols, Int(transpose), Int(special), d, a, actual.length(), sep=",", end="")
            for i in range(actual.length()):
                var bits = bitcast[DType.uint64](actual.float_values[i])
                assert_equal(bits, bitcast[DType.uint64](expected.float_values[i]))
                print(",", bits, sep="", end="")
            print()


def main() raises:
    for length in List[Int]([0, 1, 2, 7, 8, 9, 127, 128, 129, 130, 257]):
        for transpose in range(2):
            verify(length, 3, Bool(transpose), False)
            verify(3, length, Bool(transpose), False)
    verify(17, 5, True, True)
    verify(2, 2, False, True)
