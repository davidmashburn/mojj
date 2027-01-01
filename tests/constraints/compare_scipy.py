"""Cross-check Mojo's final points and signed physical errors against SciPy."""

import itertools
from pathlib import Path
import subprocess

import numpy as np
from scipy.optimize import least_squares


def main():
    output = subprocess.check_output(
        [
            "pixi", "run", "mojo", "run", "--fp-mode", "contract=off",
            "-I", "src", "tests/test_constraints.mojo", "--export",
        ],
        cwd=Path(__file__).resolve().parents[2],
        text=True,
    )
    cases = list(itertools.product((3, 6), (-3, 0, 3)))
    tolerances = np.array([1e-8, 1e-9])
    for line, (x, y) in zip(output.splitlines(), cases, strict=True):
        actual = np.fromstring(line, sep=" ")
        np.testing.assert_array_equal(actual[:2], [x, y])

        def residual(p):
            return np.array([p @ p - 25, p[0] - x]) / tolerances

        def jacobian(p):
            return np.array([2 * p, [1, 0]]) / tolerances[:, None]

        ref = least_squares(
            residual, [3, y], jac=jacobian, ftol=1e-14, xtol=1e-14, gtol=1e-14
        )
        if not ref.success:
            raise RuntimeError(ref.message)
        np.testing.assert_allclose(actual[2:4], ref.x, atol=2e-7, rtol=0)
        np.testing.assert_allclose(actual[4:], ref.fun * tolerances, atol=2e-6, rtol=0)
        print(f"x = {x}, seed (3, {y})  Mojo {actual[2:4]}  SciPy {ref.x}")


if __name__ == "__main__":
    main()
