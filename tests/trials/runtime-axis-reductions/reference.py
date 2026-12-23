"""Check just the scalar and Boolean axis decisions against pinned NumPy."""
import numpy as np

WORDS = (
    "sum", "prod", "mean", "min", "max", "var", "std", "all", "any",
    "argmax", "argmin", "count_nonzero", "nanmin", "nanmax", "nansum",
    "nanprod", "nanmean", "ptp",
)


def main():
    assert np.__version__ == "2.5.5"
    for word in WORDS:
        kernel = getattr(np, word)
        for axis in (0, -1):
            try:
                value = kernel(np.array(-0.), axis=axis)
            except np.exceptions.AxisError:
                assert word in {"mean", "var", "std"}
            else:
                assert word not in {"mean", "var", "std"} and np.ndim(value) == 0
        for axis in (False, True):
            try:
                kernel(np.ones((2, 3)), axis=axis)
            except TypeError:
                continue
            raise AssertionError((word, axis))
    print(f"{len(WORDS)} reductions: 36 scalar decisions, 36 Boolean axes rejected")


if __name__ == "__main__":
    main()
