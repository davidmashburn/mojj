"""Measure preparing a scalar derivative separately from calls to an installed wheel."""

import argparse
import math
from time import perf_counter_ns

import mojj

SOURCE = "(square of sin) derivative"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--calls", type=int, default=2048)
    parser.add_argument("--rounds", type=int, default=7)
    args = parser.parse_args()
    if min(args.calls, args.rounds) < 1:
        parser.error("calls and rounds must be positive")

    points = [(i - 96) / 64 for i in range(257)]
    expected = [math.sin(2 * x) for x in points]
    start = perf_counter_ns()
    slope = mojj.prepare(SOURCE)
    first_prepare = perf_counter_ns() - start
    start = perf_counter_ns()
    first = slope(points[0])
    first_call = perf_counter_ns() - start
    assert abs(first - expected[0]) <= 2e-15

    def prepare_and_call(x):
        return mojj.prepare(SOURCE)(x)

    def hand(x):
        return (2.0 * math.sin(x)) * math.cos(x)

    arms = [("reused", slope), ("reprepared", prepare_and_call), ("hand", hand)]
    for _, evaluate in arms:
        for x, y in zip(points, expected):
            assert abs(evaluate(x) - y) <= 2e-15

    inputs = [points[i % len(points)] for i in range(args.calls)]
    reference = sum(expected[i % len(points)] for i in range(args.calls))
    print("phase,round,calls,total_ns,checksum")
    print(f"first_prepare,0,1,{first_prepare},")
    print(f"first_call,0,1,{first_call},{first}")
    for r in range(args.rounds):
        # Include destruction of each temporary prepared program in this throughput measure.
        start = perf_counter_ns()
        for _ in range(args.calls):
            mojj.prepare(SOURCE)
        elapsed = perf_counter_ns() - start
        print(f"prepare_only,{r},{args.calls},{elapsed},")

        # Rotate order to spread warm-up and transient host effects.
        offset = r % len(arms)
        for name, evaluate in arms[offset:] + arms[:offset]:
            checksum = 0.0
            start = perf_counter_ns()
            for x in inputs:
                checksum += evaluate(x)
            elapsed = perf_counter_ns() - start
            assert abs(checksum - reference) <= 2e-15 * args.calls
            print(f"{name},{r},{args.calls},{elapsed},{checksum}")


if __name__ == "__main__":
    main()
