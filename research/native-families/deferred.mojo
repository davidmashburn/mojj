"""Standalone checked rational trial. Run via compare.py for the exact oracle."""

from std.testing import assert_equal, assert_raises

comptime MAX_DEGREE = 32
comptime MAX_DEPTH = 3


def _gcd(a: Int128, b: Int128) -> Int128:
    var x = abs(a)
    var y = abs(b)
    while y != 0:
        var remainder = x % y
        x = y
        y = remainder
    return x


@fieldwise_init
struct Fraction(ImplicitlyCopyable, Movable):
    var n: Int
    var d: Int


def _reduce(n: Int128, d: Int128) raises -> Fraction:
    # Only fed Int inputs or the bounded products and sums below.
    if d == 0:
        raise Error("zero denominator")
    var common = _gcd(n, d)
    if d < 0:
        common = -common
    var top = n // common
    var bottom = d // common
    if top < Int128(Int.MIN) or top > Int128(Int.MAX):
        raise Error("numerator overflow")
    if bottom > Int128(Int.MAX):
        raise Error("denominator overflow")
    return Fraction(Int(top), Int(bottom))


def q(n: Int, d: Int = 1) raises -> Fraction:
    return _reduce(Int128(n), Int128(d))


def mul(a: Fraction, b: Fraction) raises -> Fraction:
    var g = _gcd(Int128(a.n), Int128(b.d))
    var h = _gcd(Int128(b.n), Int128(a.d))
    return _reduce(
        (Int128(a.n) // g) * (Int128(b.n) // h),
        (Int128(a.d) // h) * (Int128(b.d) // g),
    )


def add(a: Fraction, b: Fraction) raises -> Fraction:
    var common = _gcd(Int128(a.d), Int128(b.d))
    var left = Int128(b.d) // common
    var right = Int128(a.d) // common
    return _reduce(
        Int128(a.n) * left + Int128(b.n) * right, Int128(a.d) * left
    )


def evaluate(base: List[Int], slots: List[Fraction], x: Fraction) raises -> Fraction:
    var depth = len(slots)
    if depth < 1 or depth > MAX_DEPTH:
        raise Error("integration depth outside trial")
    if len(base) == 0 or len(base) > MAX_DEGREE + 1 - depth:
        raise Error("coefficient count outside trial")
    var total = q(0)
    for degree in range(len(base) + depth - 1, -1, -1):
        var term: Fraction
        var start = 1
        if degree < depth:
            term = slots[degree]
        else:
            term = q(base[degree - depth])
            start = degree - depth + 1
        for divisor in range(start, degree + 1):
            term = mul(term, q(1, divisor))
        total = add(mul(total, x), term)
    return total


def expect(value: Fraction, n: Int, d: Int = 1) raises:
    assert_equal(value.n, n)
    assert_equal(value.d, d)


def edges() raises:
    assert_equal(Int128(Int.MIN), Int128(Int64.MIN))
    assert_equal(Int128(Int.MAX), Int128(Int64.MAX))
    var lo = Int.MIN
    var hi = Int.MAX
    expect(q(lo), lo)
    expect(q(lo, lo), 1)
    expect(q(0, lo), 0)
    expect(q(2, lo), -1, 1 << 62)
    expect(q(-6, -4), 3, 2)
    expect(mul(q(hi, 2), q(2, hi)), 1)
    expect(add(q(hi, 2), q(hi, 2)), hi)
    expect(add(q(lo, hi), q(1, hi)), -1)
    with assert_raises(contains="zero denominator"):
        _ = q(1, 0)
    with assert_raises(contains="numerator overflow"):
        _ = q(lo, -1)
    with assert_raises(contains="denominator overflow"):
        _ = q(1, lo)
    with assert_raises(contains="numerator overflow"):
        _ = mul(q(lo), q(-1))
    with assert_raises(contains="denominator overflow"):
        _ = mul(q(1, hi), q(1, 2))
    with assert_raises(contains="numerator overflow"):
        _ = add(q(hi), q(1))

    var base: List[Int] = [0, 2]
    var offset = evaluate(base, [q(0)], q(3))
    var constant = add(q(11), mul(q(-1), offset))
    expect(constant, 2)
    expect(evaluate(base, [constant], q(5)), 27)
    expect(evaluate([0], [q(7)], q(9)), 7)
    expect(evaluate([0, 1], [q(-3), q(4)], q(2)), 19, 3)
    var high = List[Int]()
    for i in range(33):
        high.append(1 if i == 21 or i == 31 or i == 32 else 0)
        if i == 21:
            expect(evaluate(high, [q(0)], q(1)), 1, 22)
            high[i] = 0
        if i == 31:
            expect(evaluate(high, [q(-(1 << 59))], q(4)), 0)
    with assert_raises(contains="coefficient count"):
        _ = evaluate(high, [q(0)], q(1))
    with assert_raises(contains="coefficient count"):
        _ = evaluate(List[Int](), [q(0)], q(1))
    with assert_raises(contains="integration depth"):
        _ = evaluate(base, List[Fraction](), q(0))
    with assert_raises(contains="integration depth"):
        _ = evaluate(base, [q(1), q(2), q(3), q(4)], q(0))
    with assert_raises(contains="denominator overflow"):
        _ = evaluate([0], [q(0), q(0), q(1, hi)], q(1))
    with assert_raises(contains="numerator overflow"):
        _ = evaluate(base, [q(0)], q(1 << 32))
    # Intermediate 3*m overflows although the final answer 2*m fits.
    var m = hi // 2
    with assert_raises(contains="numerator overflow"):
        _ = evaluate([-2*m, 2*m], [q(-m)], q(3))


def boundary_grid() raises:
    var lo = Int.MIN
    var hi = Int.MAX
    var values: List[Int] = [lo, lo + 1, -2, -1, 0, 1, 2, hi - 1, hi]
    var denominators: List[Int] = [1, 2, hi - 1, hi]
    for n in values:
        for d in values:
            try:
                var result = q(n, d)
                print("q", n, d, result.n, result.d)
            except err:
                print("q", n, d, String(err))
    for n in values:
        for d in denominators:
            var a = q(n, d)
            for m in values:
                for e in denominators:
                    var b = q(m, e)
                    try:
                        var total = add(a, b)
                        print("add", n, d, m, e, total.n, total.d)
                    except err:
                        print("add", n, d, m, e, String(err))
                    try:
                        var value = mul(a, b)
                        print("mul", n, d, m, e, value.n, value.d)
                    except err:
                        print("mul", n, d, m, e, String(err))


def main() raises:
    edges()
    var points: List[Fraction] = [q(-2), q(-1, 3), q(0), q(1, 2), q(3)]
    var choices: List[Fraction] = [q(3, 2), q(-4), q(2, 3)]
    for a in range(-2, 3):
        for b in range(-2, 3):
            for c in range(-2, 3):
                for d in range(-2, 3):
                    var base: List[Int] = [a, b, c, d]
                    var slots = List[Fraction]()
                    for depth in range(1, 4):
                        slots.insert(0, choices[depth - 1])
                        for index in range(len(points)):
                            var result = evaluate(base, slots, points[index])
                            print(a, b, c, d, depth, index, result.n, result.d)
    boundary_grid()
