"""Run from the repository root with pixi run python3 tests/trials/typed-nodes/run.py."""

import os
from pathlib import Path
import platform
from statistics import median
import subprocess
from tempfile import TemporaryDirectory
from time import monotonic


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
COUNTER = ROOT / "tests/perf/convolution/fused/allocation-counts/counter.c"


def build(work, name, *flags):
    target = work / name
    start = monotonic()
    subprocess.run([
        "mojo", "build", "-O3", "--fp-mode", "contract=off", "-I", ROOT / "src",
        *flags, HERE / f"{name}.mojo", "-o", target,
    ], check=True)
    print(name, round(monotonic() - start, 2), "build seconds", target.stat().st_size,
          "bytes", flush=True)
    return target


def summarize(binary):
    output = subprocess.check_output([binary], text=True)
    print(output, end="")
    header, *rows = output.splitlines()
    samples = {}
    for row in rows:
        values = row.split()
        for label, value in zip(header.split(), values, strict=True):
            if label.endswith("_ns"):
                key = label, values[0], values[1] if header.startswith("length") else ""
                samples.setdefault(key, []).append(float(value))
    for key, values in samples.items():
        if len(values) != 14:
            raise ValueError((key, len(values)))
        retained = values[2:]
        print(*key, "min/median/max", min(retained), median(retained), max(retained))


def allocations(work):
    runtime = Path(os.environ["CONDA_PREFIX"]) / "lib"
    library = work / "counter.dylib"
    subprocess.run([
        "cc", "-std=c11", "-O2", "-dynamiclib", "-DINTERPOSE_ALLOCATIONS=1",
        COUNTER, "-L", runtime, "-lKGENCompilerRTShared",
        f"-Wl,-rpath,{runtime}", "-o", library,
    ], check=True)
    target = build(work, "allocations", "-Xlinker", library)
    env = {k: v for k, v in os.environ.items() if not k.startswith(("DYLD_", "Malloc", "MALLOC_"))}
    subprocess.run([target], env={**env, "DYLD_INSERT_LIBRARIES": str(library)}, check=True)


def main():
    subprocess.run(["mojo", "--version"], check=True)
    with TemporaryDirectory(prefix="mojj-nodes-") as tmp:
        work = Path(tmp)
        subprocess.run([build(work, "trial")], check=True)
        for name in ("bench", "evaluate"):
            summarize(build(work, name))
        if platform.system() == "Darwin" and platform.machine() == "arm64":
            allocations(work)
        else:
            print("Allocation counter skipped outside macOS arm64")


if __name__ == "__main__":
    main()
