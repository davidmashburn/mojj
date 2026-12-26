"""Emit source and native results as dtype, dimensions and unsigned atom bits."""

from std.collections import List
from std.memory import bitcast
from mojj import Noun, numpy_transpose
from mojj.arrays import RavelAppend, ShapeReshape
from mojj.predicates import GreaterEqual
from mojj.verbs import Tally
from mojj.nouns import shape_size


def emit(y: Noun) raises:
    var bits = List[UInt64]()
    for i in range(y.length()):
        var atom = y.at(i)
        if y.is_int():
            bits.append(bitcast[DType.uint64](Int64(atom.as_int())))
        elif y.is_float64():
            bits.append(bitcast[DType.uint64](atom.as_float()))
        else:
            bits.append(UInt64(Int(atom.as_bool())))
    print(y.dtype.describe(), y.dims(), bits, sep="|")


def check(y: Noun) raises:
    emit(y)
    emit(ShapeReshape.monad(y))
    emit(Tally.monad(y))
    emit(RavelAppend.monad(y))
    emit(numpy_transpose(y))


def fixtures(dims: List[Int]) raises:
    var ints = List[Int]()
    var floats = List[Float64]()
    var bools = List[Bool]()
    for i in range(shape_size(dims)):
        ints.append(-1 - i)
        var payload = UInt64(0x7ff8000000000000) + UInt64(i)
        floats.append(-0.0 if i == 0 else bitcast[DType.float64](payload))
        bools.append(i % 3 == 0)
    check(Noun(ints^).with_shape(dims))
    check(Noun(floats^).with_shape(dims))
    check(Noun(bools^).with_shape(dims))


def increment(y: Noun) raises:
    emit(y)
    try:
        emit(GreaterEqual.monad(y))
    except e:
        if "Int overflow in increment" not in String(e):
            raise Error(String(e))
        print("overflow")


def main() raises:
    fixtures(List[Int]())
    for a in range(3):
        fixtures([a])
        for b in range(3):
            fixtures([a, b])
            for c in range(3):
                fixtures([a, b, c])
    fixtures([2, 3])
    fixtures([2, 1, 3, 2])
    fixtures([1, 2, 0, 3, 1])
    print("increment")
    var value = 0
    for i in range(64):
        increment(Noun(value))
        if i < 63:
            value = 2 * value + 1
    var signed = List[Int]([Int.MIN, -2, -1, 0, 1, Int.MAX - 1])
    increment(Noun(signed^).with_shape([2, 3]))
    increment(Noun(List[Int]([0, Int.MAX, -1])))
    increment(Noun(List[Int]()).with_shape([2, 0]))
