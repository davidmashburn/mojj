"""Build an allocation trial in both modes and run it in isolated child processes."""
import argparse
import os
from pathlib import Path
import platform
from subprocess import run
from tempfile import TemporaryDirectory

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
FUSED = HERE / "convolution/fused"
COUNTER = FUSED / "allocation-counts"


def probe(work, source):
    system = platform.system()
    env = {k: v for k, v in os.environ.items() if not k.startswith(("DYLD_", "Malloc", "MALLOC_"))}
    cc = ["cc", "-std=c11", "-O2", "-DINTERPOSE_ALLOCATIONS=1", COUNTER / "counter.c"]
    if system == "Darwin":
        runtime = Path(os.environ["CONDA_PREFIX"]) / "lib"
        library = work / "counter.dylib"
        run([*cc, "-dynamiclib", "-L", runtime, "-lKGENCompilerRTShared",
             f"-Wl,-rpath,{runtime}", "-o", library], check=True)
        link = ["-Xlinker", library]
        env["DYLD_INSERT_LIBRARIES"] = str(library)
    elif system == "Linux":
        obj = work / "counter.o"
        run([*cc, "-fPIC", "-c", "-o", obj], check=True)
        link = ["-Xlinker", obj, "-Xlinker", "--wrap=KGEN_CompilerRT_AlignedAlloc"]
    else:
        raise RuntimeError(f"unsupported allocation counter target {system}")
    for mode, flags in (("default", []), ("off", ["--fp-mode", "contract=off"])):
        binary = work / mode
        run(["mojo", "build", *flags, "-I", ROOT / "src", "-I", COUNTER, "-I", FUSED,
             *link, source, "-o", binary], check=True)
        print(mode, flush=True)
        run([binary], env=env, check=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    args = parser.parse_args()
    with TemporaryDirectory() as temp:
        probe(Path(temp), args.source.resolve())
