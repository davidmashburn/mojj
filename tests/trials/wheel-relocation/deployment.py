"""Check deployment metadata and reject a misleading down-targeted macOS wheel."""

import ast
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile


ROOT = Path(__file__).resolve().parents[3]
TARGET = "MACOSX_DEPLOYMENT_TARGET"


def build(work, target=None):
    work.mkdir()
    for name in ("src", "python"):
        shutil.copytree(ROOT / name, work / name, ignore=shutil.ignore_patterns(
            "build", "dist", "*.egg-info", "__pycache__",
        ))
    for name in ("THIRD_PARTY_NOTICES.txt", "pixi.toml"):
        shutil.copy2(ROOT / name, work / name)
    env = os.environ.copy()
    env.pop(TARGET, None)
    if target:
        env[TARGET] = target
    return subprocess.run([
        "uv", "build", "--wheel", "--python", sys.executable,
        "--out-dir", "dist", "python",
    ], cwd=work, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)


def check_host(work):
    result = build(work)
    if result.returncode or "built for newer" in result.stdout:
        raise RuntimeError(result.stdout)
    wheel, = (work / "dist").glob("*.whl")
    with zipfile.ZipFile(wheel) as archive:
        declaration = archive.read("mojj/_deployment.py").decode()
        deployment, runtime = declaration.splitlines()
        minimum = ast.literal_eval(deployment.removeprefix("MINIMUM_MACOS = "))
        expected = ast.literal_eval(runtime.removeprefix("RUNTIME_SHA256 = "))
        assert len(expected) == 3 and all(len(digest) == 64 for digest in expected.values())
        for name in ("libmojj_python.dylib", "_prepared.abi3.so"):
            path = archive.extract(f"mojj/{name}", work)
            output = subprocess.check_output(["otool", "-l", path], text=True)
            version, = re.findall(r"^\s*minos (\S+)", output, re.MULTILINE)
            if tuple(map(int, (version.split(".") + ["0", "0"])[:3])) != minimum:
                raise ValueError(f"{name} requires {version}, wheel records {minimum}")
    print(wheel.name, minimum)
    return minimum


def main():
    if sys.platform != "darwin" or platform.machine() != "arm64":
        raise SystemExit("This probe requires an arm64 Mac")
    with tempfile.TemporaryDirectory() as directory:
        work = Path(directory)
        if check_host(work / "host") <= (11, 0, 0):
            raise SystemExit("Need a host build newer than macOS 11.0 for this probe")
        result = build(work / "lower", "11.0")
        if not result.returncode or "built for newer" not in result.stdout:
            raise RuntimeError(f"Expected a newer-object link failure\n{result.stdout}")
        print("Rejected deployment target 11.0 with newer Mojo objects")


if __name__ == "__main__":
    main()
