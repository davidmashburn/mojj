"""Find stationary points of a Mojj phrase with SciPy's scalar root solver."""

from math import isclose, pi

import mojj as jj
from scipy.optimize import root_scalar


def main():
    slope = jj.prepare("sin derivative")
    curvature = jj.prepare("sin derivative derivative")

    # SciPy calls both compiled Mojj phrases with scalar trial points.
    stationary = root_scalar(slope, fprime=curvature, x0=1.0, method="newton")
    assert stationary.converged and isclose(stationary.root, pi / 2, abs_tol=1e-12, rel_tol=0)
    assert abs(slope(stationary.root)) < 1e-12

    class OutsideDomain(Exception):
        pass

    def positive_slope(x):
        if x <= 0:
            raise OutsideDomain(x)
        return slope(x)

    try:
        root_scalar(positive_slope, bracket=(-1, 1))
    except OutsideDomain as exc:
        assert exc.args == (-1.0,)
    else:
        raise AssertionError("callback failure did not reach the caller")

    # Reuse the prepared slope after the failed solve on a different bracket.
    second = root_scalar(positive_slope, bracket=(4, 5))
    assert second.converged and isclose(second.root, 3 * pi / 2, abs_tol=2e-12, rel_tol=0)
    print(f"stationary points: {stationary.root:.12f}, {second.root:.12f}")


if __name__ == "__main__":
    main()
