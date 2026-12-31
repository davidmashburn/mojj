"""Compare two ordinary shape guards with native stack and bare laminate."""
from std.testing import assert_equal, assert_raises, assert_true
import mojj as jj

comptime predicate = "match bind shape"
comptime short = "(left left ((complement of (match bind shape)) gather 0:)) laminate right"
comptime checked = "(left left (equal bind (iota of ((tally append (right append 0:)) of shape)))) laminate right"
comptime large = 9007199254740993


def same(result: jj.Noun, expected: jj.Noun) raises:
    assert_equal(result.dims(), expected.dims())
    assert_true(result.dtype == expected.dtype)
    if result.is_int():
        assert_equal(result.as_ints(), expected.as_ints())
    elif result.is_bool():
        assert_equal(result.as_bools(), expected.as_bools())
    else:
        assert_equal(result.as_floats(), expected.as_floats())


def accept[opt: Bool](x: jj.Noun, y: jj.Noun, expected: jj.Noun) raises:
    assert_true(jj.Expr[predicate, opt].dyad(x, y).as_bool())
    same(jj.Expr[short, opt].dyad(x, y), expected)
    same(jj.Expr[checked, opt].dyad(x, y), expected)
    same(jj.Expr["laminate", opt].dyad(x, y), expected)


def reject[opt: Bool](x: jj.Noun, y: jj.Noun, message: String) raises:
    assert_true(not jj.Expr[predicate, opt].dyad(x, y).as_bool())
    with assert_raises(contains="gather index out of range"):
        _ = jj.Expr[short, opt].dyad(x, y)
    with assert_raises(contains=message):
        _ = jj.Expr[checked, opt].dyad(x, y)


def valid(x: jj.Noun, y: jj.Noun, expected: jj.Noun) raises:
    same(jj.numpy_stack([x.copy(), y.copy()]), expected)
    accept[True](x, y, expected)
    accept[False](x, y, expected)


def invalid(x: jj.Noun, y: jj.Noun, detail: String = "") raises:
    with assert_raises(contains="numpy_stack requires matching shapes"):
        _ = jj.numpy_stack([x.copy(), y.copy()])
    var message = "shape agreement failed: axis " + detail
    reject[True](x, y, message)
    reject[False](x, y, message)


def sweep() raises:
    # Scalar, all vectors and matrices with extents in 0..2.
    var shapes = List[List[Int]]()
    shapes.append(List[Int]())
    for i in range(3):
        shapes.append([i])
        for j in range(3):
            shapes.append([i, j])
    for a in shapes:
        for b in shapes:
            var x = jj.Expr["reshape"].dyad(jj.Noun(a.copy()), jj.Noun(3))
            var y = jj.Expr["reshape"].dyad(jj.Noun(b.copy()), jj.Noun(7))
            if a != b:
                invalid(x, y)
                continue
            var dims: List[Int] = [2]
            dims.extend(a.copy())
            var data = List[Int](length=x.length(), fill=3)
            data.extend(List[Int](length=y.length(), fill=7))
            valid(x, y, jj.Noun(data).with_shape(dims))
    print("PASS 169 ordered shape pairs (13 accepted, 156 rejected)")


def arms[opt: Bool]() raises:
    var x = jj.Noun(List[Int]([2, 3, 4]))
    comptime pair = "right (" + checked + ") square"
    comptime bad = "right (" + checked + ") behead"
    same(jj.Expr[pair, opt].monad(x),
         jj.Noun(List[Int]([2, 3, 4, 4, 9, 16])).with_shape([2, 3]))
    with assert_raises(contains="shape agreement failed: axis 1 has lengths 3 and 2"):
        _ = jj.Expr[bad, opt].monad(x)


def main() raises:
    arms[True]()
    arms[False]()
    print("PASS guarded forks (identity with square or behead)")
    sweep()
    var scalar = jj.Noun(3)
    var one = jj.Noun(List[Int]([3]))
    invalid(scalar, one, "0 has lengths 0 and 1")
    var flat = jj.Noun(List[Int]([2, 3, 4, 5]))
    invalid(flat, flat.with_shape([2, 2]), "0 has lengths 1 and 2")
    var empty = jj.Noun(List[Int]())
    var a = empty.with_shape([2, 0])
    var b = empty.with_shape([0, 2])
    invalid(a, b, "1 has lengths 2 and 0")
    same(jj.Expr["laminate"].dyad(a, b),
         jj.Noun(List[Int](length=8, fill=0)).with_shape([2, 2, 2]))
    # Metadata only. Both inputs have zero atoms.
    invalid(empty.with_shape([0, large-1]), empty.with_shape([0, large]),
            "2 has lengths 9007199254740992 and 9007199254740993")
    print("PASS rank, axes, silent fill and exact large empty extents")
    valid(jj.Noun(True), jj.Noun(7), jj.Noun(List[Int]([1, 7])))
    valid(jj.Noun(List[Bool]()), empty, empty.with_shape([2, 0]))
    valid(jj.Noun(large), jj.Noun(7), jj.Noun(List[Int]([large, 7])))
    valid(jj.Noun(large), jj.Noun(0.5), jj.Noun(List[Float64]([9007199254740992.0, 0.5])))
    print("PASS paired with 7: Bool becomes Int and Int remains exact")
    print("PASS paired with 0.5: 9007199254740993 becomes 9007199254740992.0")
    var deep = empty.with_shape(List[Int](length=64, fill=0))
    var dims = List[Int](length=65, fill=0)
    dims[0] = 2
    accept[True](deep, deep, empty.with_shape(dims))
    accept[False](deep, deep, empty.with_shape(dims))
    with assert_raises(contains="supports at most 64 dimensions"):
        _ = jj.numpy_stack([deep.copy(), deep.copy()])
    print("PASS empty rank 64 pair: laminate permits rank 65, numpy_stack rejects it")
