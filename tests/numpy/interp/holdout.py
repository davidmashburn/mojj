"""Compare compiled differential.mojo runners to NumPy 2.5.5.

From the repository root, use the pinned oracle Python for the last command.
    pixi run mojo build -I src tests/numpy/interp/differential.mojo -o /tmp/interp-default
    pixi run mojo build --fp-mode contract=off -I src tests/numpy/interp/differential.mojo -o /tmp/interp-strict
    python tests/numpy/interp/holdout.py /tmp/interp-default /tmp/interp-strict
"""

import subprocess
import sys

import numpy as np


def cases():
    rng = np.random.default_rng(349106)
    maximum = np.finfo(np.float64).max
    denorm = np.nextafter(0.0, 1.0)
    specials = np.array([0, 1 << 63, 1, (1 << 63) + 1, 0x7ff0000000000000,
                         0xfff0000000000000, 0x7ff123456789abcd, 0xfff8abcdef123456,
                         0xffefffffffffffff, 0x7fefffffffffffff], dtype=np.uint64).view(np.float64)
    for knots in [[1.], [-0., 0.], [1., 1., 2., 2., 3.], [-np.inf, np.inf],
                  [-np.inf, -maximum, -denorm, -0., 0., denorm, maximum, np.inf],
                  [0., 2 * denorm, 7 * denorm], [0., 1., 2., 3.]]:
        xp = np.array(knots)
        for fp in (np.arange(len(xp), dtype=float), np.full(len(xp), np.inf),
                   np.arange(len(xp), dtype=float) * maximum, rng.choice(specials, len(xp))):
            x = np.concatenate((xp, np.nextafter(xp, np.inf), np.nextafter(xp, -np.inf), specials))
            for queries in (np.array(-0.), specials[-3].reshape(()), np.empty((2, 0, 7)), x,
                            x[::-1].copy(), np.resize(x, (2, 3, len(x)))):
                yield queries, xp, fp, None, None
                yield queries, xp, fp, -0.0, np.inf
    for n in [1, 2, 3, 4, 5, 8, 9, 16, 17, 127, 128, 257, 2049]:
        for _ in range(20):
            xp = np.cumsum(rng.uniform(.2, 2., n))
            fp = rng.normal(size=n)
            q = rng.uniform(xp[0] - 1, xp[-1] + 1, (3, 7))
            yield q, xp, fp, float(rng.normal()), None
            yield q.reshape(-1)[0], xp, fp, None, float(rng.normal())
            xp = np.sort(rng.integers(-8, 9, n)).astype(np.float64)
            yield rng.permutation(xp), xp, rng.bit_generator.random_raw(n).view(np.float64), None, None
            raw = rng.bit_generator.random_raw(n).view(np.float64)
            xp = np.sort(np.nan_to_num(raw, nan=0., posinf=np.inf, neginf=-np.inf))
            yield rng.bit_generator.random_raw(30).view(np.float64), xp, fp, None, np.nan


def interpolation_probe():
    # These endpoints distinguish a fused interior blend from two roundings.
    x, a, b = map(float.fromhex, ("0x1.5c4ace1aa06e2p-2",
                                  "0x1.0508fc368c462p+1", "-0x1.a44b0765d0f8ap+0"))
    return np.array(x), np.array([0., 1.]), np.array([a, b]), None, None


def portable_cases():
    # Small dyadic slopes and queries make the interpolated arithmetic exact.
    rng = np.random.default_rng(746104)
    for size in (1, 2, 7, 17, 129):
        xp = np.arange(size, dtype=float) * 4
        for _ in range(12):
            fp = rng.integers(-1000, 1001, size).astype(float)
            x = rng.integers(-4, size * 16 + 4, (8, 11)).astype(float) / 4
            yield x, xp, fp, None, None
            yield x.T, xp, fp, -0., np.inf
    # Also check every original query whose answer is a copied endpoint or
    # knot, including duplicate knots, NaNs, signed zeros and infinities.
    for x, xp, fp, left, right in cases():
        keep = np.isnan(x) | (x <= xp[0]) | (x >= xp[-1]) | np.isin(x, xp)
        if keep.all():
            yield x, xp, fp, left, right
        elif keep.any():
            yield x[keep], xp, fp, left, right


def encoded(a):
    return " ".join(map(str, np.ravel(a).view(np.int64)))


def shape(a):
    return " ".join(map(str, np.shape(a)))


def fill(a):
    return "*" if a is None else encoded(a)


def main(runners):
    if np.__version__ != "2.5.5" or not runners:
        raise SystemExit("Use NumPy 2.5.5 and pass at least one compiled runner path")
    records = []
    expected = []
    with np.errstate(all="ignore"):
        probe = interpolation_probe()
        fused = float.fromhex("0x1.93170c2f6ff5dp-1")
        fused_reference = np.interp(*probe) == fused
        suite = cases() if fused_reference else portable_cases()
        for x, xp, fp, left, right in suite:
            records.append("|".join((shape(x), encoded(x), encoded(xp), encoded(fp), fill(left), fill(right))))
            expected.append(np.interp(x, xp, fp, left, right))
        x, xp, fp, left, right = probe
        records.append("|".join((shape(x), encoded(x), encoded(xp), encoded(fp), fill(left), fill(right))))
        expected.append(fused)
    print("NumPy interior blend:", "fused" if fused_reference else "split; using exact portable cases")
    for runner in runners:
        result = subprocess.run([runner], input="\n".join(records)+"\n", text=True,
                                capture_output=True, check=True)
        for i, (line, want) in enumerate(zip(result.stdout.splitlines(), expected, strict=True)):
            dims, values = line.split("|")
            actual = np.array(values.split(), dtype=np.uint64)
            want_bits = np.ravel(want).view(np.uint64)
            nan = np.isnan(np.ravel(want))
            # Arithmetic NaN payloads are implementation-specific. Preserve
            # signaling versus quiet status, as exact knots and NaN queries are copied.
            quiet = np.uint64(1 << 51)
            if (dims != shape(want) or actual.shape != want_bits.shape
                    or not np.array_equal(actual[~nan], want_bits[~nan])
                    or not np.isnan(actual[nan].view(np.float64)).all()
                    or not np.array_equal(actual[nan] & quiet, want_bits[nan] & quiet)):
                raise AssertionError(f"case {i}: {records[i][:600]}\n"
                                     f"actual {actual[:30]}\nexpected {want_bits[:30]}")
        print(f"{runner}: {len(records)} cases, {sum(np.size(a) for a in expected)} Float64 outputs matched")


if __name__ == "__main__":
    main(sys.argv[1:])
