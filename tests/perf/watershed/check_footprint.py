"""Compile the footprint poem, verify full labels, and optionally time paired runs.

Run with the pinned Mahotas/NumPy environment documented in this directory.
Generated sources, executables, CSV samples and the JSON report stay in build.
"""

import argparse
import csv
import hashlib
import heapq
import json
import platform
import random
import statistics
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

import mahotas
import numpy as np

from check import OUT, ROOT, SEED, arguments, cases, images, invoke
from check_worklist import binding, build as build_worklist

sys.path.insert(0, str(ROOT / "bin"))
from mojj_frontier import FrontierRules

HERE = Path(__file__).resolve().parent
EXAMPLE = ROOT / "examples/algorithms/footprint-watershed.mojj"
WORKLIST = ROOT / "examples/algorithms/worklist-watershed.mojj"
FOOTPRINTS = {
    "cross": np.array([[0, 1, 0], [1, 0, 1], [0, 1, 0]], dtype=bool),
    "full": np.ones((3, 3), dtype=bool),
    "rectangle": np.array([[0, 1, 0], [0, 1, 0], [1, 0, 1],
                           [0, 1, 0], [0, 1, 0]], dtype=bool),
    "directed": np.array([[0, 0, 0, 0, 0], [0, 0, 0, 1, 1],
                          [0, 0, 1, 0, 0]], dtype=bool),
}
POEM_ARMS = {name: f"footprint-{name}" for name in FOOTPRINTS}
WORKLIST_ARM = "footprint-worklist"
BUCKET_ARM = "footprint-bucket"


def compile_source(source, arm):
    generated = OUT / f"{arm}.mojo"
    generated.write_text(source + "\n" + (HERE / "driver.mojo.in").read_text())
    log = OUT / f"{arm}-build.log"
    with log.open("w") as stream:
        result = subprocess.run(
            ["pixi", "run", "--locked", "mojo", "build", "-I", "src",
             "-I", str(HERE), str(generated), "-o", str(OUT / arm)],
            cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT,
        )
    if result.returncode:
        raise RuntimeError(f"{arm} compilation failed; see {log}")


def footprint_phrase(footprint):
    return " ".join([*map(str, footprint.shape), "reshape",
                     *(str(int(value)) for value in footprint.flat)])


def build_poem(program, name, footprint):
    # Compile the actual named rules and final sentence, substituting only the
    # input images and the footprint noun. Do not replace the poem with a call
    # to a separately handwritten watershed implementation.
    lines = [line.strip() for line in program.splitlines()
             if line.strip() and not line.lstrip().startswith("#")]
    if [binding(line)[0] for line in lines[:2]] != ["surface", "markers"]:
        raise ValueError("expected surface and markers as the first poem bindings")
    rules = FrontierRules()
    source = '''from mojj import Expr, Noun
from mojj._session import Session, assign_phrase, evaluate
from mojj._footprint_flood import footprint_flood

comptime Height = Int

def flood(heights: List[Int], seeds: List[Int], width: Int) raises -> List[Int]:
    var env = Session()
    var dims = List[Int]([len(heights) // width, width])
    env.assign("surface", Noun(heights).with_shape(dims))
    env.assign("markers", Noun(seeds).with_shape(dims))
'''
    footprints = 0
    for line in lines[2:-1]:
        target, phrase = binding(line)
        if target == "footprint":
            phrase = footprint_phrase(footprint)
            footprints += 1
        if not rules.define(target, phrase):
            source += (f"    _ = assign_phrase[{json.dumps(phrase)}]"
                       f"(env, {json.dumps(target)})\n")
    if footprints != 1:
        raise ValueError("expected exactly one footprint binding in the poem")
    call = rules.call(lines[-1])
    if call is None:
        raise ValueError("expected the poem to end with its named frontier call")
    source += f"    var result = {call}\n"
    source += '''    if result.dims() != dims or not result.is_int():
        raise Error("footprint poem must produce an integer image of the input shape")
    return result.as_ints()
'''
    compile_source(source, POEM_ARMS[name])


def scalar_flood(surface, markers, footprint):
    """Independent heap oracle: claim on enqueue, own height, stable FIFO ties."""
    labels = markers.copy()
    center = tuple(size // 2 for size in footprint.shape)
    offsets = [(row - center[0], col - center[1])
               for row, col in np.ndindex(footprint.shape)
               if footprint[row, col] and (row, col) != center]
    queue = []
    order = 0
    for row, col in np.ndindex(surface.shape):
        if labels[row, col] != 0:
            heapq.heappush(queue, (int(surface[row, col]), order, row, col))
            order += 1
    while queue:
        _, _, row, col = heapq.heappop(queue)
        for dy, dx in offsets:
            near_row, near_col = row + dy, col + dx
            if not (0 <= near_row < surface.shape[0]
                    and 0 <= near_col < surface.shape[1]):
                continue
            if labels[near_row, near_col] == 0:
                labels[near_row, near_col] = labels[row, col]
                heapq.heappush(queue, (int(surface[near_row, near_col]), order,
                                       near_row, near_col))
                order += 1
    return labels


def reference_cases():
    yield from cases()
    # Interior seeds expose the zeros that a directed footprint cannot reach.
    yield images((3, 7), list(range(21)), [0] * 11 + [5] + [0] * 9)
    yield images((5, 7), [0] * 35, [0] * 17 + [11] + [0] * 17)


def verify():
    report = {name: {"images": 0, "labels": 0, "mahotas_labels": 0,
                     "unreachable_labels": 0, "different_from_cross": 0}
              for name in FOOTPRINTS}
    for surface, markers in reference_cases():
        cross = scalar_flood(surface, markers, FOOTPRINTS["cross"])
        for name, footprint in FOOTPRINTS.items():
            expected = scalar_flood(surface, markers, footprint)
            observed = invoke(POEM_ARMS[name], arguments(surface, markers))
            if observed != expected.ravel().tolist():
                raise AssertionError((name, surface, markers, observed, expected))
            reference = mahotas.cwatershed(surface, markers, Bc=footprint)
            reached = expected != 0
            # Mahotas 1.4.19 allocates its result without initializing cells
            # unreachable from the markers. Compare only reached cells to it,
            # while the scalar-oracle comparison above covers the full image.
            # https://github.com/luispedro/mahotas/blob/v1.4.19/mahotas/_morph.cpp#L552-L637
            if not np.array_equal(reference[reached], expected[reached]):
                raise AssertionError(("mahotas", name, surface, markers,
                                      reference[reached], expected[reached]))
            entry = report[name]
            entry["images"] += 1
            entry["labels"] += surface.size
            entry["mahotas_labels"] += int(np.count_nonzero(reached))
            entry["unreachable_labels"] += int(np.count_nonzero(~reached))
            entry["different_from_cross"] += int(not np.array_equal(expected, cross))
    for name in FOOTPRINTS.keys() - {"cross"}:
        if not report[name]["different_from_cross"]:
            raise AssertionError(f"the corpus must distinguish {name} from cross")
    if not report["directed"]["unreachable_labels"]:
        raise AssertionError("the corpus must test directed unreachable cells")
    return report


def timed_sample(arm, args, repetitions, expected):
    elapsed, sink = invoke(arm, [*args, str(repetitions)])
    expected_sink = sum(int(expected.flat[r % expected.size])
                        for r in range(repetitions))
    if sink != expected_sink:
        raise AssertionError((arm, "incorrect timed sink", sink, expected_sink))
    return elapsed, sink


def build_baselines():
    build_worklist(WORKLIST.read_text(), WORKLIST_ARM)
    compile_source('''from phrase_flood import watershed as flood
comptime Height = UInt8
''', BUCKET_ARM)


def benchmark(blocks, target_ms):
    # Common four-neighbor contract for all three arms. Each block pairs the
    # same image/markers, with shuffled arm order to reduce ordering effects.
    rng = np.random.default_rng(SEED)
    order = random.Random(SEED)
    arms = [WORKLIST_ARM, BUCKET_ARM, POEM_ARMS["cross"]]
    summaries = []
    path = OUT / "footprint-timings.csv"
    with path.open("w") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(["side", "surface", "block", "arm", "repetitions",
                         "elapsed_ns", "ns_per_call", "sink"])
        for side in (8, 16, 32):
            for surface_name in ("varied", "plateau"):
                surface = rng.integers(256, size=(side, side), dtype=np.uint8)
                if surface_name == "plateau":
                    surface.fill(0)
                markers = np.zeros_like(surface, dtype=np.int64)
                markers.flat[[0, markers.size // 2, markers.size - 1]] = [1, 2, 3]
                expected = scalar_flood(surface, markers, FOOTPRINTS["cross"])
                if not np.array_equal(expected, mahotas.cwatershed(surface, markers)):
                    raise AssertionError(("timing reference", side, surface_name))
                args = arguments(surface, markers)
                for arm in arms:
                    if invoke(arm, args) != expected.ravel().tolist():
                        raise AssertionError(("timing labels", arm, side, surface_name))
                repetitions = {}
                for arm in arms:
                    elapsed, _ = timed_sample(arm, args, 1, expected)
                    repetitions[arm] = max(1, min(10000, int(target_ms * 1e6)
                                                  // max(1, elapsed)))
                samples = {arm: [] for arm in arms}
                for block in range(blocks):
                    order.shuffle(arms)
                    for arm in arms:
                        reps = repetitions[arm]
                        elapsed, sink = timed_sample(arm, args, reps, expected)
                        per_call = elapsed / reps
                        samples[arm].append(per_call)
                        writer.writerow([side, surface_name, block, arm, reps,
                                         elapsed, per_call, sink])
                    stream.flush()
                medians = {arm: statistics.median(values)
                           for arm, values in samples.items()}
                ratios = {
                    "worklist_over_poem": statistics.median(
                        old / poem for old, poem in zip(samples[WORKLIST_ARM],
                                                       samples[POEM_ARMS["cross"]])),
                    "poem_over_bucket": statistics.median(
                        poem / bucket for poem, bucket in zip(samples[POEM_ARMS["cross"]],
                                                              samples[BUCKET_ARM])),
                }
                summaries.append({"side": side, "surface": surface_name,
                                  "median_ns_per_call": medians,
                                  "min_ns_per_call": {arm: min(values)
                                                      for arm, values in samples.items()},
                                  "max_ns_per_call": {arm: max(values)
                                                      for arm, values in samples.items()},
                                  "paired_median_ratios": ratios})
                print(f"{side}x{side} {surface_name}: worklist "
                      f"{medians[WORKLIST_ARM] / 1e6:.3f} ms, bucket "
                      f"{medians[BUCKET_ARM] / 1e6:.3f} ms, poem "
                      f"{medians[POEM_ARMS['cross']] / 1e6:.3f} ms", flush=True)
    return {"blocks": blocks, "target_ms": target_ms, "csv": str(path),
            "workloads": summaries}


def metadata(program):
    sources = [EXAMPLE, WORKLIST, Path(__file__).resolve(),
               ROOT / "bin/mojj_frontier.py", ROOT / "src/mojj/_footprint_flood.mojo",
               ROOT / "src/mojj/_byte_frontier.mojo", HERE / "phrase_flood.mojo",
               HERE / "driver.mojo.in"]
    return {
        "captured_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "seed": SEED,
        "python": sys.version,
        "mahotas": mahotas.__version__,
        "numpy": np.__version__,
        "platform": platform.platform(),
        "mojo": subprocess.check_output(["pixi", "run", "--locked", "mojo", "--version"],
                                        cwd=ROOT, text=True).strip(),
        "revision": subprocess.check_output(["git", "rev-parse", "HEAD"],
                                            cwd=ROOT, text=True).strip(),
        "working_changes": subprocess.check_output(["git", "status", "--short"],
                                                   cwd=ROOT, text=True).splitlines(),
        "poem_sha256": hashlib.sha256(program.encode()).hexdigest(),
        "source_sha256": {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest()
                          for path in sources},
        "footprints": {name: mask.astype(int).tolist()
                       for name, mask in FOOTPRINTS.items()},
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--time", action="store_true")
    parser.add_argument("--blocks", type=int, default=5)
    parser.add_argument("--target-ms", type=float, default=20)
    options = parser.parse_args()
    if options.blocks < 1 or options.target_ms <= 0:
        parser.error("blocks and target-ms must be positive")
    if (mahotas.__version__, np.__version__) != ("1.4.19", "2.5.5"):
        raise SystemExit("install mahotas==1.4.19 and numpy==2.5.5")
    OUT.mkdir(parents=True, exist_ok=True)
    program = EXAMPLE.read_text()
    for name, footprint in FOOTPRINTS.items():
        build_poem(program, name, footprint)
    if options.time:
        build_baselines()
    report = {"environment": metadata(program), "verification": verify()}
    for name, entry in report["verification"].items():
        print(f"{name}: all {entry['labels']} labels matched the scalar oracle on "
              f"{entry['images']} images; {entry['mahotas_labels']} reached labels "
              f"also matched Mahotas; {entry['unreachable_labels']} unreachable labels.",
              flush=True)
    if options.time:
        report["timing"] = benchmark(options.blocks, options.target_ms)
    path = OUT / "footprint-report.json"
    path.write_text(json.dumps(report, indent=2) + "\n")
    print(path, flush=True)


if __name__ == "__main__":
    main()
