"""Compare complete label images to Mahotas and time the reference and compiled traversal programs."""
import argparse
import csv
import itertools
import random
import subprocess
from pathlib import Path
from time import perf_counter_ns

import mahotas
import numpy as np

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "build/watershed"
SEED = 91027


def arguments(heights, markers):
    return [*map(str, heights.shape), *map(str, heights.flat), *map(str, markers.flat)]


def invoke(arm, args):
    result = subprocess.run([OUT / arm, *args], check=True, capture_output=True, text=True)
    return [int(x) for x in result.stdout.split()]


def images(shape, heights, markers):
    return np.array(heights, dtype=np.uint8).reshape(shape), np.array(markers, dtype=np.int64).reshape(shape)


def cases():
    yield images((1, 4), [1, 0, 0, 1], [7, 0, 0, 3])
    yield images((1, 5), [0]*5, [9, 0, 0, 0, 3])
    yield images((3, 1), [0]*3, [2**53+1, 0, 2**53+3])
    yield images((1, 1), [255], [2**63-1])
    # Every ordered placement of two distinct labels on every binary 2x2 surface.
    for heights in itertools.product(range(2), repeat=4):
        for a, b in itertools.permutations(range(4), 2):
            markers = [0]*4
            markers[a], markers[b] = 17, 4
            yield images((2, 2), heights, markers)
    rng = np.random.default_rng(SEED)
    for dims in [(1, 19), (17, 1), (2, 7), (7, 2), (5, 6), (9, 8)]:
        n = int(np.prod(dims))
        for ceiling in (1, 3, 256):
            for count in (1, 2, n//2, n):
                heights = rng.integers(ceiling, size=dims, dtype=np.uint8)
                markers = np.zeros(dims, dtype=np.int64)
                markers.flat[rng.choice(n, size=count, replace=False)] = rng.choice([2, 8, 99], size=count)
                yield heights, markers


def verify(heights, markers, arms=("phrase", "heap", "watershed", "policy_watershed")):
    expected = mahotas.cwatershed(heights, markers)
    for arm in arms:
        observed = invoke(arm, arguments(heights, markers))
        if observed != expected.ravel().tolist():
            raise AssertionError((arm, heights, markers, observed, expected))
    return expected


def verify_distance(heights, markers):
    seeds = (markers != 0).astype(np.int64)
    rows, cols = np.indices(seeds.shape)
    expected = np.minimum.reduce([abs(rows - r) + abs(cols - c) + 1
                                  for r, c in zip(*np.nonzero(seeds))])
    for arm in ("distance", "policy_distance"):
        if invoke(arm, arguments(heights, seeds)) != expected.ravel().tolist():
            raise AssertionError((arm, heights, seeds, expected))


def sample(arm, heights, markers, args, reps, expected):
    if arm == "mahotas":
        mahotas.cwatershed(heights, markers)
        sink = 0
        start = perf_counter_ns()
        for r in range(reps):
            labels = mahotas.cwatershed(heights, markers)
            sink += int(labels.flat[r % labels.size])
        elapsed = perf_counter_ns() - start
    else:
        elapsed, sink = invoke(arm, [*args, str(reps)])
    if sink != sum(int(expected.flat[r % expected.size]) for r in range(reps)):
        raise AssertionError((arm, "incorrect timed sink", sink))
    return elapsed


def benchmark():
    rng = np.random.default_rng(SEED)
    order = random.Random(SEED)
    with (OUT / "timings.csv").open("w") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(["side", "surface", "block", "arm", "repetitions", "elapsed_ns"])
        for side, surface in [(8, "random"), (16, "random"), (32, "random"),
                              (64, "random"), (128, "random"), (128, "plateau")]:
            heights = rng.integers(256, size=(side, side), dtype=np.uint8)
            if surface == "plateau":
                heights.fill(0)
            markers = np.zeros_like(heights, dtype=np.int64)
            markers.flat[[0, markers.size//2, markers.size-1]] = [1, 2, 3]
            arms = ["heap", "watershed", "policy_watershed"]
            if side <= 32:
                arms.append("phrase")
            expected = verify(heights, markers, arms)
            args = arguments(heights, markers)
            arms.append("mahotas")
            reps = {arm: max(1, min(10000, 20_000_000 // max(1, sample(arm, heights, markers, args, 1, expected))))
                    for arm in arms}
            for block in range(5):
                order.shuffle(arms)
                for arm in arms:
                    elapsed = sample(arm, heights, markers, args, reps[arm], expected)
                    writer.writerow([side, surface, block, arm, reps[arm], elapsed])
            stream.flush()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--time", action="store_true")
    options = parser.parse_args()
    if (mahotas.__version__, np.__version__) != ("1.4.19", "2.5.5"):
        raise SystemExit("install mahotas==1.4.19 and numpy==2.5.5")
    count = pixels = 0
    for heights, markers in cases():
        verify(heights, markers)
        verify_distance(heights, markers)
        high_first = mahotas.cwatershed(255 - heights, markers)
        if invoke("policy_high_first", arguments(heights, markers)) != high_first.ravel().tolist():
            raise AssertionError(("policy_high_first", heights, markers, high_first))
        count += 1
        pixels += heights.size
    print(f"All four watershed arms matched Mahotas on {pixels} labels across {count} images. High-first and both distance arms matched their references on every image.", flush=True)
    if options.time:
        benchmark()
        print(OUT / "timings.csv")
