"""Regenerate the small, offline mode and Float64 reference cases."""

import argparse
from pathlib import Path

import numpy as np


def bits(values):
    return "[" + ", ".join(f"0x{v:016x}" for v in values.view(np.uint64)) + "]"


def render():
    rng = np.random.default_rng(9301)
    cases = [
        ("even kernel", [7, 2, -4, 3, 1], [2, -3]),
        ("even first operand", [2, -3], [7, 2, -4, 3, 1]),
        ("equal even lengths", [1, 2, 7, -4], [3, 2, 0, 5]),
        ("unequal odd lengths", [3, 1, 0], [2, 4, 7, -2, 1]),
        ("singleton", [-2], [-0.]),
        ("nonfinite endpoints", [-np.inf, 1, 2, 0, np.nan], [0, 3]),
        ("underflow", [np.nextafter(0., 1.), -0., 1.], [.5]),
    ]
    lines = [
        '"""Generated with NumPy 2.5.5 by generate.py."""',
        "from std.collections import List",
        "from _checks import check, noun",
        "from mojj.numpy_signal import NumpySignalMode, numpy_convolve, numpy_correlate",
        "", "",
        "def oracle() raises:",
    ]
    for width in [11, 12]:
        cases.append((f"ordinary width {width}", rng.normal(size=width+2), rng.normal(size=width)))
    for i, (name, a, v) in enumerate(cases):
        a = np.asarray(a, dtype=np.float64)
        v = np.asarray(v, dtype=np.float64)
        lines.extend([
            f'    # {name}',
            f'    var a{i} = noun({bits(a)}, [{len(a)}])',
            f'    var v{i} = noun({bits(v)}, [{len(v)}])',
        ])
        ordinary = name.startswith("ordinary")
        for f in (np.convolve, np.correlate):
            for mode in (("valid",) if ordinary else ("full", "same", "valid")):
                expected = f(a, v, mode)
                if ordinary:
                    scale = f(abs(a), abs(v), mode)
                    bounds = (2 * min(len(a), len(v)) * np.finfo(float).eps * scale).tolist()
                else:
                    bounds = [0.] * len(expected)
                lines.extend([
                    f'    check("{name} {f.__name__} {mode}",',
                    f'        numpy_{f.__name__}(a{i}, v{i}, NumpySignalMode.{mode.upper()}),',
                    f'        noun({bits(expected)}, [{len(expected)}]), {bounds})',
                ])
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    assert np.__version__ == "2.5.5"
    target = Path(__file__).with_name("oracle.mojo")
    with np.errstate(all="ignore"):
        content = render()
    if args.check:
        if target.read_text() != content:
            raise SystemExit(f"Regenerate {target.name} with the pinned oracle")
    else:
        target.write_text(content)
