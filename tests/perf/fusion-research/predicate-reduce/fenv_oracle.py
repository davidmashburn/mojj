"""Observe the pinned NumPy ufuncs at the Python boundary using the C fixture."""

import ctypes
import sys

import numpy as np


def main():
    assert np.__version__ == "2.5.5"
    env = ctypes.CDLL(sys.argv[1])
    special = np.array([0x7FF0000000000003, 0xFFF0000000000005], dtype=np.uint64).view(np.float64)
    normal = np.array([-4.0])
    empty = np.array([], dtype=np.float64)
    checks = 0
    for mode in ("raise", "ignore"):
        with np.errstate(all=mode):
            for f, masks in ((np.isfinite, ([False, False], [True], [])),
                             (np.isinf, ([False, False], [False], [])),
                             (np.isnan, ([True, True], [False], [])),
                             (np.signbit, ([False, True], [True], []))):
                for prior in (0, 1):
                    for y, expected in zip((special, normal, empty), masks, strict=True):
                        env.prepare_invalid(prior)
                        value = f(y)
                        observed = env.read_invalid()
                        assert value.tolist() == expected
                        if not prior:
                            assert observed == 0
                        print(f.__name__, mode, y.size, prior, observed, sep=",")
                        checks += 1
    env.prepare_invalid(0)
    assert checks == 48


if __name__ == "__main__":
    main()
