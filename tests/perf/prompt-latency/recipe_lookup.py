#!/usr/bin/env python3
"""Compare recipe-lookup prompt latency using one driver and two include roots."""

import argparse
from contextlib import redirect_stdout
import csv
from enum import Enum
import hashlib
import io
import os
from pathlib import Path
import runpy
import subprocess
import sys
import time


ROOT = Path(__file__).resolve().parents[3]
CACHE_POLICY = "existing shared compiler cache; no purge or warmup; fresh REPL/evaluation cache"
BOOTSTRAP = (
    "from mojj._session import Session, assign_phrase, evaluate, display, validate_name, validate_modifier\n"
    "from mojj._site_worklist import SiteWorklist, frontier_choice\n"
    "from mojj._footprint_flood import footprint_flood, footprint_neighbors\n"
    "from mojj import Noun\nvar env = Session()"
)


class Arm(str, Enum):
    BEFORE = "before"
    AFTER = "after"


class Phase(str, Enum):
    STARTUP = "startup"
    SQUARE_FIRST = "square_first"
    SUM_REFLEX = "sum_reflex"
    SQUARE_SECOND = "square_second"
    RECIPE_HIT = "recipe_hit"
    TOTAL = "to_final_result"


class Status(str, Enum):
    OK = "ok"
    ERROR = "error"


SAMPLES = (
    (Phase.SQUARE_FIRST, "(double of (sum of (times reflex))) 2.0 _3.0", "26.0"),
    (Phase.SUM_REFLEX, "(sum of (plus reflex)) 2.0 _3.0", "-2.0"),
    (Phase.SQUARE_SECOND, "(double of (sum of (times reflex))) 1.0 4.0", "34.0"),
    (Phase.RECIPE_HIT, "(numpy.sqrt of numpy.var) 2.0 4.0", "1.0"),
)
FIELDS = ("pair", "position", "arm", "phase", "elapsed_ns", "status", "expected",
          "actual", "error", "load1", "include_root", "driver_sha256", "cache_policy")


def measure_arm(cli, root, samples, metadata, stream, writer):
    proc = None
    evaluations = {}

    def record(phase, start, status=Status.OK, expected="", actual="", error="", end=None):
        writer.writerow({**metadata, "phase": phase.value,
                         "elapsed_ns": (time.perf_counter_ns() if end is None else end) - start,
                         "status": status.value, "expected": expected,
                         "actual": actual, "error": error,
                         "load1": os.getloadavg()[0]})
        stream.flush()

    def measured(phase, action, expected=None):
        start = time.perf_counter_ns()
        captured = io.StringIO()
        try:
            with redirect_stdout(captured):
                action()
            actual = captured.getvalue().splitlines()
            if actual != ([] if expected is None else [expected]):
                raise RuntimeError(f"{phase.value}: expected {expected!r}, got {actual!r}")
        except Exception as exc:
            record(phase, start, Status.ERROR, expected or "", captured.getvalue(), str(exc))
            raise
        record(phase, start, expected=expected or "", actual="\n".join(actual))

    def startup():
        nonlocal proc
        proc = subprocess.Popen(
            ["mojo", "repl"], cwd=root, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT, text=True, errors="replace",
        )
        cli["exchange"](proc, BOOTSTRAP)

    start = time.perf_counter_ns()
    try:
        measured(Phase.STARTUP, startup)
        for phase, source, expected in samples:
            measured(phase, lambda: cli["prepared_evaluation"](proc, source, evaluations, True), expected)
        end = time.perf_counter_ns()
        try:
            proc.communicate(":quit\n", timeout=30)
            if proc.returncode:
                raise RuntimeError(f"Mojo REPL exited with status {proc.returncode}")
        except Exception as exc:
            record(Phase.TOTAL, start, Status.ERROR, error=str(exc), end=end)
            raise
        record(Phase.TOTAL, start, end=end)
    finally:
        if proc is not None and proc.poll() is None:
            proc.kill()
            proc.communicate()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--before", required=True, type=Path, help="include root containing mojj/")
    parser.add_argument("--after", required=True, type=Path, help="include root containing mojj/")
    parser.add_argument("--driver", type=Path, default=ROOT / "bin/mojj", help="one bin/mojj used for both arms")
    parser.add_argument("--output", required=True, type=Path, help="new raw CSV outside this checkout")
    parser.add_argument("--pairs", type=int, default=2, help="positive even count for balanced AB/BA order (default: 2)")
    parser.add_argument("--omit-hit", action="store_true", help="omit the final positive recipe-match application")
    args = parser.parse_args()
    if args.pairs < 2 or args.pairs % 2:
        parser.error("--pairs must be a positive even number (at least 2)")
    roots = {Arm.BEFORE: args.before.resolve(), Arm.AFTER: args.after.resolve()}
    for root in roots.values():
        if not (root / "mojj").is_dir():
            parser.error(f"include root must contain a mojj/ directory: {root}")
    output = args.output.resolve()
    if output == ROOT or ROOT in output.parents:
        parser.error("--output must be outside this checkout")
    if output.exists():
        parser.error("--output already exists; choose a new CSV to preserve earlier samples")
    driver = args.driver.resolve()
    if not driver.is_file():
        parser.error(f"driver does not exist: {driver}")
    sys.path.insert(0, str(driver.parent))
    cli = runpy.run_path(str(driver))["run"].__globals__
    driver_hash = hashlib.sha256(driver.read_bytes()).hexdigest()
    samples = SAMPLES[:-1] if args.omit_hit else SAMPLES
    output.parent.mkdir(parents=True, exist_ok=True)
    print(CACHE_POLICY, file=sys.stderr)
    print(f"Driver: {driver} (sha256 {driver_hash})", file=sys.stderr)
    with output.open("x", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=FIELDS, lineterminator="\n")
        writer.writeheader()
        for pair in range(1, args.pairs + 1):
            order = (Arm.BEFORE, Arm.AFTER) if pair % 2 else (Arm.AFTER, Arm.BEFORE)
            for position, arm in enumerate(order, 1):
                print(f"Pair {pair}/{args.pairs}, position {position}: {arm.value}", file=sys.stderr, flush=True)
                measure_arm(cli, roots[arm], samples,
                            {"pair": pair, "position": position, "arm": arm.value,
                             "include_root": str(roots[arm]), "driver_sha256": driver_hash,
                             "cache_policy": CACHE_POLICY}, stream, writer)
    print(f"Raw timings: {output}", file=sys.stderr)


if __name__ == "__main__":
    main()
