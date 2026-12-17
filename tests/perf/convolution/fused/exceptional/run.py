"""Exceptional convolution: scoped runtime allocations and full bitwise checks."""
import argparse
import csv
from datetime import datetime, timezone
from enum import StrEnum
import hashlib
import importlib.util
import json
import math
import os
from pathlib import Path
import platform
import shlex
import shutil
import struct
import subprocess
import sys
import tempfile


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[4]
BASE = HERE.parent / "allocation-counts"
# Reuse the finite experiment's helpers without writing __pycache__ beside it.
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("allocation_protocol", BASE / "run.py")
protocol = importlib.util.module_from_spec(spec)
spec.loader.exec_module(protocol)
Instrumentation = protocol.Instrumentation
Implementation = protocol.Implementation
SHAPES = protocol.CASES
# Even kernel widths; not part of the retained default capture.
ADDITIONAL_SHAPES = ((63, 4), (257, 16), (1024, 64))
REPLICATES = protocol.REPLICATES


class Case(StrEnum):
    FINITE = "finite"
    NAN_EARLY = "nan_early"
    NAN_LATE = "nan_late"
    COMPETING = "competing_payloads"
    SIGNALING = "signaling_nan"
    UNIT = "unit_finite"
    INFINITIES = "signed_infinities"
    PRODUCT_OVERFLOW = "product_overflow"
    SUM_OVERFLOW = "sum_overflow"
    OVERFLOW_NAN_EARLY = "overflow_nan_early"
    OVERFLOW_NAN_LATE = "overflow_nan_late"
    INF_ZERO = "infinity_times_zero"
    ZEROS = "signed_zeros"


class KernelCase(StrEnum):
    QUIET = "kernel_quiet_nan"
    SIGNALING = "kernel_signaling_nan"
    COMPETING = "kernel_and_signal_payloads"


def bits(value):
    return struct.unpack("<Q", struct.pack("<d", value))[0]


def number(value):
    return struct.unpack("<d", struct.pack("<Q", value))[0]


def signed(value):
    return value if value < 1 << 63 else value - (1 << 64)


def fixture(case, n, k, replicate):
    # The original finite fixture is retained as a same-shape baseline.
    if case in (Case.FINITE, Case.NAN_EARLY, Case.NAN_LATE, Case.COMPETING, Case.SIGNALING):
        signal = [((i * 7 + 3) % 31 - 15) / 8 for i in range(n)]
        kernel = [((j * 5 + 2) % 17 - 7) / 4 for j in range(k)]
    else:
        signal, kernel = [1.0] * n, [1.0] * k
    # Different inputs per replicate prevent invariant evaluation. The mutation
    # is away from the exceptional edges and happens before any scoped work.
    signal[n // 2] += replicate / 8
    if case == Case.NAN_EARLY:
        signal[0] = number(0x7FF8000000000123)
    elif case == Case.NAN_LATE:
        signal[-1] = number(0xFFF8000000000456)
    elif case == Case.COMPETING:
        signal[:2] = [number(0x7FF8000000000123), number(0xFFF8000000000456)]
    elif case == Case.SIGNALING:
        signal[0] = number(0x7FF0000000000789)
    elif case == Case.INFINITIES:
        signal[0], signal[-1] = math.inf, -math.inf
    elif case in (Case.PRODUCT_OVERFLOW, Case.OVERFLOW_NAN_EARLY, Case.OVERFLOW_NAN_LATE):
        kernel = [2.0] * k
        if case == Case.PRODUCT_OVERFLOW:
            signal[0] = 1e308
        elif case == Case.OVERFLOW_NAN_EARLY:
            signal[:2] = [1e308, -1e308]
        else:
            signal[-2:] = [1e308, -1e308]
    elif case == Case.SUM_OVERFLOW:
        signal[-2:] = [1e308, 1e308]
    elif case == Case.INF_ZERO:
        signal[0], kernel = math.inf, [0.0] * k
    elif case == Case.ZEROS:
        signal = [-0.0] * n
        signal[n // 2 + replicate] = 0.0
    elif case == KernelCase.QUIET:
        kernel[0] = number(0xFFF8000000000456)
    elif case == KernelCase.SIGNALING:
        kernel[-1] = number(0x7FF0000000000789)
    elif case == KernelCase.COMPETING:
        # Convolution reverses the kernel. Only the first output has two
        # NaNs in the same product. All later windows have just the kernel NaN.
        signal[0] = number(0x7FF8000000000123)
        kernel[-1] = number(0xFFF8000000000456)

    expected = []
    kernel_payloads = [bits(x) | (1 << 51) for x in kernel if math.isnan(x)]
    for start in range(n - k + 1):
        # Separate Python multiply/add operations, seeded with the final term;
        # never use sum()'s +0 seed or an FMA. The finite fixture also has an
        # exact integer numerator oracle (all results are binary fractions).
        products = [signal[start + j] * kernel[k - 1 - j] for j in range(k)]
        total = products[-1]
        for product in reversed(products[:-1]):
            total = product + total
        if math.isnan(total):
            payloads = [bits(x) | (1 << 51) for x in signal[start:start + k] if math.isnan(x)]
            payloads.extend(kernel_payloads)
            # A unique input NaN has a defined payload expectation in this
            # trial. Competing input NaNs and invalid operations only require
            # a quiet NaN; actual eager supplies the full bitwise reference.
            expected.append(payloads[0] if len(payloads) == 1 else None)
        else:
            if case == Case.FINITE:
                numerator = sum(
                    (((start + j) * 7 + 3) % 31 - 15 + (replicate if start + j == n // 2 else 0))
                    * (((k - 1 - j) * 5 + 2) % 17 - 7) for j in range(k)
                )
                assert bits(total) == bits(numerator / 32)
            expected.append(bits(total))
    encoded = " ".join(str(signed(bits(x))) for x in signal) + "|"
    encoded += " ".join(str(signed(bits(x))) for x in kernel) + "|"
    encoded += " ".join("nan" if x is None else str(signed(x)) for x in expected)
    summary = dict(
        checked_values=len(expected), independent_bits=sum(x is not None for x in expected),
        nan_count=sum(x is None or math.isnan(number(x)) for x in expected),
        positive_inf=sum(x == bits(math.inf) for x in expected),
        negative_inf=sum(x == bits(-math.inf) for x in expected),
        negative_zero=sum(x == bits(-0.0) for x in expected),
    )
    return encoded, summary


def fingerprint():
    hashes = [protocol.source_fingerprint()]
    hashes += [protocol.digest(HERE / file) for file in ("probe.mojo", "run.py")]
    return hashlib.sha256("\n".join(hashes).encode()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--processes", type=int, default=3)
    parser.add_argument("--output", type=Path, default=HERE / "results")
    parser.add_argument(
        "--extended-shapes",
        action="store_true",
        help="add even-width shapes (63,4), (257,16), (1024,64) to the default pair",
    )
    parser.add_argument("--kernel-nans", action="store_true",
                        help="add quiet, signaling and competing kernel NaN fixtures")
    args = parser.parse_args()
    cases = list(Case)
    if args.kernel_nans:
        cases.extend(KernelCase)
    shapes = list(SHAPES)
    if args.extended_shapes:
        shapes.extend(ADDITIONAL_SHAPES)
    if platform.system() != "Darwin" or platform.machine() != "arm64":
        parser.error("reused interposer requires macOS arm64; no other platform claim")
    if args.processes < 3 or not __debug__:
        parser.error("use >=3 processes and Python without -O")
    if "CONDA_PREFIX" not in os.environ or not shutil.which("mojo"):
        parser.error("run through pixi run --locked python3")
    out = args.output.resolve()
    if out == HERE or not out.is_relative_to(HERE):
        parser.error("output must be a subdirectory of exceptional")
    if (args.extended_shapes or args.kernel_nans) and out.is_relative_to(HERE / "results"):
        parser.error("use --output outside the retained results directory for extra shapes or cases")
    out.mkdir(parents=True, exist_ok=True)
    for name in ("metadata.json", "samples.csv", "controls.csv", "summary.csv", "verification.txt", "blocker.txt"):
        (out / name).unlink(missing_ok=True)
    runtime_dir = Path(os.environ["CONDA_PREFIX"]) / "lib"
    inherited = sorted(key for key in os.environ if key.startswith(("DYLD_", "Malloc", "MALLOC_")))
    child_env = {key: value for key, value in os.environ.items() if key not in inherited}
    metadata = {"started_utc": datetime.now(timezone.utc).isoformat()}
    logs, evaluations, controls = [], [], []
    scratch = None

    def sanitize(text):
        for path, label in ((ROOT, "<checkout>"), (runtime_dir.parent, "<pixi-env>"),
                            (scratch, "<scratch>"), (Path.home(), "<home>")):
            if path is not None:
                text = text.replace(str(path), label)
        return text

    def command(argv, *, build=False, env=None, source=None):
        result = subprocess.run(list(map(str, argv)), cwd=ROOT, env=child_env if env is None else env,
                                input=source, text=True, capture_output=True, timeout=180)
        if build:
            logs.append(sanitize("$ " + shlex.join(list(map(str, argv))) + "\n" + result.stdout + result.stderr))
        if result.returncode or (result.stderr and not build):
            raise RuntimeError(sanitize(f"exit {result.returncode}: " + shlex.join(list(map(str, argv)))
                                        + "\n" + result.stdout + result.stderr))
        return result.stdout

    try:
        source_before = fingerprint()
        metadata.update({
            "revision": command(["git", "rev-parse", "HEAD"]).strip(),
            "source_fingerprint_sha256": source_before,
            "system": platform.system(), "machine": platform.machine(), "macos": platform.mac_ver()[0],
            "cpu": command(["sysctl", "-n", "machdep.cpu.brand_string"]).strip(),
            "mojo": command(["mojo", "--version"]).strip(),
            "clang": command(["cc", "--version"]).splitlines()[0],
            "sdk": command(["xcrun", "--show-sdk-version"]).strip(),
            "runtime_sha256": protocol.digest(runtime_dir / "libKGENCompilerRTShared.dylib"),
            "fp_mode": "contract=off", "optimization_level": "3 (compiler default)",
            "processes_per_configuration": args.processes, "scopes_per_process": REPLICATES,
            "shapes": shapes, "extended_shapes": args.extended_shapes, "cases": cases,
            "inherited_allocator_environment": inherited,
            "counter_boundary": "successful KGEN_CompilerRT_AlignedAlloc returns on the scope's thread",
            "child_environment_policy": "clear DYLD_*, Malloc*, MALLOC_*; inject only trial counter",
        })
        inputs, expectations = {}, {}
        for case in cases:
            for n, k in shapes:
                fixtures = [fixture(case, n, k, sample) for sample in range(REPLICATES)]
                inputs[case, n, k] = "\n".join(data for data, _ in fixtures) + "\n"
                for sample, (_, expected) in enumerate(fixtures, 1):
                    expectations[case, n, k, sample] = expected
        with tempfile.TemporaryDirectory(prefix="mojj-exceptional-") as work:
            scratch = Path(work)
            executables, libraries, symbols = {}, {}, {}
            for interpose in (False, True):
                label = "counter" if interpose else "plain"
                library, executable = scratch / f"{label}.dylib", scratch / label
                command([
                    "cc", "-std=c11", "-Wall", "-Wextra", "-Werror", "-O2", "-dynamiclib",
                    f"-DINTERPOSE_ALLOCATIONS={int(interpose)}", BASE / "counter.c",
                    "-L", runtime_dir, "-lKGENCompilerRTShared", f"-Wl,-rpath,{runtime_dir}", "-o", library,
                ], build=True)
                command([
                    "mojo", "build", "--fp-mode", "contract=off", "-I", ROOT / "src",
                    "-I", HERE.parent, "-I", BASE, "-Xlinker", library,
                    HERE / "probe.mojo", "-o", executable,
                ], build=True)
                executables[interpose], libraries[interpose] = executable, library
                symbols[label] = [line.strip() for line in command(["nm", "-u", executable]).splitlines()
                                  if any(word in line.lower() for word in ("alloc", "free"))]
                assert "_KGEN_CompilerRT_AlignedAlloc" in symbols[label], symbols[label]
            metadata["undefined_allocation_symbols"] = symbols

            def call(mode, *arguments, source=None):
                env = child_env.copy()
                if mode != Instrumentation.PLAIN:
                    env["DYLD_INSERT_LIBRARIES"] = str(libraries[True])
                text = command([executables[mode != Instrumentation.PLAIN], *arguments], env=env, source=source)
                return list(csv.reader(text.splitlines()))

            for mode in Instrumentation:
                rows = call(mode, "controls", int(mode != Instrumentation.DISABLED))
                assert len(rows) == 3 * REPLICATES
                for index, row in enumerate(rows):
                    control, sample, events, size, failed = row
                    control = protocol.Control(control)
                    assert control == tuple(protocol.Control)[index % 3] and int(sample) == index // 3 + 1
                    wanted = {protocol.Control.EMPTY: (0, 0), protocol.Control.ONE: (1, 512),
                              protocol.Control.FOUR: (4, 512)}[control]
                    assert tuple(map(int, (events, size, failed))) == (*(
                        wanted if mode == Instrumentation.COUNTED else (0, 0)), 0)
                    controls.append(dict(instrumentation=mode, control=control, replicate=int(sample),
                                         events=int(events), requested_bytes=int(size), failures=int(failed)))

            configurations = [(mode, warm, case, n, k, implementation)
                              for mode, warm in ((Instrumentation.COUNTED, 1), (Instrumentation.COUNTED, 0),
                                                 (Instrumentation.DISABLED, 1), (Instrumentation.PLAIN, 1))
                              for case in cases for n, k in shapes for implementation in Implementation]
            for process in range(1, args.processes + 1):
                shift = (process - 1) * 5 % len(configurations)
                for order, (mode, warm, case, n, k, implementation) in enumerate(
                        configurations[shift:] + configurations[:shift], 1):
                    rows = call(mode, implementation, int(mode != Instrumentation.DISABLED), warm,
                                source=inputs[case, n, k])
                    assert len(rows) == REPLICATES
                    for sample, raw in enumerate(rows, 1):
                        fields = ("replicate events requested_bytes failures checked_values independent_bits nan_count "
                                  "positive_inf negative_inf negative_zero first_nan first_nan_bits last_nan_bits "
                                  "direct_mismatches first_difference direct_bits eager_bits").split()
                        assert len(raw) == len(fields), raw
                        row = dict(zip(fields, map(int, raw)))
                        assert row["replicate"] == sample and row["failures"] == 0, row
                        assert all(row[key] == value for key, value in expectations[case, n, k, sample].items()), row
                        assert row["independent_bits"] <= row["checked_values"]
                        if mode == Instrumentation.COUNTED:
                            assert row["events"] > 0 and row["requested_bytes"] > 0, row
                        else:
                            assert row["events"] == row["requested_bytes"] == 0, row
                        evaluations.append(dict(process=process, order=order, instrumentation=mode, warmups=warm,
                                                case=case, n=n, k=k, implementation=implementation, **row))
            assert len(evaluations) == len(configurations) * args.processes * REPLICATES
        metadata["scratch_removed"] = not scratch.exists()
        assert metadata["scratch_removed"]
        # Targeted existing regressions, not duplicate all-project gates.
        for test in ("test_optimizer.mojo", "test_numpy_kernels.mojo"):
            command(["mojo", "run", "--fp-mode", "contract=off", "-I", ROOT / "src", ROOT / "tests" / test], build=True)
        metadata["targeted_tests"] = ["test_optimizer.mojo", "test_numpy_kernels.mojo"]
        assert fingerprint() == source_before, "source changed during experiment"
        summary = []
        for case in cases:
            for n, k in shapes:
                counts = {}
                for implementation in Implementation:
                    selected = [row for row in evaluations if row["instrumentation"] == Instrumentation.COUNTED
                                and (row["case"], row["n"], row["k"], row["implementation"]) == (case, n, k, implementation)]
                    counts[implementation] = {(row["events"], row["requested_bytes"]) for row in selected}
                    assert len(counts[implementation]) == 1, (case, n, k, counts)
                eager, public = next(iter(counts[Implementation.EAGER])), next(iter(counts[Implementation.PHRASE]))
                summary.append(dict(case=case, n=n, k=k, eager_events=eager[0], public_events=public[0],
                                    excess_events=public[0] - eager[0], eager_requested_bytes=eager[1],
                                    public_requested_bytes=public[1], excess_requested_bytes=public[1] - eager[1]))
        protocol.write_csv(out / "samples.csv", evaluations)
        protocol.write_csv(out / "controls.csv", controls)
        protocol.write_csv(out / "summary.csv", summary)
        lines = [
            "PASS: every scoped output compared bitwise with an actual eager evaluation after end().",
            "PASS: every output also checked against independent Python expectations: full bits where defined,",
            "      quiet-NaN class for competing input payloads / invalid operations. Counts match expected classes.",
            "PASS: finite baseline additionally checked by exact integer numerator oracle.",
            "PASS: empty / one-list / four-list controls: 0 / 1 / 4 events; lists request equal 512 bytes.",
            "PASS: disabled gate / no-interposer builds give zero; cold-first and warmed counts agree.",
            "PASS: existing test_optimizer.mojo and test_numpy_kernels.mojo, contract=off.",
            "PASS: source fingerprint unchanged; temporary libraries / executables removed.",
            f"Retained: {len(evaluations)} evaluation scopes; {len(controls)} controls; {len(summary)} summary rows.",
            "Skipped: full project gates, timing, RSS, other hosts/platforms, floating exception flags/traps.",
        ]
        (out / "verification.txt").write_text("\n".join(lines) + "\n")
        metadata.update(status=protocol.Status.PASSED, evaluation_rows=len(evaluations), control_rows=len(controls))
        print("\n".join(lines))
    except Exception as error:
        metadata.update(status=protocol.Status.BLOCKED, scratch_removed=scratch is None or not scratch.exists())
        (out / "blocker.txt").write_text(sanitize(str(error)) + "\n")
        raise
    finally:
        metadata["completed_utc"] = datetime.now(timezone.utc).isoformat()
        (out / "build.log").write_text("\n".join(logs))
        (out / "metadata.json").write_text(json.dumps(metadata, indent=2) + "\n")


if __name__ == "__main__":
    main()
