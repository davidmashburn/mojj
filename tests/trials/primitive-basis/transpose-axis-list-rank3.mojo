"""Replay the staged Mojj candidate against the separate typed transpose oracle.

Run from the repository root:
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/transpose-axis-list-rank3.mojo
"""
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj import Noun, numpy_transpose
from mojj._session import Session, evaluate
from mojj.nouns import shape_size


def _candidate(source: Noun, axes: List[Int]) raises -> Noun:
    # Host code wires nouns only. Every computed noun comes from the exact
    # corresponding sentence in the .mojj file; no host-built map or strides.
    var env = Session()
    env.assign("source", source.copy())
    env.assign("axes", Noun(axes.copy()))
    env.assign("sourceShape", evaluate["shape source"](env))
    env.assign("sourceDepth", evaluate["tail sourceShape"](env))
    env.assign("sourceLead", evaluate["(head behead sourceShape) times sourceDepth"](env))
    env.assign("partialStrides", evaluate["sourceLead append sourceDepth"](env))
    env.assign("sourceStrides", evaluate["partialStrides append 1"](env))
    env.assign("outShape", evaluate["axes gather sourceShape"](env))
    env.assign("outStrides", evaluate["axes gather sourceStrides"](env))
    env.assign("rowOffsets", evaluate["(iota head outShape) times head outStrides"](env))
    env.assign("columnOffsets", evaluate["(iota head behead outShape) times head behead outStrides"](env))
    env.assign("depthOffsets", evaluate["(iota tail outShape) times tail outStrides"](env))
    env.assign("planeIndices", evaluate["rowOffsets (plus table) columnOffsets"](env))
    env.assign("sourceIndices", evaluate["(ravel planeIndices) (plus table) depthOffsets"](env))
    env.assign("derived", evaluate["outShape reshape (ravel sourceIndices) gather ravel source"](env))
    # Int64 control construction is part of the candidate, including on empties.
    assert_true(env.lookup("sourceStrides").is_int())
    assert_true(env.lookup("sourceIndices").is_int())
    assert_equal(len(env.names), 15)  # 2 inputs + 12 intermediate nouns + result.
    return env.lookup("derived")


def _assert_same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    if expected.is_int():
        assert_equal(actual.int_values, expected.int_values)
    elif expected.is_bool():
        assert_equal(actual.bool_values, expected.bool_values)
    else:
        for i in range(expected.length()):
            assert_equal(
                bitcast[DType.uint64](actual.float_values[i]),
                bitcast[DType.uint64](expected.float_values[i]),
            )


def _check(source: Noun) raises -> Int:
    var checks = 0
    # Enumerate the six controls, never six implementations of the candidate.
    for a in range(3):
        for b in range(3):
            for c in range(3):
                if a == b or a == c or b == c:
                    continue
                var axes = List[Int]([a, b, c])
                var actual = _candidate(source, axes)
                # Oracle-only native operation. This is never a candidate input.
                var expected = numpy_transpose(source, axes)
                assert_true(actual.dtype == source.dtype)
                assert_equal(actual.length(), shape_size(source.dims()))
                _assert_same(actual, expected)
                if source.is_float64():
                    # These fixtures have unique atom bits. Check preservation
                    # against the input too, independently of oracle copying.
                    for i in range(source.length()):
                        var bits = bitcast[DType.uint64](source.float_values[i])
                        var occurrences = 0
                        for j in range(actual.length()):
                            if bitcast[DType.uint64](actual.float_values[j]) == bits:
                                occurrences += 1
                        assert_equal(occurrences, 1)
                checks += 1
    assert_equal(checks, 6)
    return checks


def main() raises:
    var checks = 0
    var empty_checks = 0
    var atoms = 0
    # Construct Float64 fixtures by bits: signed zeros, infinities, signed quiet
    # NaNs with distinct payloads, a signalling NaN, and the least subnormal.
    var special = List[UInt64]([
        UInt64(0x8000000000000000), UInt64(0x0000000000000000),
        UInt64(0x7ff0000000000000), UInt64(0xfff0000000000000),
        UInt64(0x7ff8000000005678), UInt64(0xfff8000000001234),
        UInt64(0x7ff0000000001234), UInt64(0x0000000000000001),
    ])
    # All 125 rank-three shapes with extents 0..4, including 2x3x4, its six
    # asymmetric orientations, every singleton/empty-axis position and mixes.
    for height in range(5):
        for width in range(5):
            for depth in range(5):
                var dims = List[Int]([height, width, depth])
                var size = shape_size(dims)
                var ints = List[Int]()
                var floats = List[Float64]()
                var bools = List[Bool]()
                for i in range(size):
                    ints.append(i - 11)
                    floats.append(bitcast[DType.float64](special[i]) if i < len(special) else Float64(i) + 0.5)
                    bools.append((i % 5 == 0) or (i % 7 == 2))
                checks += _check(Noun(ints).with_shape(dims))
                checks += _check(Noun(floats).with_shape(dims))
                checks += _check(Noun(bools).with_shape(dims))
                if size == 0:
                    empty_checks += 18
                atoms += size * 18
    assert_equal(checks, 2250)
    assert_equal(empty_checks, 1098)
    assert_equal(atoms, 18000)
    print("Verified axis-list rank-3 gather: 125 shapes x 3 dtypes x 6 permutations =", checks)
    print("Typed empty comparisons:", empty_checks, "; complete atoms checked:", atoms)
    print("Float64 equality is bitwise, including signed zeros and NaN payloads")
    print("Candidate: 13 distinct leaves; 12 intermediate nouns + result; 2 input nouns")
