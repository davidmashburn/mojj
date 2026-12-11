"""Measure matched setup costs for the differentiated and authored slopes."""

import argparse
import csv
import math
from pathlib import Path
import subprocess
import sys
import tempfile
from time import perf_counter_ns


PHRASES = {"derived": "(square of sin) derivative", "authored": "((2&*) of sin) times cos"}
ROOT = Path(__file__).resolve().parents[3]
DRIVER = """from mojj import Expr
from std.math import sin
from std.sys import argv
from std.testing import assert_true

def main() raises:
    var x = Float64(argv()[1])
    var result = Expr["PHRASE"].apply(x)
    assert_true(abs(result - sin(2.0 * x)) <= 2e-15)
"""


def build(directory, phrase):
    source = directory / "slope.mojo"
    executable = directory / "slope"
    source.write_text(DRIVER.replace("PHRASE", phrase))
    command = ["pixi", "run", "--frozen", "mojo", "build", "--fp-mode", "contract=off",
               "-I", "src", str(source), "-o", str(executable)]
    start = perf_counter_ns()
    subprocess.run(command, cwd=ROOT, stdout=sys.stderr, check=True)
    elapsed = perf_counter_ns() - start
    subprocess.run([str(executable), "0.4375"], check=True)
    executable.unlink()
    return elapsed


def prepare(phrase, calls):
    import mojj

    # The public scalar binder requires a derivative node in either source.
    source = f"(identity derivative) times ({phrase})"
    slope = mojj.prepare(source)
    for i in range(257):
        x = (i - 96) / 64
        actual = slope(x)
        if not math.isfinite(actual) or abs(actual - math.sin(2 * x)) > 2e-15:
            raise ValueError("Prepared control differs from the analytic slope")
    start = perf_counter_ns()
    for _ in range(calls):
        mojj.prepare(source)
    return perf_counter_ns() - start


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("phase", choices=["build", "prepare"])
    parser.add_argument("--pairs", type=int, default=4)
    parser.add_argument("--calls", type=int, default=2048)
    args = parser.parse_args()
    if min(args.pairs, args.calls) < 1:
        parser.error("counts must be positive")
    writer = csv.writer(sys.stdout, lineterminator="\n")
    writer.writerow(["phase", "pair", "position", "arm", "calls", "total_ns"])
    with tempfile.TemporaryDirectory() as scratch:
        for pair in range(args.pairs):
            names = list(PHRASES)
            for position, name in enumerate(reversed(names) if pair % 2 else names):
                if args.phase == "build":
                    calls = 1
                    elapsed = build(Path(scratch), PHRASES[name])
                else:
                    calls = args.calls
                    elapsed = prepare(PHRASES[name], calls)
                writer.writerow([args.phase, pair, position, name, calls, elapsed])


if __name__ == "__main__":
    main()
