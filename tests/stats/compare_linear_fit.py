"""Optional rank and prediction checks. Run with NumPy, SciPy and Pixi available.

    uv run --no-project --with numpy --with scipy python tests/stats/compare_linear_fit.py
"""

import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

import numpy as np
import scipy.linalg


HERE = Path(__file__).resolve().parent
SEED = 20270101
TOLERANCE = 1e-12


def cases():
    rng = np.random.default_rng(SEED)
    for m, n in [(2, 1), (3, 3), (8, 3), (4, 7), (6, 5), (3, 9)]:
        full = min(m, n)
        for rank in sorted({0, 1, full - 1, full}):
            for _ in range(3):
                # Product of two Gaussian factors with a prescribed inner rank.
                x = rng.normal(size=(m, rank)) @ rng.normal(size=(rank, n))
                y = rng.normal(size=m)
                row = rng.normal(size=m) @ x
                yield x, y, row, rank


def reference(x, y, row, rank):
    coef, _, numpy_rank, _ = np.linalg.lstsq(x, y, rcond=TOLERANCE)
    other, _, scipy_rank, _ = scipy.linalg.lstsq(
        x, y, cond=TOLERANCE, lapack_driver="gelsy"
    )
    np.testing.assert_equal([numpy_rank, scipy_rank], [rank, rank])
    # A deficient design can have different but equally valid coefficients.
    np.testing.assert_allclose(x @ coef, x @ other, rtol=1e-10, atol=1e-10)
    np.testing.assert_allclose(row @ coef, row @ other, rtol=1e-10, atol=1e-10)
    m, n = x.shape
    # The first right singular vector outside the row space must be rejected.
    forbidden = np.linalg.svd(x, full_matrices=True)[2][rank].tolist() if rank < n else []
    return (m, n, x.T.ravel().tolist(), y.tolist(), rank, (x @ coef).tolist(),
            row.tolist(), float(row @ coef), forbidden, TOLERANCE)


def main():
    # Generate only the call sites, compile once, and discard the numeric fixtures.
    with TemporaryDirectory() as directory:
        path = Path(directory) / "compare.mojo"
        with path.open("w") as source:
            print("from linear_probe import check\n\ndef main() raises:", file=source)
            for count, case in enumerate(cases(), start=1):
                args = [json.dumps(value, allow_nan=False) for value in reference(*case)]
                print(f"    check({count}, {', '.join(args)})", file=source)
        subprocess.run(
            ["pixi", "run", "mojo", "run", "--fp-mode", "contract=off",
             "-I", "src", "-I", str(HERE), str(path)],
            cwd=HERE.parents[1], check=True,
        )
    print(f"PASS {count} linear fits, seed {SEED}, NumPy {np.__version__}, SciPy {scipy.__version__}")


if __name__ == "__main__":
    main()
