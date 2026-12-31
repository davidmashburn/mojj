"""Compare the native deferred evaluator to ordinary integration and Horner."""
import argparse
from fractions import Fraction
from itertools import product, zip_longest
from pathlib import Path
from runpy import run_path
import subprocess

HERE = Path(__file__).resolve().parent
REFERENCE = run_path(str(HERE.parent / "symbolic/families.py"))
POINTS = (-2, Fraction(-1, 3), 0, Fraction(1, 2), 3)
CHOICES = (Fraction(3, 2), Fraction(-4), Fraction(2, 3))


def expected_rows():
    for raw in product(range(-2, 3), repeat=4):
        terms = tuple(map(Fraction, raw))
        for depth, value in enumerate(CHOICES, 1):
            terms = REFERENCE["ordinary_integral"](terms, value)
            for index, x in enumerate(POINTS):
                answer = REFERENCE["horner"](terms, x)
                yield (*raw, depth, index, answer.numerator, answer.denominator)


LO, HI = -(2**63), 2**63 - 1


def outcome(value):
    if not LO <= value.numerator <= HI:
        return "numerator overflow"
    if value.denominator > HI:
        return "denominator overflow"
    return f"{value.numerator} {value.denominator}"


def boundary_rows():
    values = (LO, LO + 1, -2, -1, 0, 1, 2, HI - 1, HI)
    denominators = (1, 2, HI - 1, HI)
    for n, d in product(values, repeat=2):
        result = outcome(Fraction(n, d)) if d else "zero denominator"
        yield f"q {n} {d} {result}"
    for n, d, m, e in product(values, denominators, repeat=2):
        a, b = Fraction(n, d), Fraction(m, e)
        yield f"add {n} {d} {m} {e} {outcome(a + b)}"
        yield f"mul {n} {d} {m} {e} {outcome(a * b)}"


def compare(expected, lines, count):
    row = 0
    for row, (target, actual) in enumerate(zip_longest(expected, lines), 1):
        if actual != target:
            raise ValueError(f"row {row}: expected {target}, received {actual}")
    if row != count:
        raise ValueError(f"expected {count} rows, got {row}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path, help="checkout with the pinned Pixi environment")
    args = parser.parse_args()
    mojo = ["pixi", "run", "--frozen", "--no-install", "mojo"]
    subprocess.run([*mojo, "--version"], cwd=args.mojj, check=True)
    result = subprocess.run(
        [*mojo, "run", str(HERE / "deferred.mojo")], cwd=args.mojj,
        check=True, stdout=subprocess.PIPE, text=True,
    )
    lines = result.stdout.splitlines()
    compare((" ".join(map(str, row)) for row in expected_rows()), lines[:9375], 9375)
    compare(boundary_rows(), lines[9375:], 2673)
    print("Native edges passed. 9375 exact rows match ordinary integration and Horner.")
    print("2673 boundary rows match Fraction values or the expected error category.")


if __name__ == "__main__":
    main()
