"""Verify the materialized and composed public phrases against two scalar oracles."""

import itertools
import math
import subprocess
import sys

import numpy as np


def fixtures():
    rng = np.random.default_rng(432951)
    sign = 1 << 63
    exponent = 0x7FF0000000000000
    special = [0, sign, 1, sign + 1, exponent - 1, sign + exponent - 1,
               exponent, sign + exponent, exponent + 1, sign + exponent + 3,
               exponent + (1 << 51) + 35, sign + exponent + (1 << 51) + 6]
    shapes = [(), (0,), (4, 0, 3), (1,) * 64, (1, 0) + (1,) * 62,
              (1,), (3,), (8, 3), (2, 1, 9), (17, 3), (5, 17, 7)]
    for shape, dt, sample in itertools.product(shapes, "fib", range(16)):
        n = math.prod(shape)
        u = rng.bit_generator.random_raw(n)
        if sample == 0:
            u.fill(0)
        elif sample == 1:
            u.fill(sign)
        elif sample == 2:
            u.fill(exponent)
        elif sample <= 5 and n:
            u.fill(exponent - 1)
            u[[0, n // 2, n - 1][sample - 3]] = special[-1]
        elif n:
            for j in range(min(n, len(special))):
                u[(j + sample) % n] = special[(j + sample) % len(special)]
        if dt == "b":
            a = (u & 1).astype(np.bool_).reshape(shape)
            words = a.ravel().astype(np.int64)
        else:
            a = u.view(np.float64 if dt == "f" else np.int64).reshape(shape)
            words = u.view(np.int64)
        expected = []
        for j, classify in enumerate((np.isfinite, np.isinf, np.isnan, np.signbit)):
            bits = [int(w) for w in u]
            if dt == "f":
                magnitude = [w & (sign - 1) for w in bits]
                mask = ([w < exponent for w in magnitude],
                        [w == exponent for w in magnitude],
                        [w > exponent for w in magnitude],
                        [w >= sign for w in bits])[j]
            else:
                mask = [j == 0 or (dt == "i" and j == 3 and w >= sign) for w in bits]
            upstream = classify(a)
            assert upstream.ravel().tolist() == mask
            for reduce, model, prefix in ((np.any, any, "b"), (np.all, all, "b"),
                                          (np.count_nonzero, sum, "i")):
                value = reduce(upstream)
                assert np.asarray(value).dtype == (np.int64 if prefix == "i" else np.bool_)
                assert int(value) == model(mask)
                expected.append(prefix + str(int(value)))
        fields = dt, " ".join(map(str, shape)), " ".join(map(str, words))
        yield "|".join(fields), " ".join(expected)


def main():
    assert np.__version__ == "2.5.5"
    cases = list(fixtures())
    for exe in sys.argv[1:]:
        observed = subprocess.run([exe], input="\n".join(row for row, _ in cases),
                                  text=True, capture_output=True, check=True).stdout.splitlines()
        for i, (actual, (_, expected)) in enumerate(zip(observed, cases, strict=True)):
            assert actual == expected, (exe, i, actual, expected)
        print(f"{exe}: {12 * len(cases)} upstream and independent scalar results, "
              "96 exact diagnostic comparisons")


if __name__ == "__main__":
    main()
