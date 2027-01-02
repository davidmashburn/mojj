"""Check whole means and two-pass variance at pairwise split boundaries."""

from std.collections import List
from std.ffi import external_call
from std.memory import bitcast

import mojj as jj
from reduction_probe import (
    CLEAR_STATUS, PRESET_STATUS, GREATEST_FINITE_BITS, INFINITY_BITS,
    SIGN_BIT, compare, special_atoms,
)


comptime MEAN = "numpy.sum divide (tally of ravel)"
comptime VARIANCE = "numpy.mean of square of (right minus numpy.mean)"


def check[word: StringLiteral, phrase: StringLiteral](y: jj.Noun, admitted: Bool) raises:
    for raised in [CLEAR_STATUS, PRESET_STATUS]:
        compare[word, True, word, False](y, raised)
        if admitted:
            compare[word, True, phrase, False](y, raised)
            compare[word, True, phrase, True](y, raised)
        else:
            compare[phrase, False, phrase, True](y, raised)


def observe(y: jj.Noun) raises:
    var admitted = y.length() > 0
    if y.is_scalar():
        admitted = (bitcast[DType.uint64](y.float_value) & ~SIGN_BIT) < INFINITY_BITS
    for x in y.float_values:
        if (bitcast[DType.uint64](x) & ~SIGN_BIT) >= INFINITY_BITS:
            admitted = False
    check["numpy.mean", MEAN](y, y.length() > 0)
    check["numpy.var", VARIANCE](y, admitted)
    for raised in [CLEAR_STATUS, PRESET_STATUS]:
        compare["numpy.std", True, "numpy.std", False](y, raised)


def main() raises:
    var atoms = special_atoms()
    for left in atoms:
        observe(jj.Noun(left))
        observe(jj.Noun(List[Float64]([left])))
        for right in atoms:
            observe(jj.Noun(List[Float64]([left, right])))
            observe(jj.Noun(List[Float64]([left, right, right, left])).with_shape([2, 2]))
    observe(jj.Noun(atoms.copy()))
    observe(jj.Noun(atoms.copy()).with_shape([2, 1, len(atoms) // 2]))
    observe(jj.Noun(List[Float64]([1.])).with_shape(List[Int](length=65, fill=1)))
    var hi = bitcast[DType.float64](GREATEST_FINITE_BITS)
    # The first pass can overflow in both directions on finite inputs.
    observe(jj.Noun(List[Float64]([hi, hi, -hi, -hi, 1., 1., 1., 1.])))
    observe(jj.Noun(List[Float64]([1e16, 1., -1e16, 1., 1., 1., 1., 1.])))
    for width in [0, 1, 2, 7, 8, 9, 127, 128, 129, 130, 257]:
        var values = List[Float64]()
        for i in range(width):
            values.append(Float64(i % 11 - 5) / 7.0)
        observe(jj.Noun(values.copy()).with_shape([1, width, 1]))
        observe(jj.Noun(values^))
    # Distinct NaNs in different lanes and halves test which payload survives.
    for width in [7, 8, 9, 127, 128, 129, 257]:
        for offset in range(len(atoms)):
            var mixed = List[Float64]()
            for i in range(width):
                mixed.append(atoms[(i + offset) % len(atoms)])
            check["numpy.mean", MEAN](jj.Noun(mixed^), True)
    _ = external_call["prepare_flags", Int32](CLEAR_STATUS)
    print("Whole means, variance and standard deviation preserved bits and status.")
