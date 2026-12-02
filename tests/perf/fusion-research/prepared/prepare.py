"""Compare the first and repeated preparation of the same phrase after importing Mojj."""
import csv
from pathlib import Path
import subprocess
import sys
from time import perf_counter_ns

from run import SOURCE


def sample(install):
    sys.path.insert(0, str(install))
    import mojj

    assert Path(mojj.__file__).resolve().is_relative_to(install)
    start = perf_counter_ns()
    first = mojj.prepare(SOURCE)
    first_ns = perf_counter_ns() - start
    repeats = 2000
    start = perf_counter_ns()
    for _ in range(repeats):
        last = mojj.prepare(SOURCE)
    elapsed = perf_counter_ns() - start
    assert callable(first) and callable(last)
    print(first_ns, repeats, elapsed)


def main(eager, candidate):
    out = csv.writer(sys.stdout, lineterminator="\n")
    out.writerow(("block", "wheel", "first_ns", "repeats", "total_repeat_ns"))
    wheels = [("eager", eager), ("candidate", candidate)]
    for block in range(7):
        for name, install in wheels:
            output = subprocess.check_output(
                [sys.executable, __file__, "--sample", str(install)], text=True
            )
            out.writerow((block, name, *output.split()))
        wheels.reverse()


if __name__ == "__main__":
    if sys.argv[1] == "--sample":
        sample(Path(sys.argv[2]).resolve())
    else:
        main(Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve())
