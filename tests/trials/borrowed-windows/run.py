"""Run through pixi from the Mojj root. The allocation counter requires Darwin."""
import os
from pathlib import Path
import platform
from subprocess import PIPE, STDOUT, run
from tempfile import TemporaryDirectory


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FUSED = ROOT / "tests/perf/convolution/fused"
COUNTER = FUSED / "allocation-counts"
FLAGS = ["--fp-mode", "contract=off", "-I", ROOT / "src"]


def reject(work, name, *expected):
    result = run(
        ["mojo", "build", *FLAGS, HERE / f"{name}.mojo", "-o", work / name],
        stdout=PIPE, stderr=STDOUT, text=True,
    )
    if result.returncode != 1 or not all(text in result.stdout for text in expected):
        raise RuntimeError(f"unexpected compilation result for {name}\n{result.stdout}")
    print(name, "rejected as expected", flush=True)


def allocations(work):
    runtime = Path(os.environ["CONDA_PREFIX"]) / "lib"
    library = work / "counter.dylib"
    binary = work / "allocations"
    run([
        "cc", "-std=c11", "-O2", "-dynamiclib", "-DINTERPOSE_ALLOCATIONS=1",
        COUNTER / "counter.c", "-L", runtime, "-lKGENCompilerRTShared",
        f"-Wl,-rpath,{runtime}", "-o", library,
    ], check=True)
    run([
        "mojo", "build", *FLAGS, "-I", COUNTER, "-I", FUSED, "-Xlinker", library,
        HERE / "allocations.mojo", "-o", binary,
    ], check=True)
    env = {k: v for k, v in os.environ.items() if not k.startswith(("DYLD_", "Malloc", "MALLOC_"))}
    run([binary], env={**env, "DYLD_INSERT_LIBRARIES": str(library)}, check=True)


if __name__ == "__main__":
    run(["mojo", "--version"], check=True)
    run(["mojo", "run", *FLAGS, HERE / "check.mojo"], check=True)
    with TemporaryDirectory(prefix="mojj-windows-") as tmp:
        work = Path(tmp)
        reject(work, "escape", "origin_of(owner)", "origin_of(unrelated)")
        reject(work, "moved", "use of uninitialized value 'owner'")
        if platform.system() == "Darwin" and platform.machine() == "arm64":
            allocations(work)
        else:
            print("Allocation counter skipped outside macOS arm64")
