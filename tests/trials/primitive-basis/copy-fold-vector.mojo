"""Bit-exact controls for the Mojj record and right-fold stages."""

from std.collections import List
from std.math import inf, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun
from mojj._verb_base import Verb, WHOLE_NOUN_RANK
from mojj.arrays import Copy, Drop, Gather, Head, Laminate, RavelAppend, ShapeReshape, Stitch
from mojj.verbs import Insert

from copy_fold_vector_phrase import BIT_ROWS, DECODE, FOLD_RUNS, HOST_WITNESS, RECORDS, SUFFIX_ATOMS

comptime COUNT_BITS = 63


def bit_rows(controls: Noun) raises -> Noun:
    comptime if not HOST_WITNESS:
        return Expr[BIT_ROWS].monad(controls)
    else:
        var seed = Noun(List[Bool]()).with_shape([0, 0])
        var counts = ShapeReshape.dyad(controls, seed).dims()
        _ = counts.pop()
        var data = List[Bool]()
        for count in counts:
            for bit in range(COUNT_BITS):
                var mask = 1 << bit
                # The highest bit has no representable positive next modulus.
                var remainder = count if bit == COUNT_BITS - 1 else count % (mask * 2)
                data.append(remainder >= mask)
        return Noun(data^).with_shape([len(counts), COUNT_BITS])


def decode(row: Noun) raises -> Int:
    comptime if not HOST_WITNESS:
        return Expr[DECODE].monad(row).as_int()
    else:
        var count = 0
        for bit in range(COUNT_BITS):
            if row.at(bit).as_float() != 0:
                count += 1 << bit
        return count


def encode(controls: Noun, source: Noun) raises -> Noun:
    comptime if HOST_WITNESS:
        return Stitch.dyad(bit_rows(controls), source)
    else:
        return Expr[RECORDS].dyad(controls, source)


def witness_suffix(state: Noun) raises -> Noun:
    var count = state.axis_length(1) if state.rank == 2 else 0
    return Head.dyad(Noun(count), RavelAppend.monad(state))


struct WitnessStep(Verb):
    """Use the same production structural verbs with host count arithmetic."""

    @staticmethod
    def dyad(record: Noun, state: Noun) raises -> Noun:
        var payload = Drop.dyad(Noun(COUNT_BITS), record)
        var run = ShapeReshape.dyad(Noun(decode(record)), payload)
        return Laminate.monad(RavelAppend.dyad(run, witness_suffix(state)))

    @staticmethod
    def describe() -> String:
        return "copy-fold-witness-step"

    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("copy-fold witness step requires two operands")

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK


def same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    assert_equal(actual.bool_values, expected.bool_values)
    assert_equal(actual.int_values, expected.int_values)
    for index in range(len(expected.float_values)):
        assert_equal(
            bitcast[DType.uint64](actual.float_values[index]),
            bitcast[DType.uint64](expected.float_values[index]),
        )


def folded(controls: Noun, source: Noun) raises -> Noun:
    var encoded = encode(controls, source)
    comptime if HOST_WITNESS:
        var padded = Head.dyad(Noun(encoded.axis_length(0) + 1), encoded)
        return witness_suffix(Insert[WitnessStep].monad(padded))
    else:
        return Expr[SUFFIX_ATOMS].monad(Expr[FOLD_RUNS].monad(encoded))


def check(controls: Noun, source: Noun) raises:
    same(folded(controls, source), Copy.dyad(controls, source))


def bool_vectors() raises -> Int:
    var tested = 0
    var count_patterns = 1
    for length in range(5):
        for pattern in range(1 << length):
            var source_atoms = List[Bool]()
            for index in range(length):
                source_atoms.append(Bool((pattern >> index) & 1))
            var source = Noun(source_atoms^)
            for counts in range(count_patterns):
                var controls = List[Int]()
                var digits = counts
                for _ in range(length):
                    controls.append(digits % 3)
                    digits //= 3
                check(Noun(controls^), source)
                tested += 1
        count_patterns *= 3
    return tested


def exact_payloads() raises -> Int:
    var tested = 0
    var signed = Noun(List[Int]([Int.MIN, 9007199254740993, 0, Int.MAX]))
    check(Noun(List[Int]([2, 3, 0, 1])), signed)
    check(Noun(List[Bool]([True, True, False, True])), signed)
    check(Noun(List[Float64]([0.0, 2.000000000000001, -0.0, 1.0])), signed)
    tested += 3
    var atoms: List[UInt64] = [
        0x8000000000000000, 0x0000000000000000, 0x7FF8000000001234,
        0xFFF0000000000001, 0x7FF0000000000000, 0xFFF0000000000000,
        0x0000000000000001, 0xFFF8000000005678, 0x7FF0000000000001,
        0x0010000000000000, 0x8010000000000000, 0x7FEFFFFFFFFFFFFF,
    ]
    var values = List[Float64]()
    var counts = List[Int]()
    var random = UInt64(648849050321945060)
    for _ in range(128):
        random ^= random << 13
        random ^= random >> 7
        random ^= random << 17
        atoms.append(random)
    for index in range(len(atoms)):
        values.append(bitcast[DType.float64](atoms[index]))
        counts.append(index % 3 + 1)
    check(Noun(counts^), Noun(values^))
    tested += 1
    for index in range(len(atoms)):
        var scalar = Noun(bitcast[DType.float64](atoms[index]))
        check(Noun(List[Int]([2, 0, 3])), scalar)
        tested += 1
    check(Noun(List[Int]()), Noun(List[Int]()))
    check(Noun(List[Bool]()), Noun(List[Float64]()))
    check(Noun(List[Float64]()), Noun(bitcast[DType.float64](atoms[3])))
    check(Noun(List[Int]([0, 0, 0, 0])), signed)
    return tested + 4


def failures() raises:
    for controls in [
        Noun(List[Int]([-1])),
        Noun(List[Float64]([0.5])),
        Noun(List[Float64]([inf[DType.float64]()])),
        Noun(List[Float64]([nan[DType.float64]()])),
        Noun(List[Float64]([Float64(Int.MAX)])),
        Noun(List[Int]()),
        Noun(List[Bool]([True, False])),
    ]:
        var source = Noun(List[Bool]([True]))
        with assert_raises():
            _ = Copy.dyad(controls, source)
        with assert_raises():
            _ = folded(controls, source)


def exact_header_limits() raises -> Int:
    # Decode the extremes without trying to allocate a copy of that length.
    var counts = List[Int]([0, 1, Int.MAX, 9007199254740993, 1 << 62])
    for bit in range(COUNT_BITS):
        counts.append((1 << bit) - 1)
        counts.append(1 << bit)
    var float_atom = bitcast[DType.float64](UInt64(0xFFF0000000000123))
    var control = Noun(counts.copy())
    var headers = bit_rows(control)
    assert_true(headers.is_bool())
    assert_equal(headers.dims(), List[Int]([len(counts), COUNT_BITS]))
    for source in [Noun(True), Noun(Int.MAX), Noun(float_atom)]:
        var records = encode(control, source)
        assert_true(records.dtype == source.dtype)
        assert_equal(records.dims(), List[Int]([len(counts), COUNT_BITS + 1]))
        for index in range(len(counts)):
            var row = Gather.dyad(Noun(index), records)
            assert_equal(decode(row), counts[index])
            same(row.at(COUNT_BITS), source)
    return 3 * len(counts)


def single_slot_collision() raises:
    # A one-slot stitch promotes both controls and payload to Float64.
    var low = Noun(List[Int]([9007199254740992]))
    var high = Noun(List[Int]([9007199254740993]))
    var source = Noun(List[Float64]([-0.0]))
    same(Stitch.dyad(low, source), Stitch.dyad(high, source))
    # A one-slot stitch also erases Bool vs. Int64 source dtype here.
    var controls = Noun(List[Int]([2]))
    var bool_source = Noun(List[Bool]([True]))
    var int_source = Noun(List[Int]([1]))
    same(Stitch.dyad(controls, bool_source), Stitch.dyad(controls, int_source))
    assert_true(Copy.dyad(controls, bool_source).is_bool())
    assert_true(Copy.dyad(controls, int_source).is_int())


def main() raises:
    var successes = bool_vectors() + exact_payloads()
    failures()
    var headers = exact_header_limits()
    single_slot_collision()
    print(successes, "exact copies;", headers, "bit-exact header controls; 7 matching rejections; 2 one-slot collisions")
