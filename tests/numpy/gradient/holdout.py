"""Compare compiled differential.mojo runners to the pinned NumPy oracle.

From the repository root, using the oracle Python for the last command:
    pixi run mojo build -I src tests/numpy/gradient/differential.mojo -o /tmp/gradient-default
    pixi run mojo build --fp-mode contract=off -I src tests/numpy/gradient/differential.mojo -o /tmp/gradient-strict
    python tests/numpy/gradient/holdout.py /tmp/gradient-default /tmp/gradient-strict
"""

import subprocess
import sys

import numpy as np


def cases():
    rng = np.random.default_rng(17041981)
    scalar_steps = [1.0, -2.0, 1.0 / 3.0, 0.0, -0.0, np.inf, -np.inf, np.nan,
                    np.nextafter(0.0, 1.0), np.finfo(np.float64).max]
    exotic = np.array([0, 1 << 63, 1, (1 << 63) + 1, 0x7ff0000000000000,
                       0xfff0000000000000, 0x7ff0000000000042,
                       0x7ff8000000000017, 0x7fefffffffffffff], dtype=np.uint64)
    for n in [2, 3, 4, 7, 17, 128, 257]:
        values = [
            rng.normal(size=n),
            2.0**50 + rng.integers(-5, 5, n) * 0.25,
            np.ldexp(rng.uniform(-1, 1, n), rng.integers(-1022, 1024, n)),
            rng.choice(exotic, n).view(np.float64),
        ]
        regular = np.arange(n, dtype=np.float64) * -0.25
        almost = regular.copy()
        almost[-1] = np.nextafter(almost[-1], np.inf)
        spacings = [*map(np.float64, scalar_steps), regular, almost, np.resize([-0.0, 0.0], n),
                    np.cumsum(rng.integers(-4, 5, n)).astype(np.float64),
                    rng.choice(exotic, n).view(np.float64)]
        for y in values:
            for step in spacings:
                yield y, step
    for _ in range(256):
        n = int(rng.integers(3, 40))
        y = rng.normal(size=n)
        yield y, rng.uniform(-1, 1, n).cumsum()
        yield rng.bit_generator.random_raw(n).view(np.float64), rng.normal(size=n)
        yield y, rng.bit_generator.random_raw(n).view(np.float64)


def encoded(a):
    return " ".join(map(str, np.atleast_1d(a).view(np.int64)))


def main(runners):
    if np.__version__ != "2.5.5" or not runners:
        raise SystemExit("Use NumPy 2.5.5 and pass compiled differential.mojo runner paths")
    expected = []
    records = []
    with np.errstate(all="ignore"):
        for y, step in cases():
            for order in (1, 2):
                if len(y) <= order:
                    continue
                records.append(f"{order}|{encoded(y)}|{encoded(step)}")
                expected.append(np.gradient(y, step, edge_order=order))
    for runner in runners:
        output = subprocess.run([runner], input="\n".join(records)+"\n", text=True,
                                capture_output=True, check=True).stdout.splitlines()
        for i, (line, want) in enumerate(zip(output, expected, strict=True)):
            actual = np.asarray(line.split(), dtype=np.uint64)
            nan = np.isnan(want)
            if (actual.shape != want.shape
                    or not np.array_equal(actual[~nan], want.view(np.uint64)[~nan])
                    or not np.isnan(actual[nan].view(np.float64)).all()
                    or not ((actual[nan] & np.uint64(1 << 51)) != 0).all()):
                raise AssertionError(f"case {i}: {records[i]}\nactual {actual}\n"
                                     f"expected {want.view(np.uint64)}")
        print(f"{runner}: {len(records)} cases, {sum(map(len, expected))} Float64 outputs matched")


if __name__ == "__main__":
    main(sys.argv[1:])
