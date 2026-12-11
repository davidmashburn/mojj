"""Build the local Mojo caller and check pinned SciPy plus exact witnesses."""

from dataclasses import dataclass
from datetime import datetime, timezone
from enum import Enum
from fractions import Fraction as Q
import hashlib
import json
import math
from pathlib import Path
import platform
import random
import subprocess
import sys
import tempfile
import warnings

import numpy as np
import scipy
from scipy.integrate import simpson
from scipy.integrate import _quadrature


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
NUMPY_VERSION = "2.5.5"
SCIPY_VERSION = "1.18.0"
TINY = float.fromhex("0x0.0000000000001p-1022")
MAX = sys.float_info.max
SEED = 181017


class Comparison(str, Enum):
    PARITY = "scipy-parity"
    EXACT = "exact-only-numerical-limit"
    REJECT = "contract-rejection"


class Status(str, Enum):
    OK = "ok"
    ERROR = "error"


@dataclass
class Case:
    name: str
    x: np.ndarray
    y: np.ndarray
    comparison: Comparison
    error: str | None = None
    polynomial: tuple[int, ...] | None = None


def case(name, x, y, *, comparison=Comparison.PARITY, error=None, polynomial=None):
    return Case(name, np.array(x, dtype=np.float64), np.array(y, dtype=np.float64),
                Comparison.REJECT if error else comparison, error, polynomial)


def integral(coefficients, lo, hi):
    """Analytic antiderivative of coefficients in ascending powers."""
    return sum((c * (hi ** (i + 1) - lo ** (i + 1)) / (i + 1)
                for i, c in enumerate(coefficients)), Q(0))


def interpolant_terms(nodes, values, lo, hi):
    """Integrate generic Lagrange basis polynomials using rational arithmetic.

    This does not reuse the Mojo spacing-weight or SciPy correction formulas.
    Keeping each weighted ordinate gives a conditioning scale for error gates.
    """
    terms = []
    for j, (node, value) in enumerate(zip(nodes, values, strict=True)):
        coefficients = [Q(1)]
        denominator = Q(1)
        for k, other in enumerate(nodes):
            if j == k:
                continue
            multiplied = [Q(0)] * (len(coefficients) + 1)
            for i, coefficient in enumerate(coefficients):
                multiplied[i] -= other * coefficient
                multiplied[i + 1] += coefficient
            coefficients = multiplied
            denominator *= node - other
        terms.append(value * integral(coefficients, lo, hi) / denominator)
    return terms


def quadrature(x, y):
    """Exact piecewise-quadratic integral, with a final partial interval if even."""
    x, y = list(map(Q, x)), list(map(Q, y))
    if len(x) == 1:
        return Q(0), Q(0)
    if len(x) == 2:
        terms = [(x[1] - x[0]) * value / 2 for value in y]
    else:
        terms = []
        for i in range(0, len(x) - 2, 2):
            terms.extend(interpolant_terms(x[i:i + 3], y[i:i + 3], x[i], x[i + 2]))
        if len(x) % 2 == 0:
            terms.extend(interpolant_terms(x[-3:], y[-3:], x[-2], x[-1]))
    return sum(terms, Q(0)), sum(map(abs, terms), Q(0))


def quadrature_budget(magnitude):
    # Work from the exact scale: cancellation can keep the answer finite
    # even when the sum of absolute weighted terms exceeds Float64.MAX.
    if not magnitude:
        return 32 * TINY
    exponent = magnitude.numerator.bit_length() - magnitude.denominator.bit_length()
    if magnitude < Q(2) ** exponent:
        exponent -= 1
    return math.ldexp(32.0, max(-1074, exponent - 52))


def analytic(c):
    if len(c.x) == 1:
        return Q(0)
    return integral(list(map(Q, c.polynomial)), Q(c.x[0]), Q(c.x[-1]))


def fixtures():
    # Synthetic power meter: seconds and watts. The caller retains both nouns.
    x = [0, .125, .5, 1.25, 2, 2.25, 3]
    y = [3, 4, 6, 5, 4, 8, 9]
    yield case("power-odd", x, y)
    yield case("power-even", x[:-1], y[:-1])
    yield case("power-odd-reversed", x[::-1], y[::-1])
    yield case("power-even-reversed", x[-2::-1], y[-2::-1])
    yield case("power-offset", np.array(x) + 2**40, y)
    yield case("power-sign", x, -np.array(y))
    yield case("one", [4], [17])
    yield case("one-negative-zero", [-0.0], [-0.0])
    for reverse in (False, True):
        xx = [3, -.5] if reverse else [-.5, 3]
        for coefficients in ((3,), (-2, 5)):
            yy = [sum(c * t**i for i, c in enumerate(coefficients)) for t in xx]
            yield case(f"two-{reverse}-{len(coefficients)}", xx, yy, polynomial=coefficients)
    grid = [-1, -.75, 0, .125, .5, 1, 1.75, 2, 2.125]
    for n in range(3, 10):
        for coefficients in ((3,), (-2, 5), (2, -3, 4)):
            for reverse in (False, True):
                xx = grid[:n][::-1] if reverse else grid[:n]
                yy = [sum(c * t**i for i, c in enumerate(coefficients)) for t in xx]
                yield case(f"polynomial-{len(coefficients)-1}-n{n}-{reverse}", xx, yy,
                           polynomial=coefficients)
    yield case("uniform-odd-cubic", range(5), [i**3 for i in range(5)],
               polynomial=(0, 0, 0, 1))
    yield case("uneven-cubic-not-exact", [0, 1, 3], [0, 1, 27])
    rng = random.Random(SEED)
    for n in (3, 4, 5, 6, 9, 10, 17, 18, 33, 34, 127, 128, 255, 256, 257, 258):
        for trial in range(4):
            xx = [Q(-2)]
            for _ in range(n - 1):
                xx.append(xx[-1] + Q(rng.randrange(1, 65), 16))
            yy = [Q(rng.randrange(-128, 129), 8) for _ in xx]
            if trial % 2:
                xx, yy = xx[::-1], yy[::-1]
            yield case(f"random-n{n}-{trial}", xx, yy)
    yield case("cancellation", [0, .25, 1, 1.5, 3], [1e16, -1e16, 1, 1e16, -1e16])
    yield case("signed-zero", [0, .5, 2, 3], [-0.0] * 4)

    # These are checked against exact quadrature, with SciPy's numerical result
    # retained for comparison; extreme finite arithmetic is not a parity claim.
    for n in (3, 4):
        for scale, amplitude in ((1e200, 1.0), (1e-200, 1e200), (1e-308, 1e308)):
            yield case(f"scaled-n{n}-{scale:g}", np.array([0., 1., 3., 4.])[:n] * scale,
                       np.ones(n) * amplitude, comparison=Comparison.EXACT)
    yield case("subnormal-spacing", [0, 16*TINY, 48*TINY], [1, 1, 1],
               comparison=Comparison.EXACT)
    yield case("subnormal-ordinates", [0, 1, 3], [TINY] * 3, comparison=Comparison.EXACT)
    yield case("amplified-subnormal-ordinates", [0, 2**1020, 3*2**1020], [TINY] * 3,
               comparison=Comparison.EXACT)
    yield case("overflowing-conditioning-scale", range(5), [MAX, 0, -MAX, 0, MAX/2],
               comparison=Comparison.EXACT)
    yield case("result-underflow", [0, .25, .5], [TINY] * 3, comparison=Comparison.EXACT)
    yield case("large-two-no-sum-overflow", [0, 1], [MAX, MAX], comparison=Comparison.EXACT)

    yield case("empty", [], [], error="at least one sample")
    for name, xx, yy in (
        ("x-short", [0, 1], [1, 2, 3]), ("x-long", [0, 1, 2, 3], [1, 2, 3]),
        ("empty-x", [], [1]), ("empty-y", [0], []),
        ("one-length-mismatch", [0], [1, 2]),
    ):
        yield case(name, xx, yy, error="one coordinate per sample")
    for name, xx in (
        ("repeat-two", [1, 1]), ("repeat-first", [0, 0, 1]),
        ("repeat-tail", [0, 1, 2, 2]), ("repeat-descending", [3, 2, 2, 0]),
        ("signed-zero-repeat", [-0.0, 0.0, 1]),
        ("nonmonotone", [0, 2, 1]), ("nonmonotone-tail", [0, 1, 2, 1.5]),
        ("offset-collapses-coordinates", np.array([0, .125, .5]) + 2**55),
    ):
        yield case(name, xx, np.ones(len(xx)), error="strictly monotone")
    for n in (1, 2, 3, 4):
        for value in (math.nan, math.inf, -math.inf):
            for coordinates in (False, True):
                xx, yy = np.arange(n, dtype=float), np.ones(n)
                (xx if coordinates else yy)[n // 2] = value
                yield case(f"nonfinite-{n}-{value}-{coordinates}", xx, yy,
                           error="finite coordinates and samples")
    for name, xx, yy, message in (
        ("step-overflow", [-MAX, MAX], [1, 1], "nonfinite quadrature"),
        ("panel-span-overflow", [-MAX, 0, MAX], [1, 1, 1], "nonfinite quadrature"),
        ("ratio-overflow", [0, TINY, 1], [1, 1, 1], "nonfinite quadrature"),
        ("tail-ratio-overflow", [-1, -TINY, 0, 1e308], [1]*4, "nonfinite quadrature"),
        ("scale-underflow-two", [0, TINY], [1, 1], "scale underflow"),
        ("scale-underflow-panel", [0, TINY, 2*TINY], [1]*3, "scale underflow"),
        ("scale-underflow-tail", [0, 8*TINY, 16*TINY, 17*TINY], [1]*4, "scale underflow"),
        ("true-result-overflow", [0, 1, 2], [MAX]*3, "nonfinite quadrature"),
        # The integral is representable, but an individual weighted ordinate is
        # not. No uniform-kernel recovery algorithm is claimed for this trial.
        ("intermediate-overflow-finite-answer", [0, 1, 3], [MAX, MAX/2, -MAX],
         "nonfinite quadrature"),
    ):
        yield case(name, xx, yy, error=message)


def field(values):
    return " ".join(str(int(word)) for word in values.view(np.int64))


def oracle(c):
    with warnings.catch_warnings():
        warnings.simplefilter("ignore", RuntimeWarning)
        try:
            return float(simpson(c.y, x=c.x))
        except (ValueError, IndexError) as error:
            return type(error).__name__


def number(value):
    # JSON has no portable NaN/Infinity numbers.
    return value if math.isfinite(value) else str(value)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run(command, **kwargs):
    result = subprocess.run(command, cwd=ROOT, text=True, capture_output=True,
                            timeout=180, **kwargs)
    if result.returncode:
        raise RuntimeError(f"{command}: exit {result.returncode}\n{result.stdout}\n{result.stderr}")
    return result


def main():
    assert (np.__version__, scipy.__version__) == (NUMPY_VERSION, SCIPY_VERSION)
    cases = list(fixtures())
    assert len({c.name for c in cases}) == len(cases)
    by_name = {c.name: c for c in cases}
    # Literal hand witnesses, independent of both implementations.
    assert quadrature(by_name["power-odd"].x, by_name["power-odd"].y)[0] == Q(677, 36)
    assert quadrature(by_name["power-even"].x, by_name["power-even"].y)[0] == Q(3259, 288)
    assert quadrature([0, 1, 3], [0, 1, 27])[0] == Q(45, 2) != Q(81, 4)
    # Even reversal intentionally moves the corrected interval to the other end.
    forward = quadrature(by_name["power-even"].x, by_name["power-even"].y)[0]
    backward = quadrature(by_name["power-even-reversed"].x, by_name["power-even-reversed"].y)[0]
    assert forward != -backward
    rejected = by_name["intermediate-overflow-finite-answer"]
    assert quadrature(rejected.x, rejected.y)[0] == Q(MAX) * Q(3, 8)
    large = by_name["overflowing-conditioning-scale"]
    assert quadrature(large.x, large.y) == (-Q(MAX)/6, 7*Q(MAX)/6)
    amplified = by_name["amplified-subnormal-ordinates"]
    assert quadrature(amplified.x, amplified.y)[0] == Q(float.fromhex("0x1.8p-53"))
    input_snapshot = [(c.x.tobytes(), c.y.tobytes()) for c in cases]
    references = [oracle(c) for c in cases]
    truths = [None if c.comparison is Comparison.REJECT else quadrature(c.x, c.y) for c in cases]
    for c, truth in zip(cases, truths, strict=True):
        if c.polynomial is not None:
            assert truth[0] == analytic(c), c.name
    payload = "\n".join(field(c.x) + "|" + field(c.y) for c in cases) + "\n"
    builds = []
    with tempfile.TemporaryDirectory(prefix="mojj-nonuniform-simpson-") as scratch:
        for mode, flags in (("default", []), ("contract-off", ["--fp-mode", "contract=off"])):
            binary = Path(scratch) / mode
            command = ["pixi", "run", "--frozen", "mojo", "build", *flags,
                       "-I", "src", str(HERE / "signal.mojo"), "-o", str(binary)]
            build = run(command)
            demo = run([str(binary)])
            answers = run([str(binary), "--replay"], input=payload)
            lines = answers.stdout.splitlines()
            assert len(lines) == len(cases), (mode, len(lines), len(cases), answers.stderr)
            counts = {comparison.value: 0 for comparison in Comparison}
            max_error_fraction = 0.
            special = []
            rejections = []
            for c, line, ref, truth in zip(cases, lines, references, truths, strict=True):
                status, encoded = line.split("|", 1)
                status = Status(status)
                counts[c.comparison.value] += 1
                if c.comparison is Comparison.REJECT:
                    assert status is Status.ERROR and c.error in encoded, (mode, c.name, line)
                    rejections.append(dict(name=c.name, error=encoded, scipy=ref if isinstance(ref, str) else number(ref)))
                    continue
                assert status is Status.OK, (mode, c.name, line)
                actual = np.array([int(encoded)], dtype=np.int64).view(np.float64)[0].item()
                assert math.isfinite(actual), (mode, c.name, actual)
                exact, magnitude = truth
                ideal = float(exact)
                # Absolute error tracks the sum of absolute quadrature terms,
                # rather than a relative error near cancellation or zero.
                budget = quadrature_budget(magnitude)
                assert math.isfinite(budget), (c.name, magnitude)
                error = float(abs(Q(actual) - exact))
                assert error <= budget, (mode, c.name, actual, ideal, error, budget)
                max_error_fraction = max(max_error_fraction, error / budget)
                if c.comparison is Comparison.PARITY:
                    assert isinstance(ref, float) and math.isfinite(ref), (c.name, ref)
                    assert abs(actual - ref) <= budget, (mode, c.name, actual, ref, budget)
                else:
                    special.append(dict(name=c.name, actual=actual, exact_rounded=ideal,
                                        scipy=ref if isinstance(ref, str) else number(ref),
                                        absolute_error=error, budget=budget))
                if c.name in ("subnormal-ordinates", "amplified-subnormal-ordinates"):
                    assert Q(actual) == exact, (mode, c.name, actual, exact)
                if c.name in ("one", "one-negative-zero"):
                    assert int(encoded) == 0, (c.name, encoded)
                if c.name.startswith("power-"):
                    special.append(dict(name=c.name, actual=actual, exact=str(exact), scipy=ref))
            assert input_snapshot == [(c.x.tobytes(), c.y.tobytes()) for c in cases]
            builds.append(dict(mode=mode, cases=len(cases), counts=counts,
                               analytic_polynomial_cases=sum(c.polynomial is not None for c in cases),
                               native_rejection_checks=8, same_noun_operand_control=1,
                               demo=demo.stdout.strip(),
                               compiler_diagnostics=(build.stdout + build.stderr).strip(),
                               max_exact_error_fraction_of_budget=max_error_fraction,
                               numerical_and_caller_results=special, rejections=rejections))
    result = dict(captured_at=datetime.now(timezone.utc).isoformat(),
                  platform=platform.platform(), machine=platform.machine(),
                  git_head=run(["git", "rev-parse", "HEAD"]).stdout.strip(),
                  planning_head=run(["git", "rev-parse", "origin/project-planning"]).stdout.strip(),
                  mojo=run(["pixi", "run", "--frozen", "mojo", "--version"]).stdout.strip(),
                  pixi=run(["pixi", "--version"]).stdout.strip(),
                  python=platform.python_version(), numpy=np.__version__, scipy=scipy.__version__,
                  seed=SEED, sources={str(p.relative_to(ROOT)): sha(p) for p in (
                      HERE / "signal.mojo", HERE / "check.py", ROOT / "pixi.toml",
                      ROOT / "src/mojj/nouns.mojo", ROOT / "src/mojj/_noun_storage.mojo",
                      ROOT / "src/mojj/scipy_simpson.mojo")},
                  scipy_quadrature_sha256=sha(Path(_quadrature.__file__)), builds=builds)
    print(json.dumps(result, indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
