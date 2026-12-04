"""Checks executable poems, operation counts, analytical integrals and capped exits."""
from math import exp, pi, sin
from pathlib import Path
import explicit
import poem_eval
from rules import Interval, vocabulary

HERE = Path(__file__).resolve().parent
ARMS = [(poem_eval.read, (HERE / "adapt.mojj").read_text()),
        (explicit.read, (HERE / "split.mojj").read_text())]


def trial(reader, source, f, root, cap):
    words, trace = vocabulary(f, cap)
    result = reader(source, words)(root)
    assert trace.evaluations == 9 * len(trace.visits)
    return result, trace


def main():
    cases = [
        ("square", lambda x: x*x, Interval(0, 1, 1e-8), 12, 1/3, False),
        ("sine", sin, Interval(0, pi, 1e-8), 12, 2, False),
        ("exponential", lambda x: exp(-30*x), Interval(0, 1, 1e-8), 15, (1-exp(-30))/30, False),
        ("capped exponential", lambda x: exp(-30*x), Interval(0, 1, 1e-7), 2, (1-exp(-30))/30, True),
    ]
    for name, f, root, cap, ref, capped in cases:
        a, b = [trial(read, source, f, root, cap) for read, source in ARMS]
        value, trace = a
        assert a == b and value.hex() == b[0].hex(), name
        assert bool(trace.capped) == capped
        if not capped:
            assert abs(value-ref) <= root.tol
        if name == "exponential":
            assert len(set(trace.leaf_depths)) > 1
            for read, source in ARMS:
                changed, changed_trace = trial(read, source.replace("plus", "minus"), f, root, cap)
                assert changed != value and changed_trace == trace
        print(f"{name}: nodes={len(trace.visits)} evals={trace.evaluations} "
              f"leaf depths={min(trace.leaf_depths)}..{max(trace.leaf_depths)} "
              f"capped={trace.capped} absolute error={abs(value-ref):.3g}")


if __name__ == "__main__":
    main()
