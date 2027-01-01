"""Exercise one imported statistics module across repeated input changes."""
import ast
from fractions import Fraction
import math
from pathlib import Path
import subprocess
import unittest

try:
    import numpy as np
except ImportError:
    np = None


ROOT = Path(__file__).resolve().parents[1]
EXAMPLE = ROOT / "examples/stats/fit.mojj"
FIRST = (1, 2, 3), (3, 5, 7)
OFFSET = 10**12
CASES = (
    FIRST,
    ((1, 2, 3), (0.6, 1.1, 1.6)),
    FIRST,
    ((1, 2, 3), (3, 6, 7)),
    ((1, 2, 3), (7, 5, 3)),
    (tuple(OFFSET + i for i in (1, 2, 3)), tuple(OFFSET + i for i in (3, 5, 7))),
    ((1, 2, 3), (0.5, 1, 1.5)),
)


def row(values):
    return " ".join(str(float(value)) for value in values)


def program():
    # Reuse the exact same qualified calls with each new samples binding.
    source = EXAMPLE.read_text()
    calls = source.splitlines()[2:]
    for x, y in CASES[1:]:
        source += f"samples is {row(x)} laminate {row(y)}\n"
        source += "\n".join(calls) + "\n"
    return source


def reference(x, y):
    # Independent exact arithmetic on the written decimal inputs.
    x, y = ([Fraction(str(v)) for v in row] for row in (x, y))
    n = len(x)
    mx, my = sum(x) / n, sum(y) / n
    xx = sum((a - mx) ** 2 for a in x)
    yy = sum((b - my) ** 2 for b in y)
    xy = sum((a - mx) * (b - my) for a, b in zip(x, y))
    slope = xy / xx
    intercept = my - slope * mx
    fitted = [intercept + slope * a for a in x]
    residuals = [b - prediction for b, prediction in zip(y, fitted)]
    return (slope, intercept, fitted, residuals, xy / n, xy / (n - 1),
            xy / math.sqrt(xx * yy), sum(a * b for a, b in zip(x, y)) / sum(a * a for a in x))


class StatisticsTest(unittest.TestCase):
    def check_value(self, actual, expected):
        if isinstance(expected, list):
            self.assertEqual(len(actual), len(expected))
            for a, e in zip(actual, expected):
                self.check_value(a, e)
        else:
            self.assertTrue(math.isclose(actual, float(expected), abs_tol=1e-12, rel_tol=1e-14),
                            (actual, expected))

    def test_reuse(self):
        result = subprocess.run(
            [ROOT / "bin/mojj", "run", "-"], cwd=EXAMPLE.parent, input=program(),
            capture_output=True, text=True, timeout=1800,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        outputs = [ast.literal_eval(line) for line in result.stdout.splitlines()]
        width = len(reference(*FIRST))
        self.assertEqual(len(outputs), width * len(CASES))
        for i, (x, y) in enumerate(CASES):
            with self.subTest(case=i):
                values = outputs[i * width:(i + 1) * width]
                for actual, expected in zip(values, reference(x, y)):
                    self.check_value(actual, expected)
                residuals = values[3]
                self.assertLessEqual(abs(math.fsum(residuals)), 1e-14 * sum(map(abs, y)))
                self.assertLessEqual(abs(math.fsum(a * r for a, r in zip(x, residuals))),
                                     1e-14 * sum(abs(a * b) for a, b in zip(x, y)))
                if np is not None:
                    for ddof in (0, 1):
                        self.check_value(values[4 + ddof], np.cov(x, y, ddof=ddof)[0, 1])
        self.assertEqual(outputs[:width], outputs[2 * width:3 * width])


if __name__ == "__main__":
    unittest.main()
