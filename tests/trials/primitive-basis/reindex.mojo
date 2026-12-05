"""Check every small flat index map through Mojj's public array verbs."""
from std.collections import List
from std.testing import assert_equal
from std.memory import bitcast
from mojj import Noun, numpy_take
from mojj.arrays import Gather, RavelAppend
from mojj.nouns import NounDType, shape_size
from mojj._atomic import _empty


@fieldwise_init
struct DenseValue:
    var dtype: NounDType
    var dims: List[Int]
    var words: List[UInt64]


def unpack(source: Noun) raises -> DenseValue:
    var words = List[UInt64]()
    for i in range(source.length()):
        var atom = source.at(i)
        if atom.is_float64():
            words.append(bitcast[DType.uint64](atom.as_float()))
        elif atom.is_int():
            words.append(bitcast[DType.uint64](Int64(atom.as_int())))
        else:
            words.append(UInt64(Int(atom.as_bool())))
    return DenseValue(source.dtype, source.dims(), words^)


def pack(value: DenseValue) raises -> Noun:
    if value.dtype != NounDType.INT and value.dtype != NounDType.BOOL and value.dtype != NounDType.FLOAT64:
        raise Error("unknown dense dtype")
    var result = _empty(value.dtype)
    for word in value.words:
        if value.dtype == NounDType.FLOAT64:
            result.float_values.append(bitcast[DType.float64](word))
        elif value.dtype == NounDType.INT:
            result.int_values.append(Int(bitcast[DType.int64](word)))
        elif value.dtype == NounDType.BOOL and word <= 1:
            result.bool_values.append(word != 0)
        else:
            raise Error("invalid dense value")
    return result.with_shape(value.dims)


def round_trip(source: Noun) raises:
    var result = pack(unpack(source))
    assert_equal(result.same_shape(source), True)
    assert_equal(result.dtype.tag, source.dtype.tag)
    for i in range(source.length()):
        var actual = result.at(i)
        var expected = source.at(i)
        if source.is_float64():
            assert_equal(bitcast[DType.uint64](actual.as_float()), bitcast[DType.uint64](expected.as_float()))
        elif source.is_int():
            assert_equal(actual.as_int(), expected.as_int())
        else:
            assert_equal(actual.as_bool(), expected.as_bool())


def check(source: Noun, target: List[Int]) raises -> Int:
    var flat = RavelAppend.monad(source)
    var width = shape_size(target)
    var count = 1
    for _ in range(width):
        count *= source.length()
    for code in range(count):
        var indices = List[Int]()
        var rest = code
        for _ in range(width):
            indices.append(rest % source.length())
            rest //= source.length()
        var control = Noun(indices.copy()).with_shape(target)
        var result = Gather.dyad(control, flat)
        var direct = numpy_take(source, control)
        assert_equal(direct.dtype.tag, result.dtype.tag)
        assert_equal(direct.same_shape(result), True)
        assert_equal(unpack(direct).words, unpack(result).words)
        assert_equal(result.dtype.tag, source.dtype.tag)
        assert_equal(result.same_shape(control), True)
        for i in range(width):
            var expected = source.at(indices[i])
            var actual = result.at(i)
            if source.is_bool():
                assert_equal(actual.as_bool(), expected.as_bool())
            elif source.is_int():
                assert_equal(actual.as_int(), expected.as_int())
            else:
                assert_equal(actual.as_float(), expected.as_float())
    return count


def main() raises:
    var shapes = List[List[Int]]()
    shapes.append(List[Int]())
    for a in range(3):
        shapes.append([a])
        for b in range(3):
            shapes.append([a, b])
    var checks = 0
    for dims in shapes:
        var ints = List[Int]()
        var floats = List[Float64]()
        var bits = List[Bool]()
        for i in range(shape_size(dims)):
            ints.append(i + 11)
            floats.append(-Float64(i) - 0.5)
            bits.append(i % 2 == 1)
        round_trip(Noun(ints.copy()).with_shape(dims))
        round_trip(Noun(floats.copy()).with_shape(dims))
        round_trip(Noun(bits.copy()).with_shape(dims))
        for target in shapes:
            checks += check(Noun(ints.copy()).with_shape(dims), target)
            checks += check(Noun(floats.copy()).with_shape(dims), target)
            checks += check(Noun(bits.copy()).with_shape(dims), target)
    var special: List[Float64] = [-0.0, bitcast[DType.float64](UInt64(0x7ff8000000000001))]
    round_trip(Noun(special))
    print("Verified source, index map and dtype combinations:", checks)
