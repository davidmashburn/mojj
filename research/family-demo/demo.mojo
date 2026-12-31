"""Join actual polynomial extraction to exact family selection, outside Mojj."""

from std.testing import assert_equal, assert_raises, assert_true
from mojj.polynomial import CheckedPolynomial
from deferred import Fraction, MAX_DEGREE, MAX_DEPTH, q, _reduce, mul, evaluate, expect


def check_depth(base: List[Int], depth: Int) raises:
    if depth < 1 or depth > MAX_DEPTH or len(base) > MAX_DEGREE + 1 - depth:
        raise Error("integration limit")


@fieldwise_init
struct Family(Copyable, Movable):
    var scope: Int
    var base: List[Int]
    var slots: List[Int]

    def derivative(self) raises -> Self:
        if not self.slots:
            raise Error("no integration layer to remove")
        var result = self.copy()
        _ = result.slots.pop(0)
        return result^


@fieldwise_init
struct Context:
    var scope: Int
    var serial: Int

    def extract(self, source: String) raises -> Family:
        var base = CheckedPolynomial(source).coefficients()
        return Family(self.scope, base^, List[Int]())

    def integrate(mut self, f: Family) raises -> Family:
        if f.scope != self.scope:
            raise Error("different construction context")
        check_depth(f.base, len(f.slots) + 1)
        if self.serial == Int.MAX:
            raise Error("no free identities")
        self.serial += 1
        var result = f.copy()
        result.slots.insert(0, self.serial)
        return result^


@fieldwise_init
struct Member:
    var base: List[Int]
    var data: List[Fraction]

    def __call__(self, x: Fraction) raises -> Fraction:
        return evaluate(self.base, self.data, x)


def _next(base: List[Int], a: Fraction, value: Fraction, mut known: List[Fraction]) raises:
    known.insert(0, q(0))
    var offset = evaluate(base, known, a)
    # Widen the difference before narrowing. -Int.MIN alone would fail.
    known[0] = _reduce(
        Int128(value.n) * Int128(offset.d) - Int128(offset.n) * Int128(value.d),
        Int128(value.d) * Int128(offset.d),
    )


def through(p: CheckedPolynomial, depth: Int, a: Fraction, values: List[Fraction]) raises -> Member:
    var base = p.coefficients()
    check_depth(base, depth)
    if len(values) != depth:
        raise Error("expected one initial value per integration")
    var known = List[Fraction]()
    for i in range(depth - 1, -1, -1):
        _next(base, a, values[i], known)
    return Member(base^, known^)


@fieldwise_init
struct Choices(Copyable, Movable):
    var scope: Int
    var by_id: Dict[Int, Fraction]

    def member(self, f: Family) raises -> Member:
        if f.scope != self.scope:
            raise Error("different construction context")
        if not f.slots:
            raise Error("expected an integrated family")
        var data = List[Fraction]()
        for slot in f.slots:
            if slot not in self.by_id:
                raise Error("unbound integration constant")
            data.append(self.by_id[slot])
        return Member(f.base.copy(), data^)

    def through(self, f: Family, a: Fraction, values: List[Fraction]) raises -> Self:
        if f.scope != self.scope:
            raise Error("different construction context")
        if not f.slots or len(values) != len(f.slots):
            raise Error("expected one initial value per integration")
        var result = self.copy()
        var known = List[Fraction]()
        for i in range(len(values) - 1, -1, -1):
            _next(f.base, a, values[i], known)
            var value = known[0]
            var slot = f.slots[i]
            if slot in self.by_id:
                var prior = self.by_id[slot]
                if value.n != prior.n or value.d != prior.d:
                    raise Error("inconsistent initial data")
            result.by_id[slot] = value
        return result^


def number(v: Fraction) -> String:
    return String(v.n) if v.d == 1 else String(v.n) + "/" + String(v.d)


def formula(f: Family, choices: Choices) raises -> String:
    if f.scope != choices.scope:
        raise Error("different construction context")
    var values = List[Optional[Fraction]]()
    for slot in f.slots:
        values.append(Optional[Fraction](choices.by_id[slot]) if slot in choices.by_id else None)
    return _render(f.base, len(f.slots), values)


def formula(m: Member) raises -> String:
    var values = List[Optional[Fraction]]()
    for value in m.data:
        values.append(Optional[Fraction](value))
    return _render(m.base, len(m.data), values)


def unbound(p: CheckedPolynomial, depth: Int) raises -> String:
    var base = p.coefficients()
    check_depth(base, depth)
    return _render(base, depth, List[Optional[Fraction]]())


def _render(base: List[Int], depth: Int, values: List[Optional[Fraction]]) raises -> String:
    """Empty values leave every slot open. Number C labels within this formula."""
    var terms = List[Fraction]()
    for coefficient in base:
        terms.append(q(coefficient))
    for i in range(depth - 1, -1, -1):
        for k in range(len(terms)):
            terms[k] = mul(terms[k], q(1, k + 1))
        terms.insert(0, values[i].value() if values and values[i] else q(1))

    var result = String()
    for k in range(len(terms) - 1, -1, -1):
        var term = terms[k]
        if term.n == 0:
            continue
        if result != "":
            result += " - " if term.n < 0 else " + "
        elif term.n < 0:
            result += "-"
        var factor = String()
        if k < depth and (not values or not values[k]):
            factor = "C" if depth == 1 else "C" + String(depth - k)
        if k:
            if factor != "":
                factor += "*"
            factor += "x" if k == 1 else "x^" + String(k)
        var magnitude = abs(Int128(term.n))
        if magnitude != 1 or factor == "":
            result += String(magnitude)
            if factor != "":
                result += "*"
        result += factor
        if term.d != 1:
            result += "/" + String(term.d)
    return "0" if result == "" else result^


def main() raises:
    var env = Context(1, 0)
    var empty = Choices(env.scope, Dict[Int, Fraction]())
    var velocity = env.extract("identity plus identity")
    assert_equal(velocity.base, List[Int]([0, 2]))
    try:
        var concise = env.extract("double")
        assert_equal(concise.base, velocity.base)
        print("double and identity plus identity extract the same polynomial")
    except err:
        assert_true(String(err).find("unsupported scalar word or role") >= 0)
        print("double unavailable in extractor:", err)
    with assert_raises(contains="unsupported scalar word or role"):
        _ = env.extract("sin")

    var positions = env.integrate(velocity)
    var alias = positions.copy()
    var fresh = env.integrate(velocity)
    assert_true(fresh.slots[0] != positions.slots[0])
    var fixed = empty.through(positions, q(3), [q(11)])
    var p = fixed.member(alias)
    expect(p.data[0], 2)
    expect(p(q(3)), 11)
    expect(p(q(5)), 27)
    print("identity plus identity -> v(x) =", formula(velocity, empty),
          "-> p(x) =", formula(positions, empty))
    print("through 3 11 -> p(x) =", formula(positions, fixed), "and p(5) =", number(p(q(5))))
    with assert_raises(contains="expected an integrated family"):
        _ = empty.member(velocity)
    with assert_raises(contains="unbound"):
        _ = empty.member(positions)
    with assert_raises(contains="unbound"):
        _ = fixed.member(fresh)
    var other = Context(2, 0)
    var other_base = other.extract("identity plus identity")
    var foreign = other.integrate(other_base)
    assert_equal(foreign.slots, positions.slots)
    with assert_raises(contains="different construction context"):
        _ = fixed.member(foreign)
    with assert_raises(contains="different construction context"):
        _ = fixed.through(foreign, q(3), [q(11)])
    with assert_raises(contains="different construction context"):
        _ = env.integrate(foreign)
    with assert_raises(contains="different construction context"):
        _ = formula(foreign, fixed)

    var initial = env.extract("identity")
    var first = env.integrate(initial)
    var curves = env.integrate(first)
    var recovered = curves.derivative()
    assert_equal(recovered.slots, first.slots)
    var original = recovered.derivative()
    assert_equal(original.base, initial.base)
    assert_equal(len(original.slots), 0)
    var chosen = empty.through(curves, q(6), [q(42), q(19)])
    var curve = chosen.member(curves)
    expect(curve.data[0], 0)
    expect(curve.data[1], 1)
    expect(curve(q(6)), 42)
    expect(chosen.member(recovered)(q(6)), 19)
    expect(curve(q(3)), 15, 2)
    assert_equal(formula(curves, empty), "x^3/6 + C1*x + C2")
    assert_equal(formula(curves, chosen), "x^3/6 + x")
    print("identity twice integrated -> p(x) =", formula(curves, empty))
    print("through 6 42 19 -> p(x) =", formula(curves, chosen), "and p(3) =", number(curve(q(3))))
    with assert_raises(contains="one initial value"):
        _ = empty.through(curves, q(6), [q(42)])
    var sibling = env.integrate(first)
    with assert_raises(contains="inconsistent"):
        _ = chosen.through(sibling, q(6), [q(4), q(20)])
    var shared = chosen.through(sibling, q(6), [q(4), q(19)])
    expect(shared.member(sibling)(q(6)), 4)
    expect(shared.member(curves)(q(6)), 42)

    var held = env.extract("3 plus square")
    for _ in range(3):
        held = env.integrate(held)
    var selected = empty.through(held, q(-1), [q(209, 60), q(-41, 12), q(-1, 3)])
    var answer = selected.member(held)(q(2))
    expect(answer, 211, 30)
    assert_equal(formula(held, selected), "x^5/60 + x^3/2 + 3*x^2/2 - 2*x + 1/2")
    print("3 plus square, integrated three times -> p(x) =", formula(held, empty))
    print("through -1 209/60 -41/12 -1/3 -> p(x) =", formula(held, selected))
    print("p(2) =", number(answer))
    with assert_raises(contains="integration limit"):
        _ = env.integrate(held)
    var zero = env.extract("0")
    var constants = env.integrate(zero)
    assert_equal(formula(zero, empty), "0")
    assert_equal(formula(constants, empty), "C")
    var low = env.extract("_9223372036854775808")
    var extreme = env.integrate(low)
    var safe = empty.through(extreme, q(1), [q(Int.MIN)])
    expect(safe.member(extreme)(q(0)), 0)

    # A single query needs no construction context or binding dictionary.
    var v = CheckedPolynomial("identity plus identity")
    assert_equal(unbound(v, 1), formula(positions, empty))
    expect(through(v, 1, q(3), [q(11)])(q(5)), 27)
    var x = CheckedPolynomial("identity")
    assert_equal(unbound(x, 2), formula(curves, empty))
    var local_curve = through(x, 2, q(6), [q(42), q(19)])
    expect(local_curve(q(3)), 15, 2)
    assert_equal(formula(local_curve), formula(curves, chosen))
    var shifted = through(x, 2, q(1, 2), [q(25, 48), q(9, 8)])
    assert_equal(formula(shifted), formula(local_curve))
    # An independent query can change the slope. A shared first integral cannot.
    expect(through(x, 2, q(6), [q(4), q(20)])(q(6)), 4)
    assert_equal(formula(sibling, chosen), "x^3/6 + x + C2")
    var quadratic = CheckedPolynomial("3 plus square")
    assert_equal(unbound(quadratic, 3), formula(held, empty))
    var local_held = through(quadratic, 3, q(-1), [q(209, 60), q(-41, 12), q(-1, 3)])
    expect(local_held(q(2)), 211, 30)
    assert_equal(formula(local_held), formula(held, selected))
    with assert_raises(contains="one initial value"):
        _ = through(x, 2, q(6), [q(42)])
    with assert_raises(contains="integration limit"):
        _ = unbound(x, 0)
    with assert_raises(contains="integration limit"):
        _ = unbound(x, 4)
    var power = String("square of square of square of square of square")
    var high = CheckedPolynomial(power)
    var edge = high.derivative()
    assert_equal(unbound(edge, 1), "x^32 + C")
    expect(through(edge, 1, q(0), [q(0)])(q(1)), 1)
    with assert_raises(contains="integration limit"):
        _ = through(high, 1, q(0), [q(0)])
    with assert_raises(contains="integration limit"):
        _ = env.integrate(env.extract(power))
    print("Verified sharing, fresh slots, derivatives and expected errors.")
