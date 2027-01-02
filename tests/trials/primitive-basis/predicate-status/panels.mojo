"""Preserve row boundaries, panel rounding, NaN bits and sticky status."""

from std.collections import List
from std.ffi import external_call
from std.memory import bitcast

import mojj as jj
from reduction_probe import (
    CLEAR_STATUS, PRESET_STATUS, GREATEST_FINITE_BITS, INFINITY_BITS,
    SIGN_BIT, compare, special_atoms,
)


comptime AREA = "(numpy.sum of (halve of (behead plus curtail))) rank 1"
comptime NAME = "numpy.trapezoid"


def observe(y: jj.Noun) raises:
    var finite = True
    for x in y.float_values:
        if (bitcast[DType.uint64](x) & ~SIGN_BIT) >= INFINITY_BITS:
            finite = False
    for raised in [CLEAR_STATUS, PRESET_STATUS]:
        compare[NAME, True, NAME, False](y, raised)
        if finite:
            compare[NAME, True, AREA, False](y, raised)
            compare[NAME, True, AREA, True](y, raised)
        else:
            # The raw phrase has its own NaN payload and signaling behavior.
            compare[AREA, False, AREA, True](y, raised)


def main() raises:
    var atoms = special_atoms()
    for left in atoms:
        observe(jj.Noun(List[Float64]([left])))
        for right in atoms:
            observe(jj.Noun(List[Float64]([left, right])))
            observe(jj.Noun(List[Float64]([left, right, right, left])).with_shape([2, 2]))
    observe(jj.Noun(atoms.copy()))
    observe(jj.Noun(atoms.copy()).with_shape([2, 1, len(atoms) // 2]))
    observe(jj.Noun(atoms.copy()).with_shape([len(atoms), 1]))
    var hi = bitcast[DType.float64](GREATEST_FINITE_BITS)
    observe(jj.Noun(List[Float64]([hi, hi, -hi, -hi])))
    for width in [0, 1, 2, 8, 9, 128, 129, 130]:
        var values = List[Float64]()
        for i in range(2 * width):
            values.append(atoms[i % 12])
        observe(jj.Noun(values.copy()).with_shape([2, width]))
        observe(jj.Noun(values^))
    _ = external_call["prepare_flags", Int32](CLEAR_STATUS)
    print("Trapezoid preserved Float64 bits, dimensions, and floating-point status.")
