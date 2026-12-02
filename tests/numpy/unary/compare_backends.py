"""Measure Mojo std.math and Mojj's public unary words against pinned references."""

import io
from pathlib import Path
import subprocess
import tempfile

import numpy as np

from generate import ops  # Also verifies NumPy and SciPy versions.

ROOT = Path(__file__).resolve().parents[3]
SAMPLES = 8192
# Half the inputs range over Float64 bit patterns, the other half over the
# interval containing exp's overflow and underflow boundaries.
PROGRAM = """
from std.math import cos, exp, expm1, log, log1p, sin, sqrt, tanh
from std.memory import bitcast
import mojj as jj

def bits(x: Float64) -> UInt64:
    return bitcast[DType.uint64](x)

def main() raises:
    var state: UInt64 = 18638
    for i in range(SAMPLES):
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        var x = bitcast[DType.float64](state)
        if i % 2 == 1:
            x = (Float64(state) / Float64(UInt64.MAX) - 0.5) * 1492.
        print(bits(x), CALLS, sep=",")
"""


def collect(kind, path):
    calls = []
    for word in ops:
        if kind == "Mojj":
            call = f"jj.{word}(jj.Noun(x)).as_float()"
        elif word == "scipy_special_expit":
            call = "1.0 / (1.0 + exp(-x))"
        elif word == "numpy_absolute":
            call = "abs(x)"
        else:
            call = word.removeprefix("numpy_") + "(x)"
        calls.append(f"bits({call})")
    path.write_text(PROGRAM.replace("SAMPLES", str(SAMPLES)).replace("CALLS", ", ".join(calls)))
    proc = subprocess.run(
        ["pixi", "run", "mojo", "run", "--fp-mode", "contract=off", "-I", "src", str(path)],
        cwd=ROOT, stdout=subprocess.PIPE, check=True,
    )
    return np.loadtxt(io.BytesIO(proc.stdout), delimiter=",", dtype=np.uint64)


def measure(actual, expected):
    e, a = expected.view(np.uint64), actual.view(np.uint64)
    finite = np.isfinite(expected) & np.isfinite(actual) & (expected != 0) & (actual != 0)
    special = ~finite & (a != e) & ~(np.isnan(expected) & np.isnan(actual))
    wrong_sign = finite & (np.signbit(actual) != np.signbit(expected))
    ulps = np.maximum(a[finite], e[finite]) - np.minimum(a[finite], e[finite])
    return int(ulps.max(initial=0)), int((ulps > 4).sum()), int((special | wrong_sign).sum())


def main():
    print("backend,word,max_finite_ulp,above_4_ulp,special_or_sign_mismatches")
    with tempfile.TemporaryDirectory() as folder, np.errstate(all="ignore"):
        for kind in ("std.math", "Mojj"):
            data = collect(kind, Path(folder) / "unary.mojo")
            for index, (word, op) in enumerate(ops.items(), start=1):
                stats = measure(data[:, index].view(np.float64), op(data[:, 0].view(np.float64)))
                print(kind, word, *stats, sep=",")
                if kind == "Mojj":
                    limit = 0 if word in {"numpy_sqrt", "numpy_absolute"} else 4
                    assert stats[0] <= limit and stats[2] == 0, (word, stats)


if __name__ == "__main__":
    main()
