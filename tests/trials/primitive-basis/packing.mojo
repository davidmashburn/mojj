"""Compare numeric packing phrases with the public typed byte utilities.

Run: pixi run mojo run -I src tests/trials/primitive-basis/packing.mojo
"""

from std.collections import List
from std.testing import assert_equal, assert_true

import mojj as jj


comptime WEIGHTS = "128 64 32 16 8 4 2 1"
# Count positions 0, 8, 16, ... without floating-point length arithmetic.
comptime BYTE_COUNT = "plus insert of (0 bind equal) of (8 bind residue) of iota of tally"
comptime ROWS = "((append bind 8) of (" + BYTE_COUNT + ")) reshape ((append bind 0 0 0 0 0 0 0) of (0 bind unequal))"
comptime PACKBITS = "((plus insert of (times bind " + WEIGHTS + ")) rank 1) of (" + ROWS + ")"
comptime UNPACKBITS = "ravel of (2 bind residue) of floor of ((divide table) bind " + WEIGHTS + ")"


def widen(data: List[UInt8]) -> List[Int]:
    # Noun has no UInt8 storage. This adapter changes only the element type.
    var result = List[Int]()
    for byte in data:
        result.append(Int(byte))
    return result^


def narrow(result: jj.Noun) raises -> List[UInt8]:
    assert_equal(result.rank, 1)
    assert_true(result.is_int())
    var data = List[UInt8]()
    for value in result.int_values:
        assert_true(0 <= value and value <= 255)
        data.append(UInt8(value))
    return data^


def derived_packbits(bits: List[Int]) raises -> List[UInt8]:
    return narrow(jj.Expr[PACKBITS].monad(jj.Noun(bits.copy())))


def derived_unpackbits(data: List[UInt8]) raises -> List[UInt8]:
    return narrow(jj.Expr[UNPACKBITS].monad(jj.Noun(widen(data))))


def check_pack(bits: List[Int]) raises:
    var original = bits.copy()
    var packed = derived_packbits(bits)
    assert_equal(packed, jj.packbits(bits))
    assert_equal(len(packed), (len(bits) + 7) // 8)
    # The round trip retains normalized input bits and every padding zero.
    var expanded = derived_unpackbits(packed)
    assert_equal(len(expanded), len(packed) * 8)
    for i in range(len(expanded)):
        var expected = False
        if i < len(bits):
            expected = bits[i] != 0
        assert_equal(expanded[i], UInt8(1 if expected else 0))
    assert_equal(bits, original)


def check_unpack(data: List[UInt8]) raises:
    var original = data.copy()
    var expanded = derived_unpackbits(data)
    assert_equal(expanded, jj.unpackbits(data))
    assert_equal(len(expanded), len(data) * 8)
    assert_equal(jj.packbits(widen(expanded)), data)
    assert_equal(data, original)


def main() raises:
    var pack_checks = 0
    var nonzero: List[Int] = [Int.MIN, -1, 1, 2, Int.MAX]
    # Every normalized pattern through ten bits, with varied nonzero Int atoms.
    for length in range(11):
        for pattern in range(1 << length):
            var bits = List[Int]()
            for i in range(length):
                bits.append(nonzero[(i + length) % len(nonzero)] if (pattern >> i) & 1 else 0)
            check_pack(bits)
            pack_checks += 1
    for atom in [Int.MIN, -9007199254740993, -1, 0, 1, 2, 9007199254740993, Int.MAX]:
        check_pack(List[Int]([atom]))
        pack_checks += 1
    for length in [15, 16, 17, 31, 32, 33, 63, 64, 65]:
        var bits = List[Int]()
        for i in range(length):
            bits.append(0 if i % 3 == 0 else nonzero[i % len(nonzero)])
        check_pack(bits)
        pack_checks += 1
    # Explicit MSB order and trailing partial byte, beyond the round-trip check.
    var witness: List[Int] = [-1, 0, 2, 1, 0, 0, 0, 1, 5]
    check_pack(witness)
    pack_checks += 1
    var expected: List[UInt8] = [177, 128]
    assert_equal(derived_packbits(witness), expected)
    assert_equal(pack_checks, 2065)

    var all_bytes = List[UInt8]()
    check_unpack(List[UInt8]())
    for byte in range(256):
        check_unpack(List[UInt8]([UInt8(byte)]))
        all_bytes.append(UInt8(byte))
    check_unpack(all_bytes)
    var mixed: List[UInt8] = [255, 0, 128, 1, 170, 85, 255, 0, 1]
    check_unpack(mixed)
    print(pack_checks, "pack inputs and 259 byte vectors match typed APIs")
