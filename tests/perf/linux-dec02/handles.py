#!/usr/bin/env python3
"""Bounded handle-lifetime follow-up; native x64 Linux timing only."""
import argparse
from collections import defaultdict
import csv
import ctypes
from datetime import datetime, timezone
from enum import StrEnum
from functools import lru_cache
import hashlib
import io
from itertools import combinations, permutations
import json
import math
import os
from pathlib import Path
import platform
import signal
import statistics
import subprocess
import time

from run import BASE, DENSE_SHAPES, HERE, MIN_BLOCK_NS, ROOT, Verdict, checked_number


class Arm(StrEnum):
    NATIVE = "native"
    SCOPED = "scoped"
    RETAINED = "retained"


class Phase(StrEnum):
    CHECK = "check"
    CALIBRATION = "calibration"
    SAMPLE = "sample"


ARMS = tuple(Arm)
# Each arm occupies each position four times; every pair has six of each order.
ORDERS = tuple(permutations(ARMS)) * 2
PAIRS = len(ORDERS)
AGREEING_PAIRS = PAIRS - 1
TARGET_NS = 20_000_000
MAX_BLOCK_NS = 250_000_000
MAX_REPS = 140_000
RAW_FIELDS = ("arm", "m", "k", "n", "reps", "variant", "ns", "sink", "wanted", "verified_variants", "actual_threads")
FIELDS = ("phase", "shape", "block", "position", *RAW_FIELDS)
THREAD_ENV = dict(OPENBLAS_NUM_THREADS="1", OMP_NUM_THREADS="1", MKL_NUM_THREADS="1", BLIS_NUM_THREADS="1", NUMEXPR_NUM_THREADS="1")


def write_json(path, obj):
    path.write_text(json.dumps(obj, indent=2) + "\n")


@lru_cache(maxsize=28)
def oracle_values(shape, variant):
    """Independent integer oracle; all inputs/products are exact multiples of 1/256."""
    m, k, n = shape
    a = [(i * 17 + (variant + 1) * 13 + i // 97) % 61 - 30 for i in range(m * k)]
    b = [(i * 17 + (variant + 11) * 13 + i // 97) % 61 - 30 for i in range(k * n)]
    columns = [b[j::n] for j in range(n)]
    return tuple(sum(x * y for x, y in zip(a[i * k:(i + 1) * k], column))
                 for i in range(m) for column in columns)


@lru_cache(maxsize=512)
def oracle_sink(shape, reps, variant):
    values = [oracle_values(shape, v) for v in range(7)]
    count = shape[0] * shape[2]
    return sum(values[(rep + variant) % 7][(rep * 23) % count] for rep in range(reps)) / 256


def observation(text, shape, arm, reps, variant, phase, block=-1, position=-1):
    reader = csv.DictReader(io.StringIO(text))
    records = list(reader)
    if tuple(reader.fieldnames or ()) != RAW_FIELDS or len(records) != 1:
        raise ValueError("one exact-schema observation required")
    row = records[0]
    if set(row) != set(RAW_FIELDS):
        raise ValueError("unexpected observation fields")
    if (Arm(row["arm"]) != arm or tuple(int(row[k]) for k in ("m", "k", "n")) != shape
            or int(row["reps"]) != reps or reps < 7 or reps > MAX_REPS or reps % 7
            or int(row["variant"]) != variant or not 0 <= variant < 7
            or int(row["verified_variants"]) != 7 or int(row["actual_threads"]) != 1):
        raise ValueError("arm/input/validation metadata mismatch")
    ns = int(row["ns"])
    if ns < 0 or (phase == Phase.CHECK) != (ns == 0):
        raise ValueError("invalid clock or check-only timing")
    wanted = oracle_sink(shape, reps, variant)
    if checked_number(row["sink"]) != wanted or checked_number(row["wanted"]) != wanted:
        raise ValueError("changing-input sink differs from independent integer oracle")
    return dict(phase=phase, shape="x".join(map(str, shape)), block=block, position=position, **row)


def validate(samples, repetitions):
    """Exact inventory, calibrated reps, balanced order and independently checked sinks."""
    found = {}
    for row in samples:
        shape = tuple(int(row[k]) for k in ("m", "k", "n"))
        arm, block, position = Arm(row["arm"]), int(row["block"]), int(row["position"])
        if (shape not in DENSE_SHAPES or not 0 <= block < PAIRS or not 0 <= position < 3
                or ORDERS[block][position] != arm or row["phase"] != Phase.SAMPLE
                or row["shape"] != "x".join(map(str, shape))):
            raise ValueError("unexpected cell/block/order")
        key = (shape, block, arm)
        if key in found:
            raise ValueError("duplicate observation")
        stream = io.StringIO()
        writer = csv.DictWriter(stream, RAW_FIELDS)
        writer.writeheader()
        writer.writerow({k: row[k] for k in RAW_FIELDS})
        observation(stream.getvalue(), shape, arm, repetitions[shape, arm], block % 7, Phase.SAMPLE)
        found[key] = row
    expected = {(shape, block, arm) for shape in DENSE_SHAPES for block in range(PAIRS) for arm in ARMS}
    if set(found) != expected:
        raise ValueError("missing observations")
    return found


def summaries(found):
    output = []
    for control, candidate in combinations(ARMS, 2):
        for shape in DENSE_SHAPES:
            ratios, ns, by_order = [], [], defaultdict(list)
            for block in range(PAIRS):
                a, b = found[shape, block, control], found[shape, block, candidate]
                ratio = (int(a["ns"]) / int(a["reps"])) / (int(b["ns"]) / int(b["reps"]))
                ratios.append(ratio)
                by_order[0 if int(a["position"]) < int(b["position"]) else 1].append(ratio)
                ns.extend((int(a["ns"]), int(b["ns"])))
            median = statistics.median(ratios)
            quartiles = statistics.quantiles(ratios, n=4, method="inclusive")
            spread = (quartiles[2] - quartiles[0]) / median
            orders = {str(k): statistics.median(v) for k, v in by_order.items()}
            usable = min(ns) >= MIN_BLOCK_NS and spread <= 0.25 and len(orders) == 2
            verdict = Verdict.INCONCLUSIVE
            if usable and median >= 1.10 and sum(r >= 1.05 for r in ratios) >= AGREEING_PAIRS and min(orders.values()) >= 1.05:
                verdict = Verdict.WIN
            elif usable and median <= 1 / 1.10 and sum(r <= 1 / 1.05 for r in ratios) >= AGREEING_PAIRS and max(orders.values()) <= 1 / 1.05:
                verdict = Verdict.REGRESSION
            output.append(dict(shape="x".join(map(str, shape)), control=control, candidate=candidate,
                               pairs=PAIRS, verdict=verdict, paired_control_over_candidate=ratios,
                               median_ratio=median, min_ratio=min(ratios), max_ratio=max(ratios),
                               relative_iqr=spread, order_medians=orders, min_block_ns=min(ns)))
    return output


def probe_provider(path):
    """Inspect the explicitly extracted package, in the DRIVER process only."""
    resolved = Path(path).resolve(strict=True)
    lib = ctypes.CDLL(str(resolved))
    lib.openblas_get_config.restype = ctypes.c_char_p
    lib.openblas_get_num_threads.restype = ctypes.c_int
    config, threads = lib.openblas_get_config().decode(), lib.openblas_get_num_threads()
    lib.cblas_dgemm
    if not config.startswith("OpenBLAS 0.3.26 ") or "USE64BITINT" in config or threads != 1:
        raise ValueError(f"requires real LP64 OpenBLAS 0.3.26 with one actual thread: {config}, {threads}")
    return dict(path=str(resolved), config=config, actual_threads=threads,
                sha256=hashlib.sha256(resolved.read_bytes()).hexdigest())


def next_reps(reps, ns):
    if reps < 7 or reps > MAX_REPS or reps % 7 or ns <= 0:
        raise ValueError("invalid calibration")
    return max(7, min(MAX_REPS, 7 * math.ceil(reps * TARGET_NS / ns / 7)))


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--output", type=Path, required=True)
    args = cli.parse_args()
    if platform.system() != "Linux" or platform.machine() != "x86_64":
        raise SystemExit("Native x86-64 Linux only; no M4 performance timings")
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    deadline = time.monotonic() + 600
    env = dict(os.environ, **THREAD_ENV, MODULAR_TELEMETRY_ENABLED="0")
    os.environ.update(THREAD_ENV)
    commands, calibration, checks, samples = [], [], [], []

    def command(argv, name, limit=40, timed=False):
        remaining = deadline - time.monotonic()
        if remaining <= 1:
            raise TimeoutError("10-minute handle-study budget exhausted")
        argv = list(map(str, argv))
        if timed:
            argv = ["/usr/bin/time", "-v", "-o", str(out / f"{name}.resources.txt"), *argv]
        commands.append(dict(name=name, argv=argv))
        write_json(out / "commands.json", commands)
        with (out / f"{name}.stdout").open("w") as stdout, (out / f"{name}.stderr").open("w") as stderr:
            with subprocess.Popen(argv, cwd=ROOT, env=env, stdout=stdout, stderr=stderr, start_new_session=True) as proc:
                try:
                    code = proc.wait(timeout=min(limit, remaining))
                except subprocess.TimeoutExpired:
                    os.killpg(proc.pid, signal.SIGKILL)
                    proc.wait()
                    commands[-1]["timeout"] = True
                    write_json(out / "commands.json", commands)
                    raise
        commands[-1]["returncode"] = code
        write_json(out / "commands.json", commands)
        if code:
            raise subprocess.CalledProcessError(code, argv)
        return (out / f"{name}.stdout").read_text()

    def save_samples():
        with (out / "samples.csv").open("w", newline="") as stream:
            writer = csv.DictWriter(stream, FIELDS)
            writer.writeheader()
            writer.writerows(samples)

    try:
        head = command(["git", "rev-parse", "HEAD"], "head").strip()
        command(["git", "merge-base", "--is-ancestor", BASE, head], "base-check")
        if command(["git", "diff", BASE, "--", "src", "pixi.toml", "pixi.lock"], "source-base-check"):
            raise ValueError("library/toolchain must match 5043369 exactly")
        metadata = dict(captured_at=datetime.now(timezone.utc).isoformat(), head=head, base=BASE,
                        seed="df1cd624dd3943628c52a8b18c20d1ab93b74002", architecture=platform.machine(),
                        platform=platform.platform(), thread_environment=THREAD_ENV, fp_mode="contract=off",
                        host_class="standard GitHub-hosted ubuntu-24.04 VM" if env.get("GITHUB_ACTIONS") else "local Linux; inspect virtualization",
                        dedicated_bare_metal=False if env.get("GITHUB_ACTIONS") else None,
                        github={k: env.get(k) for k in ("GITHUB_RUN_ID", "GITHUB_RUN_ATTEMPT", "GITHUB_SHA", "ImageOS", "ImageVersion", "RUNNER_ARCH")},
                        protocol=dict(shapes=DENSE_SHAPES, orders=ORDERS, pairs=PAIRS, target_ns=TARGET_NS,
                                      min_block_ns=MIN_BLOCK_NS, max_block_ns=MAX_BLOCK_NS, max_reps=MAX_REPS,
                                      calibration_attempts=4, separate_process_per_observation=True,
                                      identical_input_prefix=True, identical_repetitions=False,
                                      min_median_ratio=1.10, min_pair_ratio=1.05, agreeing_pairs=AGREEING_PAIRS, max_relative_iqr=0.25),
                        memory_measurement="GNU time -v per process; includes startup/oracles, not allocations or timed-loop peak")
        for label, argv in (("mojo", ["mojo", "--version"]), ("pixi", ["pixi", "--version"]),
                            ("lscpu", ["lscpu", "--json"]), ("dirty_status", ["git", "status", "--short"]),
                            ("virtualization", ["sh", "-c", "systemd-detect-virt || true"])):
            metadata[label] = command(argv, label).strip()
        for filename in ("/proc/cpuinfo", "/proc/meminfo", "/proc/self/status", "/proc/loadavg"):
            (out / (Path(filename).name + ".txt")).write_text(Path(filename).read_text())
        paths = [ROOT / "pixi.toml", ROOT / "pixi.lock", ROOT / ".github/workflows/linux-perf-dec02.yml",
                 *sorted(HERE.glob("*.*")), *sorted((ROOT / "src/mojj").rglob("*.mojo"))]
        metadata["source_sha256"] = {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest() for p in paths if p.is_file()}
        write_json(out / "environment.json", metadata)
        command(["python3", "-m", "unittest", "discover", "-s", HERE, "-p", "test_*.py"], "driver-tests")
        path = env.get("MOJJ_TRIAL_OPENBLAS")
        if not path:
            write_json(out / "SKIPPED.json", dict(reason="No extracted OpenBLAS path; no comparison or COMPLETE marker"))
            return
        metadata["openblas"] = probe_provider(path)
        if env.get("MOJJ_TRIAL_OPENBLAS_PACKAGE_INFO"):
            (out / "openblas-package.txt").write_bytes(Path(env["MOJJ_TRIAL_OPENBLAS_PACKAGE_INFO"]).read_bytes())
        write_json(out / "environment.json", metadata)
        build = out / "build"
        build.mkdir()
        command(["mojo", "precompile", "src/mojj", "-o", build / "mojj.mojoc"], "package", limit=180, timed=True)
        metadata["package_sha256"] = hashlib.sha256((build / "mojj.mojoc").read_bytes()).hexdigest()
        write_json(out / "environment.json", metadata)
        binary = build / "handles"
        command(["mojo", "build", "--fp-mode", "contract=off", "-I", build, "-I", HERE, HERE / "handles.mojo", "-o", binary],
                "build-handles", limit=180, timed=True)
        command(["ldd", binary], "linked-handles")
        command(["ldd", metadata["openblas"]["path"]], "linked-provider")

        def execute(shape, arm, reps, variant, phase, name, block=-1, position=-1):
            text = command([binary, *shape, metadata["openblas"]["path"], arm, reps, variant,
                            "check" if phase == Phase.CHECK else "time"], name, timed=True)
            return observation(text, shape, arm, reps, variant, phase, block, position)

        repetitions = {}
        for shape in DENSE_SHAPES:
            label = "x".join(map(str, shape))
            for arm in ARMS:
                checks.append(execute(shape, arm, 14, 6, Phase.CHECK, f"check-{label}-{arm}"))
                write_json(out / "checks.json", checks)
                reps = 7
                for attempt in range(4):
                    row = execute(shape, arm, reps, 0, Phase.CALIBRATION, f"cal-{label}-{arm}-{attempt}")
                    calibration.append(row)
                    write_json(out / "calibration.json", calibration)
                    ns = int(row["ns"])
                    if ns > MAX_BLOCK_NS:
                        if reps == 7:
                            raise ValueError("minimum seven-call cycle exceeds bounded block budget")
                    elif ns >= TARGET_NS // 2 or reps == MAX_REPS:
                        break
                    reps = next_reps(reps, ns)
                else:
                    raise ValueError("calibration failed within four attempts")
                if ns < MIN_BLOCK_NS:
                    raise ValueError("capped arm is below measurable block floor")
                repetitions[shape, arm] = reps
        write_json(out / "repetitions.json", [{"shape": s, "arm": a, "reps": r} for (s, a), r in repetitions.items()])
        save_samples()
        for block, order in enumerate(ORDERS):
            # Rotate shape order too; retain every raw child stdout immediately.
            for shape in DENSE_SHAPES[block % 4:] + DENSE_SHAPES[:block % 4]:
                label = "x".join(map(str, shape))
                for position, arm in enumerate(order):
                    samples.append(execute(shape, arm, repetitions[shape, arm], block % 7, Phase.SAMPLE,
                                           f"sample-{label}-{block}-{arm}", block, position))
                    save_samples()
        found = validate(samples, repetitions)
        write_json(out / "summary.json", summaries(found))
        write_json(out / "COMPLETE.json", dict(shapes=4, blocks_per_shape=PAIRS, observations=len(samples),
                                               pairwise_comparisons=12, sample_preflight_matrices=7 * len(samples),
                                               checks=len(checks), calibrations=len(calibration),
                                               completed_at=datetime.now(timezone.utc).isoformat()))
        print(f"Completed {len(samples)} observations; see {out}/summary.json")
    except Exception as exc:
        write_json(out / "INCOMPLETE.json", dict(error=type(exc).__name__, detail=str(exc), observations=len(samples)))
        raise


if __name__ == "__main__":
    main()
