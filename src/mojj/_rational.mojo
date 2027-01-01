"""Bounded exact coefficients for symbolic transforms.

Stored values are reduced, with a positive denominator. Arithmetic widens before
reducing and raises if either normalized component cannot be represented by Int.
Only the explicit real() conversion rounds to Float64.
"""


def _rat_parts(var num: Int128, var den: Int128) raises -> Tuple[Int, Int]:
    if den == 0:
        raise Error("rational denominator must be nonzero")
    if num == 0:
        return 0, 1
    if den < 0:
        num = -num
        den = -den
    var left = abs(num)
    var right = den
    while right != 0:
        var remainder = left % right
        left = right
        right = remainder
    num //= left
    den //= left
    if num < Int128(Int.MIN) or num > Int128(Int.MAX) or den > Int128(Int.MAX):
        raise Error("rational Int overflow")
    return Int(num), Int(den)


struct _Rat(Copyable):
    var num: Int
    var den: Int

    def __init__(out self, num: Int, den: Int = 1) raises:
        var parts = _rat_parts(Int128(num), Int128(den))
        self.num = parts[0]
        self.den = parts[1]

    @staticmethod
    def _wide(num: Int128, den: Int128) raises -> Self:
        var parts = _rat_parts(num, den)
        return Self(parts[0], parts[1])

    def add(self, other: Self) raises -> Self:
        # For normalized Int fields, even the sum of both products fits Int128.
        return Self._wide(
            Int128(self.num) * Int128(other.den) + Int128(other.num) * Int128(self.den),
            Int128(self.den) * Int128(other.den),
        )

    def sub(self, other: Self) raises -> Self:
        return Self._wide(
            Int128(self.num) * Int128(other.den) - Int128(other.num) * Int128(self.den),
            Int128(self.den) * Int128(other.den),
        )

    def mul(self, other: Self) raises -> Self:
        return Self._wide(
            Int128(self.num) * Int128(other.num),
            Int128(self.den) * Int128(other.den),
        )

    def div(self, other: Self) raises -> Self:
        if other.num == 0:
            raise Error("rational division by zero")
        return Self._wide(
            Int128(self.num) * Int128(other.den),
            Int128(self.den) * Int128(other.num),
        )

    def real(self) -> Float64:
        return Float64(self.num) / Float64(self.den)

    def describe(self) -> String:
        if self.den == 1:
            return String(self.num)
        return "(" + String(self.num) + " / " + String(self.den) + ")"
