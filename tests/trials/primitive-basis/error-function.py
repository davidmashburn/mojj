"""Certify the erf grid's Float64 fixtures and published rounding margins."""

from fractions import Fraction as F
from math import isqrt
from pathlib import Path
import re


GRID = tuple(F(k, 8) for k in range(12, 19))
ULP = F(1, 2**53)
MARGIN_SCALE = 10**6


def require(condition, message):
    if not condition:
        raise ValueError(message)


def atan_bounds(q, terms):
    total = sum((F((-1)**n, (2*n + 1)*q**(2*n + 1))
                 for n in range(terms)), F())
    following = F((-1)**terms, (2*terms + 1)*q**(2*terms + 1))
    return min(total, total + following), max(total, total + following)


def coefficient_bounds():
    a, b = atan_bounds(5, 100)
    c, d = atan_bounds(239, 32)
    pi_low, pi_high = 16*a - 4*d, 16*b - 4*c
    scale = 10**110

    def root_floor(value):
        scaled = value*scale**2
        return isqrt(scaled.numerator // scaled.denominator)

    root_low = F(root_floor(pi_low), scale)
    root_high = F(root_floor(pi_high) + 1, scale)
    require(root_low**2 < pi_low < pi_high < root_high**2,
            "invalid pi square-root enclosure")
    return 2/root_high, 2/root_low


def erf_bounds(x, coefficient):
    # At the truncation, subsequent terms shrink: x*x/161 < 1.
    require(0 < x*x < 160, "erf series tail is outside the checked range")
    term = total = x
    for n in range(1, 160):
        term *= -x*x/n
        total += term/(2*n + 1)
    following = term*(-x*x/160)/321
    require(total > 0 and following > 0, "invalid alternating-series bounds")
    low, high = coefficient
    return low*total, high*(total + following)


def verify(trial, notes):
    blocks = re.findall(
        r"^source is (.+)\nerrorFunction source\nscipy.special.erf source\n(.+)$",
        trial, re.MULTILINE,
    )
    require(len(blocks) >= 2, "missing signed grid fixture blocks")
    fixtures = []
    for sign, (source, expected) in zip((1, -1), blocks[:2]):
        inputs = tuple(F(token.replace("_", "-")) for token in source.split())
        require(inputs == tuple(sign*x for x in GRID), "stale signed input grid")
        # float decodes fixture literals only; it never evaluates erf or erfc.
        values = tuple(F.from_float(float(token.replace("_", "-")))
                       for token in expected.split())
        require(len(values) == len(GRID), "stale fixture vector length")
        fixtures.append(values)

    rows = re.findall(r"^\|\s*([0-9.]+)\s*\|\s*>\s*([0-9.]+)\s*\|$",
                      notes, re.MULTILINE)
    require(tuple(F(x) for x, _ in rows) == GRID, "stale documented margin grid")
    coefficient = coefficient_bounds()
    for index, (x, (_, published)) in enumerate(zip(GRID, rows)):
        expected = fixtures[0][index]
        require(fixtures[1][index] == -expected, "signed fixtures disagree")
        require(F(1, 2) < expected < 1, "fixture is outside the ULP binade")
        low, high = erf_bounds(x, coefficient)
        lower_mid, upper_mid = expected - ULP/2, expected + ULP/2
        margin_low = min(low - lower_mid, upper_mid - high)/ULP
        margin_high = min(high - lower_mid, upper_mid - low)/ULP
        require(margin_low > F(19, 100), f"fixture/margin failed at {x}")
        require(0 < 1 - high < 1 - low < F(1, 16),
                f"complement spacing bound failed at {x}")
        # Require the documented six-place floor, not merely a weaker bound.
        floor_low = margin_low.numerator*MARGIN_SCALE // margin_low.denominator
        floor_high = margin_high.numerator*MARGIN_SCALE // margin_high.denominator
        require(floor_low == floor_high and F(published) == F(floor_low, MARGIN_SCALE),
                f"stale documented midpoint margin at {x}")


if __name__ == "__main__":
    path = Path(__file__)
    verify(path.with_suffix(".mojj").read_text(), path.with_suffix(".md").read_text())
    print("Certified 14 signed Float64 fixtures and 7 midpoint margins using rational bounds.")
