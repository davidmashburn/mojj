#!/usr/bin/env python3
"""Disposable, serial, hosted Linux experiment. No downloads or source edits."""
import argparse
from collections import defaultdict
import csv
import ctypes
from datetime import datetime, timezone
from enum import StrEnum
import hashlib
import io
import json
import math
import os
from pathlib import Path
import platform
import random
import runpy
import statistics
import subprocess
import tarfile
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
BASE = "50433693590f5101e653906567758e1f9bbbac25"
BROADCAST_BASE = "9d4f9eaf52830304157ebb3dedccef3d9259914e"
PAIRS = 8
MIN_BLOCK_NS = 100_000
FIELDS = ("experiment", "case", "shape", "n", "block", "position", "arm", "reps", "ns", "sink", "wanted")
PREDICATE_SHAPES = ((1, 7, 1), (33, 1021, 1), (1, 262147, 3), (1, 4095, 1024))
PREDICATE_CASES = ("f_any_none", "f_all_true", "f_count_all", "f_any_first", "f_any_last",
                   "f_any_mixed", "i_all_sign", "i_count_constant", "b_any_constant")
DENSE_SHAPES = ((32, 32, 32), (40, 40, 40), (128, 128, 128), (128, 32, 64))


class Experiment(StrEnum):
    PREDICATE = "predicate-axis"
    BROADCAST = "broadcast"
    DENSE = "packaged-matmul"


class Verdict(StrEnum):
    WIN = "practical-win-on-this-host"
    REGRESSION = "practical-regression-on-this-host"
    INCONCLUSIVE = "inconclusive"
    UNPAIRED = "unpaired-no-provider"


ARMS = {Experiment.PREDICATE: ("separate", "composed"),
        Experiment.BROADCAST: ("baseline", "coalesced"),
        Experiment.DENSE: ("native", "openblas")}


def rows(text):
    return list(csv.DictReader(io.StringIO(text)))


def checked_number(value):
    result = float(value)
    if not math.isfinite(result):
        raise ValueError("nonfinite measurement or sink")
    return result


def validate(samples, expected, solo_dense=False):
    """Reject missing cells, blocks, arms, duplicates, bad clocks and sinks."""
    pairs = defaultdict(dict)
    for row in samples:
        experiment = Experiment(row["experiment"])
        cell = (experiment, row["case"], row["shape"])
        if cell not in expected:
            raise ValueError(f"unexpected cell {cell}")
        key = (*cell, int(row["block"]))
        arm = row["arm"]
        if arm not in ARMS[experiment] or arm in pairs[key]:
            raise ValueError(f"invalid or duplicate arm {key}: {arm}")
        if int(row["n"]) != expected[cell] or int(row["reps"]) <= 0 or int(row["ns"]) <= 0:
            raise ValueError(f"invalid dimensions, repetitions or clock: {key}")
        if checked_number(row["sink"]) != checked_number(row["wanted"]):
            raise ValueError(f"sink check failed: {key}")
        pairs[key][arm] = row
    found = {key[:3] for key in pairs}
    if found != set(expected):
        raise ValueError(f"missing cells: {set(expected) - found}")
    for cell in expected:
        blocks = {key[3] for key in pairs if key[:3] == cell}
        if blocks != set(range(PAIRS)):
            raise ValueError(f"missing or unexpected blocks: {cell}, {blocks}")
        arms = ARMS[cell[0]][:1] if solo_dense and cell[0] == Experiment.DENSE else ARMS[cell[0]]
        for block in blocks:
            entries = pairs[*cell, block]
            if set(entries) != set(arms):
                raise ValueError(f"incomplete pair: {cell}, {block}")
            if {int(row["position"]) for row in entries.values()} != set(range(len(arms))):
                raise ValueError("invalid within-pair order")
            if cell[0] != Experiment.PREDICATE and len(entries) == 2:
                a, b = entries.values()
                if a["reps"] != b["reps"] or a["sink"] != b["sink"]:
                    raise ValueError("pair input/repetition/sink mismatch")
    return pairs


def summarize(pairs):
    cells = defaultdict(list)
    for key, entries in pairs.items():
        cells[key[:3]].append((key[3], entries))
    output = []
    for cell, blocks in sorted(cells.items()):
        control, candidate = ARMS[cell[0]]
        item = dict(zip(("experiment", "case", "shape"), cell))
        item["pairs"] = len(blocks)
        if candidate not in blocks[0][1]:
            item["verdict"] = Verdict.UNPAIRED
            output.append(item)
            continue
        ratios, by_order, ns = [], defaultdict(list), []
        for _, entries in sorted(blocks):
            a, b = entries[control], entries[candidate]
            ratio = (int(a["ns"]) / int(a["reps"])) / (int(b["ns"]) / int(b["reps"]))
            ratios.append(ratio)
            by_order[int(a["position"])].append(ratio)
            ns.extend((int(a["ns"]), int(b["ns"])))
        med = statistics.median(ratios)
        quartiles = statistics.quantiles(ratios, n=4, method="inclusive")
        spread = (quartiles[2] - quartiles[0]) / med
        order_medians = {str(k): statistics.median(v) for k, v in by_order.items()}
        usable = len(ratios) >= 7 and min(ns) >= MIN_BLOCK_NS and spread <= 0.25 and len(by_order) == 2
        verdict = Verdict.INCONCLUSIVE
        if usable and med >= 1.10 and sum(r >= 1.05 for r in ratios) >= 7 and min(order_medians.values()) >= 1.05:
            verdict = Verdict.WIN
        elif usable and med <= 1 / 1.10 and sum(r <= 1 / 1.05 for r in ratios) >= 7 and max(order_medians.values()) <= 1 / 1.05:
            verdict = Verdict.REGRESSION
        item.update(verdict=verdict, paired_control_over_candidate=ratios,
                    median_ratio=med, min_ratio=min(ratios), max_ratio=max(ratios),
                    relative_iqr=spread, order_medians=order_medians, min_block_ns=min(ns))
        output.append(item)
    return output


def find_openblas(package_path=None):
    """Require LP64 OpenBLAS with a queryable thread count."""
    try:
        probe = subprocess.run(["/sbin/ldconfig", "-p"], capture_output=True, text=True, check=True)
    except (OSError, subprocess.CalledProcessError) as exc:
        return dict(path=None, reason=f"OpenBLAS discovery unavailable: {exc}; no installation attempted", rejected=[])
    paths = sorted({line.split("=>", 1)[1].strip() for line in probe.stdout.splitlines()
                    if "libopenblas.so" in line and "=>" in line})
    if package_path:
        paths.append(package_path)
    rejected = []
    for path in paths:
        try:
            lib = ctypes.CDLL(path)
            lib.openblas_get_config.restype = ctypes.c_char_p
            config = lib.openblas_get_config().decode()
            if "OpenBLAS" not in config:
                raise ValueError("library does not identify itself as OpenBLAS")
            if "USE64BITINT" in config:
                raise ValueError("ILP64 is outside this trial")
            lib.cblas_dgemm
            lib.openblas_get_num_threads.restype = ctypes.c_int
            threads = lib.openblas_get_num_threads()
            if threads != 1:
                raise ValueError(f"actual OpenBLAS thread count {threads}, requires 1")
            resolved = Path(path).resolve()
            return dict(path=str(resolved), config=config, actual_threads=threads,
                        sha256=hashlib.sha256(resolved.read_bytes()).hexdigest(), rejected=rejected)
        except (AttributeError, OSError, ValueError) as exc:
            rejected.append(dict(path=path, reason=str(exc)))
    return dict(path=None, reason="No eligible single-threaded LP64 OpenBLAS", rejected=rejected)


def broadcast_cases():
    shapes = runpy.run_path(str(ROOT / "tests/perf/broadcast/compare.py"))["CASES"]
    selected = {"outer", "alternating", "padded", "same"}
    return [(name, left, right, op) for name, left, right in shapes
            if name in selected for op in ("add", "log")]


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--output", type=Path, required=True)
    args = cli.parse_args()
    if platform.system() != "Linux" or platform.machine() != "x86_64":
        raise SystemExit("Native x86-64 Linux only; do not collect M4 timings")
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    deadline = time.monotonic() + 660
    env = dict(os.environ, MODULAR_TELEMETRY_ENABLED="0", OPENBLAS_NUM_THREADS="1", OMP_NUM_THREADS="1", MKL_NUM_THREADS="1",
               BLIS_NUM_THREADS="1", NUMEXPR_NUM_THREADS="1")
    os.environ.update({k: env[k] for k in env if k.endswith("NUM_THREADS")})
    commands = []

    def command(argv, name, limit=100, timed=False):
        remaining = deadline - time.monotonic()
        if remaining <= 1:
            raise TimeoutError("11-minute experiment budget exhausted")
        argv = [str(v) for v in argv]
        if timed:
            argv = ["/usr/bin/time", "-v", "-o", str(out / f"{name}.resources.txt"), *argv]
        commands.append(dict(name=name, argv=argv))
        (out / "commands.json").write_text(json.dumps(commands, indent=2) + "\n")
        with (out / f"{name}.stdout").open("w") as stdout, (out / f"{name}.stderr").open("w") as stderr:
            subprocess.run(argv, cwd=ROOT, env=env, stdout=stdout, stderr=stderr,
                           timeout=min(limit, remaining), check=True)
        return (out / f"{name}.stdout").read_text()

    # Record host/revision/toolchain even if a later build or probe fails.
    head = command(["git", "rev-parse", "HEAD"], "head").strip()
    command(["git", "merge-base", "--is-ancestor", BASE, head], "base-check")
    if command(["git", "diff", BASE, "--", "src", "pixi.toml", "pixi.lock"], "source-base-check"):
        raise ValueError("Library/toolchain differs from 5043369; use an isolated experiment branch")
    metadata = dict(captured_at=datetime.now(timezone.utc).isoformat(), head=head, base=BASE,
                    architecture=platform.machine(), platform=platform.platform(),
                    host_class="standard GitHub-hosted ubuntu-24.04 VM" if env.get("GITHUB_ACTIONS") else "non-GitHub local Linux; inspect virtualization",
                    dedicated_bare_metal=False if env.get("GITHUB_ACTIONS") else None,
                    github={k: env.get(k) for k in ("GITHUB_RUN_ID", "GITHUB_RUN_ATTEMPT", "GITHUB_SHA", "RUNNER_OS", "RUNNER_ARCH", "ImageOS", "ImageVersion")},
                    thread_environment={k: env[k] for k in env if k.endswith("NUM_THREADS")},
                    fp_mode="contract=off", pairs=PAIRS, seed=47,
                    modular_telemetry_enabled=env["MODULAR_TELEMETRY_ENABLED"],
                    allocation_measurement="not measured: existing interposer is Darwin-only",
                    memory_measurement="GNU time -v: peak whole-process RSS/page faults, not per-call allocations or per-arm peaks")
    metadata["mojo"] = command(["mojo", "--version"], "mojo-version").strip()
    metadata["pixi"] = command(["pixi", "--version"], "pixi-version").strip()
    metadata["dirty_status"] = command(["git", "status", "--short"], "dirty-status")
    metadata["lscpu"] = command(["lscpu", "--json"], "lscpu")
    command(["uname", "-a"], "uname")
    command(["sh", "-c", "systemd-detect-virt || true"], "virtualization")
    for filename in ("/proc/cpuinfo", "/proc/meminfo", "/proc/self/status", "/proc/loadavg"):
        (out / (Path(filename).name + ".txt")).write_text(Path(filename).read_text())
    command(["python3", "-m", "unittest", "discover", "-s", str(HERE), "-p", "test_*.py"], "driver-tests")
    metadata["openblas"] = find_openblas(env.get("MOJJ_TRIAL_OPENBLAS"))
    (out / "m4-reference.json").write_bytes((HERE / "m4-reference.json").read_bytes())
    source_paths = [ROOT / "pixi.toml", ROOT / "pixi.lock", *sorted(HERE.glob("*.*")),
                    *sorted((ROOT / "src/mojj").glob("*.mojo")),
                    *sorted((ROOT / "tests/perf/fusion-research/predicate-axis").glob("*.mojo")),
                    ROOT / "tests/perf/broadcast/trial.mojo", ROOT / "tests/perf/broadcast/compare.py",
                    ROOT / "tests/perf/dense/dispatch-matmul/trial.mojo"]
    metadata["source_sha256"] = {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest() for p in source_paths if p.is_file()}
    (out / "environment.json").write_text(json.dumps(metadata, indent=2) + "\n")
    build = out / "build"
    build.mkdir()
    archive = subprocess.check_output(["git", "archive", BROADCAST_BASE, "src"], cwd=ROOT, timeout=15)
    (out / "broadcast-baseline.tar").write_bytes(archive)
    old = build / "historical-source"
    old.mkdir()
    with tarfile.open(fileobj=io.BytesIO(archive)) as bundle:
        bundle.extractall(old, filter="data")
    # One package plus three small programs; serial and each separately bounded.
    command(["mojo", "precompile", "src/mojj", "-o", build / "mojj.mojoc"], "package", limit=180, timed=True)
    metadata["package_sha256"] = hashlib.sha256((build / "mojj.mojoc").read_bytes()).hexdigest()
    (out / "environment.json").write_text(json.dumps(metadata, indent=2) + "\n")
    axis = ROOT / "tests/perf/fusion-research/predicate-axis"
    flags = ["mojo", "build", "--fp-mode", "contract=off"]
    command([*flags, "-I", "src", "-I", axis, HERE / "predicate.mojo", "-o", build / "predicate"], "build-predicate", limit=140, timed=True)
    for label, include in (("baseline", old / "src"), ("coalesced", ROOT / "src")):
        command([*flags, "-I", include, HERE / "broadcast.mojo", "-o", build / label], f"build-broadcast-{label}", limit=100, timed=True)
    command([*flags, "-I", build, HERE / "dense.mojo", "-o", build / "dense"], "build-dense", limit=100, timed=True)
    for binary in ("predicate", "baseline", "coalesced", "dense"):
        command(["ldd", build / binary], f"linked-{binary}")
    command([build / "predicate", "check"], "check-predicate", timed=True)
    path = metadata["openblas"]["path"] or "none"
    command([build / "dense", 3, 5, 4, path, "check"], "check-dense", timed=True)
    samples, expected = [], {}

    def append(experiment, case, shape, n, block, position, arm, reps, ns, sink, wanted):
        samples.append(dict(zip(FIELDS, (experiment, case, shape, n, block, position, arm, reps, ns, sink, wanted))))
        expected[experiment, case, shape] = n
        # Flush every observation. A timeout retains partial, explicitly incomplete data.
        with (out / "samples.csv").open("w", newline="") as stream:
            writer = csv.DictWriter(stream, FIELDS)
            writer.writeheader()
            writer.writerows(samples)

    result = rows(command([build / "predicate"], "predicate-raw", timed=True))
    for index, row in enumerate(result):
        shape = tuple(int(row[k]) for k in ("outer", "extent", "inner"))
        if shape not in PREDICATE_SHAPES or row["case"] not in PREDICATE_CASES:
            raise ValueError("unexpected predicate scenario")
        append(Experiment.PREDICATE, row["case"], "x".join(map(str, shape)), math.prod(shape),
               row["block"], index % 2, row["arm"], row["reps"], row["ns"], row["sink"], row["wanted"])
    for shape in PREDICATE_SHAPES:
        for case in PREDICATE_CASES:
            expected[Experiment.PREDICATE, case, "x".join(map(str, shape))] = math.prod(shape)
    cases = broadcast_cases()
    reps_by_case = {}

    def broadcast(label, a, b, reps, seed, op, name):
        text = command([build / label, ",".join(map(str, a)), ",".join(map(str, b)), reps, seed, op], name, timed=True)
        fields = text.splitlines()[-1].split()
        if len(fields) != 2 or int(fields[0]) <= 0:
            raise ValueError("invalid broadcast timing")
        checked_number(fields[1])
        return fields

    for name, a, b, op in cases:
        # Independent warmups and calibration are retained but excluded from ratios.
        probe = [broadcast(label, a, b, 4, 47, op, f"cal-{name}-{op}-{label}") for label in ARMS[Experiment.BROADCAST]]
        reps_by_case[name, op] = max(4, min(10000, int(4 * 5_000_000 / max(int(x[0]) for x in probe))))
    rng = random.Random(47)
    for block in range(PAIRS):
        rng.shuffle(cases)
        for name, a, b, op in cases:
            rank = max(len(a), len(b))
            atoms = math.prod(max(x, y) for x, y in zip((1,) * (rank - len(a)) + a, (1,) * (rank - len(b)) + b))
            shape = f"{','.join(map(str, a))}|{','.join(map(str, b))}"
            order = ARMS[Experiment.BROADCAST][::(-1 if block % 2 else 1)]
            pair = [broadcast(label, a, b, reps_by_case[name, op], 47 + block, op,
                              f"broadcast-{name}-{op}-{block}-{label}") for label in order]
            if pair[0][1] != pair[1][1]:
                raise ValueError("broadcast sink mismatch")
            for position, (label, (ns, sink)) in enumerate(zip(order, pair)):
                append(Experiment.BROADCAST, f"{name}-{op}", shape, atoms, block, position, label,
                       reps_by_case[name, op], ns, sink, pair[0][1])
    for m, k, n in DENSE_SHAPES:
        shape = f"{m}x{k}x{n}"
        expected[Experiment.DENSE, "matmul", shape] = m * k * n
        result = rows(command([build / "dense", m, k, n, path], f"dense-{shape}", timed=True))
        arms = 2 if path != "none" else 1
        for index, row in enumerate(result):
            append(Experiment.DENSE, "matmul", shape, m * k * n, row["block"], index % arms,
                   row["arm"], row["reps"], row["ns"], row["sink"], row["wanted"])
    pairs = validate(samples, expected, solo_dense=path == "none")
    summary = summarize(pairs)
    (out / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    (out / "COMPLETE.json").write_text(json.dumps(dict(cells=len(expected), observations=len(samples),
                                                       paired_blocks=sum(len(v) == 2 for v in pairs.values()),
                                                       completed_at=datetime.now(timezone.utc).isoformat()), indent=2) + "\n")
    print(f"Completed {len(expected)} cells; {len(samples)} observations. See {out}/summary.json")


if __name__ == "__main__":
    main()
