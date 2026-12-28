#!/usr/bin/env python3
"""Compare warm public-Expr compilation time and macOS peak RSS for two libraries."""

import argparse
import csv
from datetime import datetime, timezone
from enum import Enum
import hashlib
import json
import math
import os
from pathlib import Path
import platform
import re
import shlex
import subprocess
import time


ROOT = Path(__file__).resolve().parents[3]
MAP_COUNTS = (4, 12, 28)
MAX_LINEAR_MAPS = 14  # Leave room for an outer sum under the 16-level AST limit.
SEEDS = (3, -5)
FLAGS = ["--fp-mode", "contract=off"]
MOJO = ["pixi", "run", "--locked", "mojo"]
CACHE_POLICY = (
    "Fresh separate MODULAR_CACHE_DIR per arm; one untimed shallow build/run per arm, "
    "then reuse those caches for all measured builds. No OS caches are purged."
)


class Arm(str, Enum):
    BEFORE = "before"
    AFTER = "after"


class Case(str, Enum):
    SHALLOW = "shallow"
    MAP = "map"
    SUM = "sum"
    SHARED = "shared"


def specifications(case):
    """Each tuple is (map count, whether to append a sum in execution order)."""
    if case == Case.SHALLOW:
        return [(1, False), (1, True)]
    if case == Case.SHARED:
        return [(64, True)]
    return [(count, case == Case.SUM) for count in MAP_COUNTS]


def map_phrase(count):
    if count <= MAX_LINEAR_MAPS:
        return " of ".join(["halve"] * count)
    middle = count // 2
    return f"({map_phrase(middle)}) of ({map_phrase(count - middle)})"


def source_for(case):
    lines = [
        "from std.collections import List",
        "from std.sys import argv",
        "from mojj import Expr, Noun",
        "",
        "def main() raises:",
        "    var seed = Float64(Int(argv()[1]))",
        "    var data = Noun(List[Float64]([seed, seed * 2.0, seed * 4.0]))",
    ]
    for index, (count, reduced) in enumerate(specifications(case)):
        phrase = ("sum of " if reduced else "") + map_phrase(count)
        if case == Case.SHARED:
            phrase = "modifier twice f is f of f\nsum of (halve" + " twice" * (count.bit_length() - 1) + ")"
        assert len(phrase.encode("ascii")) <= 512, phrase
        result = f"result{index}"
        lines.append(f"    var {result} = Expr[{json.dumps(phrase)}].monad(data)")
        values = (f"{result}.as_float()" if reduced else
                  ", ".join(f"{result}.float_values[{lane}]" for lane in range(3)))
        lines.append(f'    print({count}, {values}, sep=",")')
    return "\n".join(lines) + "\n"


def fingerprint(root):
    paths = sorted(root.rglob("*.mojo"))
    package = root / "mojj.mojoc"
    if package.is_file():
        paths.append(package)
    return {str(path.relative_to(root)): hashlib.sha256(path.read_bytes()).hexdigest()
            for path in paths}


def check_result(binary, case, stem):
    for seed in SEEDS:
        result = subprocess.check_output([str(binary), str(seed)], text=True, cwd=ROOT)
        stem.with_name(stem.name + f".seed-{seed}.stdout").write_text(result)
        rows = list(csv.reader(result.splitlines()))
        specs = specifications(case)
        if len(rows) != len(specs):
            raise ValueError(f"{binary}: expected {len(specs)} result rows, got {rows!r}")
        for row, (count, reduced) in zip(rows, specs):
            expected = [float(count)] + ([7.0 * seed / 2**count] if reduced else
                                        [seed * scale / 2**count for scale in (1, 2, 4)])
            actual = [float(value) for value in row]
            if (len(actual) != len(expected) or
                not all(math.isclose(a, b, rel_tol=1e-12, abs_tol=0.0)
                        for a, b in zip(actual, expected))):
                raise ValueError(f"{binary}: got {actual!r}, expected {expected!r}")


def compile_case(include, source, stem, cache, dry_run):
    command = ["/usr/bin/time", "-l", *MOJO, "build", *FLAGS,
               "-I", str(include), str(source), "-o", str(stem)]
    if dry_run:
        print(shlex.join([f"MODULAR_CACHE_DIR={cache}", *command]))
        return None
    log = stem.with_suffix(".build.log")
    started = time.perf_counter()
    with log.open("w") as handle:
        subprocess.run(command, cwd=ROOT, env={**os.environ, "MODULAR_CACHE_DIR": str(cache)},
                       stdout=handle, stderr=subprocess.STDOUT, check=True)
    elapsed = time.perf_counter() - started
    match = re.search(r"^\s*(\d+)\s+maximum resident set size\s*$",
                      log.read_text(), re.MULTILINE)
    if match is None:
        raise ValueError(f"Missing macOS peak RSS in {log}")
    return elapsed, int(match.group(1))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--before", required=True, type=Path, help="baseline source/package include root")
    parser.add_argument("--after", required=True, type=Path, help="candidate source/package include root")
    parser.add_argument("--output", required=True, type=Path, help="new measurement CSV path")
    parser.add_argument("--pairs", type=int, default=3)
    parser.add_argument("--case", action="append", choices=[case.value for case in Case],
                        help="repeat to select batches; default: shallow, map, sum, shared")
    parser.add_argument("--dry-run", action="store_true", help="write sources and print builds; run no commands")
    args = parser.parse_args()
    if args.pairs < 1:
        parser.error("--pairs must be positive")
    if not args.dry_run and platform.system() != "Darwin":
        parser.error("measurement requires macOS /usr/bin/time -l (RSS is recorded in bytes)")
    includes = {Arm.BEFORE: args.before.resolve(), Arm.AFTER: args.after.resolve()}
    for include in includes.values():
        if not ((include / "mojj").is_dir() or (include / "mojj.mojoc").is_file()):
            parser.error(f"expected mojj/ or mojj.mojoc under {include}")
    output = args.output.resolve()
    work = output.with_suffix(".artifacts")
    if output.exists() or work.exists():
        parser.error(f"refusing to overwrite existing {output} or {work}")
    cases = list(dict.fromkeys(Case(value) for value in args.case)) if args.case else list(Case)
    work.mkdir(parents=True)
    sources = {}
    for case in dict.fromkeys([Case.SHALLOW, *cases]):
        source = work / f"{case.value}.mojo"
        source.write_text(source_for(case))
        sources[case] = source
    hashes = {arm.value: fingerprint(include) for arm, include in includes.items()}
    metadata = {
        "captured_utc": datetime.now(timezone.utc).isoformat(),
        "platform": platform.platform(), "cache_policy": CACHE_POLICY,
        "include_roots": {arm.value: str(include) for arm, include in includes.items()},
        "input_hashes": hashes, "flags": FLAGS, "pairs": args.pairs,
        "cases": [case.value for case in cases], "phrases": {case.value: specifications(case) for case in cases},
        "runtime_seeds": list(SEEDS), "dry_run": args.dry_run,
    }
    if not args.dry_run:
        metadata["mojo"] = subprocess.check_output([*MOJO, "--version"], cwd=ROOT, text=True).strip()
    manifest = work / "manifest.json"
    manifest.write_text(json.dumps(metadata, indent=2) + "\n")
    print(CACHE_POLICY)
    caches = {arm: work / f"cache-{arm.value}" for arm in Arm}
    for arm in Arm:
        if not args.dry_run:
            caches[arm].mkdir()
        stem = work / f"warmup-{arm.value}"
        compile_case(includes[arm], sources[Case.SHALLOW], stem, caches[arm], args.dry_run)
        if not args.dry_run:
            check_result(stem, Case.SHALLOW, stem)
    fields = ["pair", "position", "case", "arm", "wall_seconds", "peak_rss_bytes"]
    with output.open("w", newline="") if not args.dry_run else open(os.devnull, "w") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields)
        writer.writeheader()
        for pair in range(1, args.pairs + 1):
            order = list(Arm) if pair % 2 else list(reversed(list(Arm)))
            for case in cases:
                for position, arm in enumerate(order, 1):
                    stem = work / f"pair-{pair}-{case.value}-{arm.value}"
                    sample = compile_case(includes[arm], sources[case], stem, caches[arm], args.dry_run)
                    if sample is not None:
                        check_result(stem, case, stem)
                        writer.writerow(dict(pair=pair, position=position, case=case.value,
                                             arm=arm.value, wall_seconds=f"{sample[0]:.6f}",
                                             peak_rss_bytes=sample[1]))
                        handle.flush()
    if not args.dry_run:
        metadata["inputs_unchanged"] = all(fingerprint(include) == hashes[arm.value]
                                           for arm, include in includes.items())
        manifest.write_text(json.dumps(metadata, indent=2) + "\n")
        if not metadata["inputs_unchanged"]:
            raise ValueError(f"Include roots changed during measurement; discard {output}")
    print(f"Sources and manifest: {work}")
    if not args.dry_run:
        print(f"Measurements: {output}")


if __name__ == "__main__":
    main()
