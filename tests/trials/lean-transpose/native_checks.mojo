"""Native correspondence and shape boundaries, without huge allocations."""
from std.collections import List
from std.sys import size_of
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Noun, numpy_transpose
from mojj.arrays import Gather, Iota, RavelAppend, ReverseRotate, ShapeReshape, Tail, Transpose
from mojj._numpy_layout import _numpy_shape_size
from mojj.nouns import shape_size
from mojj.real_verbs import FloorMin, MagnitudeResidue
from mojj.verbs import Divide, Insert, Plus, Times


def derived(source: Noun) raises -> Noun:
    """The checked phrase's primitive calls, retaining Float64/tolerant floor."""
    var out_shape = ReverseRotate.monad(ShapeReshape.monad(source))
    var out_width = Tail.monad(out_shape)
    var sites = Iota.monad(Insert[Times].monad(out_shape))
    var out_row = FloorMin.monad(Divide.dyad(sites, out_width))
    var out_col = MagnitudeResidue.dyad(out_width, sites)
    var src_width = Tail.monad(ShapeReshape.monad(source))
    var col_part = Times.dyad(out_col, src_width)
    var source_flat = Plus.dyad(col_part, out_row)
    var gathered = Gather.dyad(source_flat, RavelAppend.monad(source))
    return ShapeReshape.dyad(out_shape, gathered)


def check_source(source: Noun) raises:
    var dims = source.dims()
    var expected_dims = List[Int]([dims[1], dims[0]])
    var actual = derived(source)
    var builtin = Transpose.monad(source)
    var numpy = numpy_transpose(source)
    assert_equal(actual.dims(), expected_dims)
    assert_equal(builtin.dims(), expected_dims)
    assert_equal(numpy.dims(), expected_dims)
    assert_true(actual.dtype == source.dtype)
    assert_true(builtin.dtype == source.dtype)
    assert_true(numpy.dtype == source.dtype)
    assert_equal(actual.length(), source.length())
    # Independent nested-coordinate oracle; no quotient/remainder here.
    var flat = 0
    for r in range(dims[1]):
        for c in range(dims[0]):
            var expected = source.at(c * dims[1] + r)
            assert_equal(actual.at(flat).describe(), expected.describe())
            assert_equal(builtin.at(flat).describe(), expected.describe())
            assert_equal(numpy.at(flat).describe(), expected.describe())
            flat += 1
    assert_equal(flat, source.length())


def small_shapes() raises -> Int:
    var checks = 0
    for h in range(9):
        for w in range(9):
            var ints = List[Int]()
            var floats = List[Float64]()
            var bools = List[Bool]()
            for k in range(h * w):
                ints.append(k - 31)
                floats.append(Float64(k) * 0.25 - 8.0)
                bools.append(k % 3 == 0)
                # Check the real row/column primitives against exact Int arithmetic.
                var row = FloorMin.monad(Divide.dyad(Noun(k), Noun(h)))
                var col = MagnitudeResidue.dyad(Noun(h), Noun(k))
                assert_true(row.is_int())
                assert_true(col.is_int())
                assert_equal(row.as_int(), k // h)
                assert_equal(col.as_int(), k % h)
                assert_true(col.as_int() * w + row.as_int() < h * w)
            check_source(Noun(ints).with_shape([h, w]))
            check_source(Noun(floats).with_shape([h, w]))
            check_source(Noun(bools).with_shape([h, w]))
            checks += 3
    return checks


def shape_boundaries() raises:
    assert_equal(size_of[Int](), 8)
    assert_equal(shape_size([Int.MAX, 1]), Int.MAX)
    assert_equal(shape_size([1, Int.MAX]), Int.MAX)
    with assert_raises(contains="shape atom count overflows Int"):
        _ = shape_size([Int.MAX // 2 + 1, 2])
    with assert_raises(contains="shape axes must be nonnegative"):
        _ = shape_size([-1, 0])
    with assert_raises(contains="shape axes must be nonnegative"):
        _ = shape_size([0, -1])

    var byte_limit = Int.MAX // size_of[Int]()
    assert_equal(_numpy_shape_size["transpose trial"]([byte_limit, 1], 8), byte_limit)
    with assert_raises(contains="shape byte count overflows Int"):
        _ = _numpy_shape_size["transpose trial"]([byte_limit + 1, 1], 8)

    # Empty shapes allocate no atoms. Core transpose accepts Int.MAX extents;
    # numpy_transpose also bounds the product of NONZERO extents in bytes.
    for extent in List[Int]([0, 1, 2, byte_limit, Int.MAX]):
        for axis in range(2):
            var dims = List[Int]([extent, 0]) if axis == 0 else List[Int]([0, extent])
            var swapped = List[Int]([dims[1], dims[0]])
            var empty = Noun(List[Int]()).with_shape(dims)
            assert_equal(shape_size(dims), 0)
            var builtin = Transpose.monad(empty)
            assert_equal(builtin.dims(), swapped)
            assert_equal(builtin.length(), 0)
            var actual = derived(empty)
            assert_equal(actual.dims(), swapped)
            assert_equal(actual.length(), 0)
            assert_true(actual.is_int())
            if extent <= byte_limit:
                var numpy = numpy_transpose(empty)
                assert_equal(numpy.dims(), swapped)
                assert_equal(numpy.length(), 0)
            else:
                with assert_raises(contains="shape byte count overflows Int"):
                    _ = numpy_transpose(empty)


def arithmetic_boundaries() raises:
    # A valid representable layout, with all operands exactly Float64
    # representable and an exactly representable division result, still
    # violates mathematical floor because Mojj uses tolerant floor.
    var h = 1 << 45
    var w = 1
    var k = h - 1
    assert_equal(shape_size([h, w]), h)
    assert_equal(_numpy_shape_size["transpose trial"]([h, w], 8), h)
    var row = FloorMin.monad(Divide.dyad(Noun(k), Noun(h))).as_int()
    var col = MagnitudeResidue.dyad(Noun(h), Noun(k)).as_int()
    assert_equal(k // h, 0)
    assert_equal(row, 1)
    assert_equal(col, k)
    assert_equal(col * w + row, h * w)  # One past the end, unlike exact floor.
    print("Observed tolerant-floor mismatch: h=", h, "w=", w, "k=", k,
          "exact row=", k // h, "runtime row=", row, "runtime offset=", col * w + row)

    # A separate conversion loss above 2^53, without allocating that array.
    h = 1
    w = (1 << 53) + 2
    k = (1 << 53) + 1
    assert_equal(_numpy_shape_size["transpose trial"]([h, w], 8), w)
    row = FloorMin.monad(Divide.dyad(Noun(k), Noun(h))).as_int()
    assert_equal(row, k - 1)
    print("Observed Float64 conversion mismatch: h=", h, "w=", w, "k=", k,
          "exact row=", k // h, "runtime row=", row)


def main() raises:
    var checks = small_shapes()
    shape_boundaries()
    arithmetic_boundaries()
    print("PASS native transpose:", checks, "typed shape cases (extents 0..8), shape boundaries, two arithmetic counterexamples")
