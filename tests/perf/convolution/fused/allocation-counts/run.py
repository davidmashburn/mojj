"""macOS-only scoped allocation-event experiment; Python standard library only."""
import argparse
import csv
from datetime import datetime, timezone
from enum import StrEnum
import hashlib
import json
import os
from pathlib import Path
import platform
import shlex
import shutil
import statistics
import subprocess
import tempfile


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[4]
CASES = ((32, 3), (8192, 15))
REPLICATES = 3


class Instrumentation(StrEnum):
    COUNTED = "counted"
    DISABLED = "gate_disabled"
    PLAIN = "no_interposer"


class Implementation(StrEnum):
    PHRASE = "phrase"
    EAGER = "eager"


class Control(StrEnum):
    EMPTY = "empty"
    ONE = "one_list"
    FOUR = "four_lists"


class Status(StrEnum):
    PASSED = "passed"
    BLOCKED = "blocked"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def source_fingerprint():
    paths = sorted((ROOT / "src").rglob("*.mojo"))
    paths += [ROOT / name for name in ("pixi.toml", "pixi.lock")]
    paths += [HERE.parent / "trial.mojo"]
    paths += [HERE / name for name in ("measure.mojo", "counter.c", "run.py")]
    files = {str(path.relative_to(ROOT)): digest(path) for path in paths}
    return hashlib.sha256(json.dumps(files, sort_keys=True).encode()).hexdigest()


def expected_checksum(n, k, offset):
    # Integer numerator oracle, independent of Mojo and NumPy; denominator 32.
    signal = [(i * 7 + 3) % 31 - 15 for i in range(n)]
    signal[0] += 8 * offset
    kernel = [(i * 5 + 2) % 17 - 7 for i in range(k)]
    numerator = sum(
        signal[i + j] * kernel[k - 1 - j]
        for i in range(n - k + 1) for j in range(k)
    )
    return numerator / 32


def write_csv(path, rows):
    with path.open("w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--processes", type=int, default=5)
    parser.add_argument("--output", type=Path, default=HERE / "results")
    args = parser.parse_args()
    if platform.system() != "Darwin" or platform.machine() != "arm64":
        parser.error("this bounded experiment requires macOS arm64; no other platform claim")
    if args.processes < 3:
        parser.error("use at least three fresh processes per configuration")
    if not __debug__:
        parser.error("run without Python -O; assertions validate the trial")
    if "CONDA_PREFIX" not in os.environ or not shutil.which("mojo"):
        parser.error("run through pixi run --locked python3")
    out = args.output.resolve()
    if out == HERE or not out.is_relative_to(HERE):
        parser.error("output must be a subdirectory of allocation-counts")
    out.mkdir(parents=True, exist_ok=True)
    runtime_dir = Path(os.environ["CONDA_PREFIX"]) / "lib"
    inherited = sorted(key for key in os.environ if key.startswith(("DYLD_", "Malloc", "MALLOC_")))
    # Clear debugging/injection settings only in our build and sample children.
    child_env = {key: value for key, value in os.environ.items() if key not in inherited}
    metadata = {"started_utc": datetime.now(timezone.utc).isoformat()}
    build_log = []
    evaluations = []
    controls = []
    scratch = None

    def sanitize(text):
        for path, label in ((ROOT, "<checkout>"), (runtime_dir.parent, "<pixi-env>"),
                            (scratch, "<scratch>"), (Path.home(), "<home>")):
            if path is not None:
                text = text.replace(str(path), label)
        return text

    def command(argv, *, build=False, env=None):
        result = subprocess.run(list(map(str, argv)), cwd=ROOT, env=child_env if env is None else env, text=True,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=180)
        if build:
            build_log.append(sanitize("$ " + shlex.join(list(map(str, argv))) + "\n"
                                      + result.stdout + result.stderr))
        if result.returncode:
            raise RuntimeError(sanitize(f"command exited {result.returncode}: "
                                       + shlex.join(list(map(str, argv))) + "\n"
                                       + result.stdout + result.stderr))
        if result.stderr and not build:
            raise RuntimeError(sanitize("unexpected child stderr: " + result.stderr))
        return result.stdout

    try:
        # Invalidate the previous receipt before changing its supporting evidence.
        for filename in ("metadata.json", "samples.csv", "controls.csv", "verification.txt", "blocker.txt"):
            (out / filename).unlink(missing_ok=True)
        source_before = source_fingerprint()
        metadata.update({
            "revision": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
            "source_fingerprint_sha256": source_before,
            "system": platform.system(), "machine": platform.machine(),
            "macos": platform.mac_ver()[0],
            "cpu": subprocess.check_output(["sysctl", "-n", "machdep.cpu.brand_string"], text=True).strip(),
            "mojo": subprocess.check_output(["mojo", "--version"], text=True).strip(),
            "clang": subprocess.check_output(["cc", "--version"], text=True).splitlines()[0],
            "sdk": subprocess.check_output(["xcrun", "--show-sdk-version"], text=True).strip(),
            "runtime_sha256": digest(runtime_dir / "libKGENCompilerRTShared.dylib"),
            "fp_mode": "contract=off", "optimization_level": "3 (compiler default)",
            "processes_per_configuration": args.processes, "scopes_per_process": REPLICATES,
            "cases": CASES, "inherited_allocator_environment": inherited,
            "child_environment_policy": "clear inherited DYLD_*, Malloc*, MALLOC_*; inject only the trial counter",
            "counter_boundary": "successful KGEN_CompilerRT_AlignedAlloc returns on the scope's thread",
        })
        with tempfile.TemporaryDirectory(prefix="mojj-allocation-counts-") as work:
            scratch = Path(work)
            executables = {}
            libraries = {}
            symbols = {}
            for interpose in (False, True):
                label = "counter" if interpose else "plain"
                library = scratch / f"{label}.dylib"
                executable = scratch / label
                command([
                    "cc", "-std=c11", "-Wall", "-Wextra", "-Werror", "-O2", "-dynamiclib",
                    f"-DINTERPOSE_ALLOCATIONS={int(interpose)}", HERE / "counter.c",
                    "-L", runtime_dir, "-lKGENCompilerRTShared", f"-Wl,-rpath,{runtime_dir}",
                    "-o", library,
                ], build=True)
                command([
                    "mojo", "build", "--fp-mode", "contract=off", "-I", ROOT / "src",
                    "-I", HERE.parent, "-Xlinker", library, HERE / "measure.mojo",
                    "-o", executable,
                ], build=True)
                executables[interpose], libraries[interpose] = executable, library
                undefined = command(["nm", "-u", executable]).splitlines()
                symbols[label] = [line.strip() for line in undefined
                                  if any(word in line.lower() for word in ("alloc", "free"))]
                assert "_KGEN_CompilerRT_AlignedAlloc" in symbols[label], symbols[label]
            metadata["undefined_allocation_symbols"] = symbols

            def call(mode, *arguments):
                interpose = mode != Instrumentation.PLAIN
                env = child_env.copy()
                if interpose:
                    env["DYLD_INSERT_LIBRARIES"] = str(libraries[True])
                return list(csv.reader(command([executables[interpose], *arguments], env=env).splitlines()))

            # Same total requested bytes, different allocation-event counts.
            for mode in Instrumentation:
                enabled = int(mode != Instrumentation.DISABLED)
                rows = call(mode, "controls", enabled)
                assert len(rows) == REPLICATES * 3, rows
                for index, row in enumerate(rows):
                    control_text, replicate, events, size, failed = row
                    control = Control(control_text)
                    expected = {Control.EMPTY: (0, 0), Control.ONE: (1, 512), Control.FOUR: (4, 512)}
                    kind = tuple(Control)[index % 3]
                    assert control == kind and int(replicate) == index // 3 + 1, row
                    counts = expected[control] if mode == Instrumentation.COUNTED else (0, 0)
                    assert (int(events), int(size), int(failed)) == (*counts, 0), (mode, row)
                    controls.append(dict(instrumentation=mode, control=control, replicate=int(replicate),
                                         events=int(events), requested_bytes=int(size), failures=int(failed)))

            # Matched fixture/scopes. Rotate order, including which mode runs first.
            configurations = [(mode, warmups, n, k, implementation)
                              for mode, warmups in ((Instrumentation.COUNTED, 1),
                                                    (Instrumentation.COUNTED, 0),
                                                    (Instrumentation.DISABLED, 1),
                                                    (Instrumentation.PLAIN, 1))
                              for n, k in CASES for implementation in Implementation]
            checksums = {(n, k, replicate): expected_checksum(n, k, replicate)
                         for n, k in CASES for replicate in range(REPLICATES)}
            for process in range(1, args.processes + 1):
                shift = (process - 1) * 5 % len(configurations)
                ordered = configurations[shift:] + configurations[:shift]
                for order, (mode, warmups, n, k, implementation) in enumerate(ordered, 1):
                    enabled = int(mode != Instrumentation.DISABLED)
                    rows = call(mode, implementation, enabled, n, k, warmups)
                    assert len(rows) == REPLICATES, rows
                    for replicate, row in enumerate(rows, 1):
                        tag, sample, events, size, failed, checked, checksum = row
                        assert tag == "evaluation" and int(sample) == replicate, row
                        assert int(checked) == n - k + 1 and int(failed) == 0, row
                        assert float(checksum) == checksums[n, k, replicate - 1], row
                        if mode == Instrumentation.COUNTED:
                            assert int(events) > 0 and int(size) > 0, (mode, row)
                        else:
                            assert int(events) == 0 and int(size) == 0, (mode, row)
                        evaluations.append(dict(
                            process=process, order=order, instrumentation=mode, warmups=warmups,
                            n=n, k=k, implementation=implementation, replicate=replicate,
                            events=int(events), requested_bytes=int(size), failures=int(failed),
                            checked_values=int(checked), checksum=float(checksum),
                        ))
            assert source_fingerprint() == source_before, "source changed during experiment"
        metadata["scratch_removed"] = not scratch.exists()
        assert metadata["scratch_removed"]
        metadata["evaluation_rows"] = len(evaluations)
        metadata["control_rows"] = len(controls)
        write_csv(out / "samples.csv", evaluations)
        write_csv(out / "controls.csv", controls)
        lines = [
            "PASS: every retained output element checked against the integer oracle in Mojo;",
            "Python independently checked every checksum, output length, and scope count.",
            "PASS: empty scopes 0; known lists 1 vs 4 events for equal 512 requested bytes.",
            "PASS: disabled gate and separately linked non-interposing build record zero.",
            "PASS: first-ever and warmed evaluations tested in fresh processes (see warmups).",
            "PASS: source fingerprint unchanged; scratch executables and libraries removed.",
            f"Retained: {len(evaluations)} evaluation scopes; {len(controls)} control scopes.",
            "Warmed counted scopes, events per complete evaluation (median, min..max):",
        ]
        for n, k in CASES:
            for implementation in Implementation:
                selected = [row["events"] for row in evaluations
                            if row["instrumentation"] == Instrumentation.COUNTED
                            and row["warmups"] == 1 and (row["n"], row["k"]) == (n, k)
                            and row["implementation"] == implementation]
                lines.append(f"  {n} x {k} {implementation}: {statistics.median(selected):g}, "
                             f"{min(selected)}..{max(selected)} ({len(selected)} scopes)")
        lines.append("Skipped: full gates, throughput, RSS, other hosts/platforms, fallback inputs.")
        (out / "verification.txt").write_text("\n".join(lines) + "\n")
        (out / "blocker.txt").unlink(missing_ok=True)
        print("\n".join(lines))
        metadata["status"] = Status.PASSED
    except Exception as error:
        metadata["status"] = Status.BLOCKED
        metadata["scratch_removed"] = scratch is None or not scratch.exists()
        (out / "blocker.txt").write_text(sanitize(str(error)) + "\n")
        raise
    finally:
        metadata["completed_utc"] = datetime.now(timezone.utc).isoformat()
        (out / "build.log").write_text("\n".join(build_log))
        (out / "metadata.json").write_text(json.dumps(metadata, indent=2) + "\n")


if __name__ == "__main__":
    main()
