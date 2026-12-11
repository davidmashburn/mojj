#!/usr/bin/env python3
"""Bounded retained-OpenBLAS experiment; Python standard library only."""

import argparse
import csv
from datetime import datetime, timezone
from enum import StrEnum
import hashlib
import io
import json
import math
import os
from pathlib import Path
import platform
import shlex
import statistics
import struct
import subprocess
import sys
import tempfile


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
SHAPES = [(8, 8, 8), (32, 32, 32), (40, 40, 40), (64, 64, 64),
          (128, 128, 128), (128, 32, 64)]
THREAD_ENV = {key: "1" for key in (
    "OPENBLAS_NUM_THREADS", "OPENBLAS_DEFAULT_NUM_THREADS", "GOTO_NUM_THREADS",
    "OMP_NUM_THREADS", "VECLIB_MAXIMUM_THREADS",
)}
VARIANTS = 7
SCHEMA_VERSION = 1


class Method(StrEnum):
    NATIVE = "public_native"
    RETAINED = "retained_openblas"


class State(StrEnum):
    RUNNING = "running"
    COMPLETE = "complete"
    BLOCKED = "blocked"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def save(path, value):
    path.write_text(json.dumps(value, indent=2, allow_nan=False) + "\n")


def numerator(index, seed):
    return (index * 17 + seed * 13 + index // 97) % 61 - 30


def expected_sink(k, n, reps, offset):
    first = [sum(numerator(t, variant + 1) * numerator(t * n, variant + 8)
                 for t in range(k)) / 256 for variant in range(VARIANTS)]
    return sum(first[(rep + offset) % VARIANTS] for rep in range(reps))


def float_class(bits):
    number = struct.unpack(">d", int(bits).to_bytes(8, "big"))[0]
    if math.isnan(number):
        return "nan"
    if math.isinf(number):
        return "positive_inf" if number > 0 else "negative_inf"
    if number == 0:
        return "negative_zero" if math.copysign(1, number) < 0 else "positive_zero"
    return "subnormal" if abs(number) < sys.float_info.min else "finite"


EXCEPTION_CLASSES = {
    "positive_inf": {"positive_inf"},
    "negative_inf": {"negative_inf"},
    "nan": {"nan"},
    "negative_zero": {"negative_zero", "positive_zero"},
    "subnormal": {"subnormal"},
    "overflow": {"positive_inf"},
    "inf_times_zero": {"nan"},
}


def checked_exception(name, bits):
    category = float_class(bits)
    if category not in EXCEPTION_CLASSES.get(name, ()):
        raise ValueError(f"unexpected {name} result: {category}")
    if name == "subnormal" and int(bits).to_bytes(8, "big") != struct.pack(">d", 1e-310):
        raise ValueError("subnormal product differs from 1e-310")
    return category


def compilation_snapshot():
    # Names/counts only: never retain other processes' arguments or user paths.
    proc = subprocess.run(["ps", "-Ao", "comm="], capture_output=True, text=True)
    names = [Path(line.strip()).name for line in proc.stdout.splitlines()]
    return {"captured_at_utc": datetime.now(timezone.utc).isoformat(),
            "observed_compiler_processes": {name: names.count(name) for name in
                ("mojo", "clang", "clang++", "cc1", "ld", "lld")},
            "ps_exit": proc.returncode}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--library", type=Path, required=True,
                        help="Caller-selected trusted OpenBLAS 0.3.x LP64 library")
    parser.add_argument("--output", type=Path, default=HERE / "results")
    parser.add_argument("--pairs", type=int, default=12)
    args = parser.parse_args()
    if not 2 <= args.pairs <= 24 or args.pairs % 2:
        parser.error("pairs must be even and in 2..24 (balanced AB/BA)")
    output = args.output.resolve()
    if not output.is_relative_to(HERE):
        parser.error("output must stay within this trial directory")
    if output.exists() and any(output.iterdir()):
        parser.error("output must be empty; choose a new directory to preserve raw evidence")
    output.mkdir(parents=True, exist_ok=True)
    library = args.library.expanduser().resolve()
    env = dict(os.environ, **THREAD_ENV)
    # A caller's debug log setting must not write elsewhere or enter the timer.
    env.pop("MOJJ_OPENBLAS_TRACE", None)
    env.pop("OPENBLAS_VERBOSE", None)
    commands = []
    manifest = {
        "schema_version": SCHEMA_VERSION, "experiment_version": 1,
        "state": State.RUNNING,
        "started_at_utc": datetime.now(timezone.utc).isoformat(),
        "platform": {"system": platform.system(), "release": platform.release(),
                     "machine": platform.machine(), "python": platform.python_version()},
        "conditions": f"{platform.system()} {platform.machine()}; no workload isolation, affinity or thermal control. Process snapshots count compiler executables; CPU contention was not measured.",
        "thread_environment_child_process_only": THREAD_ENV,
        "shapes_m_k_n": SHAPES, "pairs_per_shape": args.pairs,
        "input_variants": VARIANTS, "target_faster_batch_ns": 5_000_000,
        "max_repetitions": 19_999,
        "order": "fresh process per shape; balanced AB/BA within process; identical input stream and count within each pair",
        "commands": commands,
        "concurrency_before_build": compilation_snapshot(),
    }
    replacements = [(str(library), "$OPENBLAS_LIBRARY"), (str(args.library), "$OPENBLAS_LIBRARY"),
                    (str(ROOT), "$ROOT"), (str(Path.home()), "$HOME")]

    def redact(value):
        value = str(value)
        for old, new in replacements:
            value = value.replace(old, new)
        return value

    def capture(command, log, *, timeout=600):
        command = list(map(str, command))
        commands.append([redact(arg) for arg in command])
        proc = subprocess.run(command, cwd=ROOT, env=env, text=True,
                              capture_output=True, timeout=timeout)
        with (output / log).open("a") as stream:
            stream.write("$ " + shlex.join(commands[-1]) + "\n")
            stream.write(redact(proc.stdout) + redact(proc.stderr))
            stream.write(f"exit={proc.returncode}\n")
        if proc.returncode:
            raise RuntimeError(f"exit {proc.returncode}: {shlex.join(commands[-1])}; see {log}")
        return proc.stdout.strip()

    try:
        manifest["provider"] = {"library_basename": library.name, "library_sha256": digest(library),
                                "selection": "caller-selected trusted shared library; no automatic search"}
        manifest["git_head"] = capture(["git", "rev-parse", "HEAD"], "build.log")
        manifest["planning_ref"] = capture(["git", "rev-parse", "origin/project-planning"], "build.log")
        manifest["mojo"] = capture(["pixi", "run", "mojo", "--version"], "build.log")
        manifest["pixi"] = capture(["pixi", "--version"], "build.log")
        if platform.system() == "Darwin":
            manifest["platform"]["cpu"] = capture(["sysctl", "-n", "machdep.cpu.brand_string"], "build.log")
        source_paths = [HERE / "run.py", HERE / "trial.mojo", ROOT / "pixi.toml", ROOT / "pixi.lock",
                        ROOT / "tests/test_openblas.mojo", *sorted((ROOT / "tests/openblas").glob("*")),
                        ROOT / "tests/perf/dense/dispatch-matmul/trial.mojo",
                        *sorted((ROOT / "src/mojj").rglob("*.mojo"))]
        manifest["source_sha256"] = {str(path.relative_to(ROOT)): digest(path)
                                     for path in source_paths if path.is_file()}
        manifest["dirty_status_before_build"] = capture(["git", "status", "--short"], "build.log")
        with tempfile.TemporaryDirectory(prefix=".build-", dir=HERE) as temp:
            build = Path(temp)
            replacements.insert(0, (str(build), "$BUILD"))
            package = build / "mojj.mojoc"
            binary = build / "trial"
            capture(["pixi", "run", "mojo", "precompile", "src/mojj", "-o", package], "build.log")
            capture(["pixi", "run", "mojo", "build", "--fp-mode", "contract=off", "-I", build,
                     "-I", "tests", HERE / "trial.mojo", "-o", binary], "build.log")
            manifest["package_sha256"] = digest(package)
            manifest["executable_sha256"] = digest(binary)
            # The deterministic C double is used ONLY for existing rejection,
            # empty-call counts and compile-time lifetime tests, never timing.
            fixtures = build / "fixtures"
            capture(["pixi", "run", "sh", "tests/openblas/run-fixtures.sh", fixtures, build], "contracts.log")
            for name in ("trace.log", "escape.log", "move.log"):
                (output / ("fixture-" + name)).write_text(redact((fixtures / name).read_text()))
            capture([fixtures / "test-openblas", library], "contracts.log")
            manifest["concurrency_before_measurement"] = compilation_snapshot()
            samples, checks, initializations = [], [], []
            for m, k, n in SHAPES:
                raw = capture([binary, library, m, k, n, args.pairs], "runtime.log", timeout=180)
                parsed = list(csv.reader(io.StringIO(raw)))
                provider = next(row for row in parsed if row[0] == "provider")
                if int(provider[2]) != 1:
                    raise RuntimeError("provider did not report one thread")
                identity = {"configuration": provider[1], "reported_num_threads": int(provider[2]),
                            "reported_parallel_mode": int(provider[3])}
                if "configuration" in manifest["provider"]:
                    if any(manifest["provider"][key] != value for key, value in identity.items()):
                        raise RuntimeError("provider identity changed between shapes")
                manifest["provider"].update(identity)
                init = next(row for row in parsed if row[0] == "init")
                first = next(row for row in parsed if row[0] == "first_call")
                calibration = next(row for row in parsed if row[0] == "calibration")
                initializations.append({"m": m, "k": k, "n": n, "handle_open_ns": int(init[1]),
                    "provider_factory_ns": int(init[2]), "first_unwarmed_call_ns": int(first[1]),
                    "native_probe_7_calls_ns": int(calibration[1]), "retained_probe_7_calls_ns": int(calibration[2]),
                    "calibrated_reps": int(calibration[3])})
                exceptions = []
                for row in parsed:
                    if row[0] == "sample":
                        sample, position, method, reps, elapsed, sink = row[1:]
                        method = Method(method)  # Reject unsupported serialized choices.
                        sample, position, reps, elapsed = map(int, (sample, position, reps, elapsed))
                        if (method is not (Method.NATIVE if (sample + position) % 2 == 0 else Method.RETAINED)
                            or not 0 <= sample < args.pairs or position not in (0, 1)
                            or not 7 <= reps <= 19_999 or reps % VARIANTS or elapsed <= 0):
                            raise RuntimeError("malformed or unbalanced timing sample")
                        expected = expected_sink(k, n, reps, sample % VARIANTS)
                        if float(sink) != expected:
                            raise RuntimeError(f"measured-call checksum failed: {sink} != {expected}")
                        samples.append({"m": m, "k": k, "n": n, "pair": sample, "position": position,
                            "method": method, "reps": reps, "elapsed_ns": elapsed,
                            "ns_per_call": elapsed / reps, "sink": float(sink), "expected_sink": expected})
                    elif row[0] == "exception":
                        name, native_bits, provider_bits = row[1:]
                        native_class = checked_exception(name, native_bits)
                        provider_class = checked_exception(name, provider_bits)
                        exceptions.append({"case": name, "native_bits_hex": f"{int(native_bits):016x}",
                            "provider_bits_hex": f"{int(provider_bits):016x}", "native_class": native_class,
                            "provider_class": provider_class})
                if (len(exceptions) != len(EXCEPTION_CLASSES)
                        or {row["case"] for row in exceptions} != EXCEPTION_CLASSES.keys()):
                    raise RuntimeError("missing or duplicated exceptional-value case")
                if parsed[-1] != ["checks", "oracle_ownership_threads_passed"]:
                    raise RuntimeError("missing final correctness/ownership marker")
                group = [row for row in samples if (row["m"], row["k"], row["n"]) == (m, k, n)]
                if len(group) != args.pairs * 2 or len({(row["pair"], row["method"]) for row in group}) != args.pairs * 2:
                    raise RuntimeError("missing or duplicated paired observations")
                checks.append({"m": m, "k": k, "n": n, "all_7_variants_exact_integer_oracle": True,
                    "inputs_unchanged_after_timing": True, "independent_outputs": True,
                    "provider_reports_one_thread_before_and_after": True,
                    "all_measured_first_element_checksums_exact": True, "exceptional_values": exceptions,
                    "decimal_max_absolute_error": float(next(row[1] for row in parsed if row[0] == "decimal")),
                    "decimal_budget": "5e-15 * sum(abs(products)) per output, both backends"})
                print(f"measured {m}x{k}x{n}: {args.pairs} pairs", flush=True)
            if digest(library) != manifest["provider"]["library_sha256"]:
                raise RuntimeError("provider file changed during experiment")
            for path in source_paths:
                if path.is_file() and digest(path) != manifest["source_sha256"][str(path.relative_to(ROOT))]:
                    raise RuntimeError("a hashed source changed during experiment")
            manifest["concurrency_after_measurement"] = compilation_snapshot()
        # Keep raw durations, not merely rounded per-call values or summaries.
        for filename, rows in (("samples.csv", samples), ("initialization.csv", initializations)):
            with (output / filename).open("w", newline="") as stream:
                writer = csv.DictWriter(stream, fieldnames=list(rows[0]), lineterminator="\n")
                writer.writeheader()
                writer.writerows(rows)
        summary = []
        for m, k, n in SHAPES:
            group = [row for row in samples if (row["m"], row["k"], row["n"]) == (m, k, n)]
            indexed = {(row["pair"], row["method"]): row for row in group}
            ratios = [indexed[pair, Method.NATIVE]["ns_per_call"] / indexed[pair, Method.RETAINED]["ns_per_call"]
                      for pair in range(args.pairs)]
            summary.append({"m": m, "k": k, "n": n, "pairs": args.pairs,
                **{method + "_median_ns": statistics.median(row["ns_per_call"] for row in group if row["method"] == method) for method in Method},
                "native_over_retained_paired_median": statistics.median(ratios),
                "paired_min": min(ratios), "paired_max": max(ratios),
                "paired_ratios_in_order": ratios})
        save(output / "correctness.json", checks)
        save(output / "summary.json", summary)
        manifest["state"] = State.COMPLETE
        manifest["timing_rows"] = len(samples)
        manifest["build_directory_removed"] = True
        print(json.dumps(summary, indent=2))
    except Exception as exc:
        manifest["state"] = State.BLOCKED
        manifest["blocker"] = redact(f"{type(exc).__name__}: {exc}")
        raise
    finally:
        manifest["finished_at_utc"] = datetime.now(timezone.utc).isoformat()
        save(output / "environment.json", manifest)


if __name__ == "__main__":
    main()
