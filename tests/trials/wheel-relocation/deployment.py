"""Check deployment metadata and reject a misleading down-targeted macOS wheel."""

import argparse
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


def build(work, target=None, *, aligned=False):
    work.mkdir()
    for name in ("src", "python"):
        shutil.copytree(ROOT / name, work / name, ignore=shutil.ignore_patterns(
            "build", "dist", "*.egg-info", "__pycache__",
        ))
    for name in ("THIRD_PARTY_NOTICES.txt", "pixi.toml"):
        shutil.copy2(ROOT / name, work / name)
    if aligned:
        # Change only the disposable source copy. Keep the ordinary host build
        # and the lower-target-only failure as controls.
        setup = work / "python/setup.py"
        text = setup.read_text()
        marker = '"-Xlinker", "-fatal_warnings",'
        if text.count(marker) != 1:
            raise RuntimeError("Check the Mojo linker arguments before running this trial")
        triple = f"arm64-apple-macosx{target}"
        setup.write_text(text.replace(
            marker, f'"--target-triple", "{triple}", "--target-cpu", "apple-m1", ' + marker,
        ))
    env = os.environ.copy()
    env.pop(TARGET, None)
    if target:
        env[TARGET] = target
    return subprocess.run([
        "uv", "build", "--wheel", "--python", sys.executable,
        "--out-dir", "dist", "python",
    ], cwd=work, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)


def check_wheel(work, *, aligned=False):
    result = build(work, "11.0" if aligned else None, aligned=aligned)
    if result.returncode or "built for newer" in result.stdout:
        raise RuntimeError(result.stdout)
    wheel, = (work / "dist").glob("*.whl")
    with zipfile.ZipFile(wheel) as archive:
        if aligned:
            tag = "cp311-abi3-macosx_11_0_arm64"
            metadata, = [name for name in archive.namelist() if name.endswith(".dist-info/WHEEL")]
            if (not wheel.name.endswith(f"-{tag}.whl")
                    or f"Tag: {tag}" not in archive.read(metadata).decode().splitlines()):
                raise ValueError(f"Expected {tag} in wheel name and metadata")
        declaration = archive.read("mojj/_deployment.py").decode()
        deployment, runtime = declaration.splitlines()
        minimum = ast.literal_eval(deployment.removeprefix("MINIMUM_MACOS = "))
        expected = ast.literal_eval(runtime.removeprefix("RUNTIME_SHA256 = "))
        assert len(expected) == 3 and all(len(digest) == 64 for digest in expected.values())
        for name in ("libmojj_python.dylib", "_prepared.abi3.so"):
            path = archive.extract(f"mojj/{name}", work)
            subprocess.run(["codesign", "--verify", "--strict", path], check=True)
            if subprocess.check_output(["lipo", "-archs", path], text=True).strip() != "arm64":
                raise ValueError(f"Expected arm64 in {name}")
            output = subprocess.check_output(["otool", "-l", path], text=True)
            version, = re.findall(r"^\s*minos (\S+)", output, re.MULTILINE)
            if tuple(map(int, (version.split(".") + ["0", "0"])[:3])) != minimum:
                raise ValueError(f"{name} requires {version}, wheel records {minimum}")
    print(wheel.name, minimum, flush=True)
    return minimum, wheel


def exercise_aligned(work):
    minimum, wheel = check_wheel(work, aligned=True)
    if minimum != (11, 0, 0):
        raise ValueError(f"Expected macOS 11.0, got {minimum}")
    sys.path.insert(0, str(ROOT / "python"))
    from test_installed import compile_references

    root = ROOT / "python"
    reference = compile_references(root, work, named=True)
    runtime = Path(shutil.which("mojo")).resolve().parent.parent / "lib"
    env = dict(os.environ, MOJJ_RUNTIME_DIR=str(runtime))
    for minor in range(11, 16):
        version = f"3.{minor}"
        python = subprocess.check_output(
            ["uv", "python", "find", "--no-python-downloads", version], text=True,
        ).strip()
        installed = work / f"installed-{version}"
        subprocess.run(["uv", "pip", "install", "--python", python, "--target",
                        installed, wheel], cwd=work, check=True)
        suite = [root / "tests/test_api.py", installed, reference]
        print("Testing", version, flush=True)
        subprocess.run([python, "-I", "-S", *suite], cwd=work, env=env, check=True)
        if minor == 13:
            subprocess.run([
                "uv", "run", "--isolated", "--no-project", "--python", python,
                "--with", "numpy==2.5.5", "--with", "scipy==1.18.0",
                "python", "-I", *suite,
            ], cwd=work, env=env, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--aligned", action="store_true",
                        help="also target macOS 11 in Mojo and try CPython 3.11–3.15")
    options = parser.parse_args()
    if sys.platform != "darwin" or platform.machine() != "arm64":
        raise SystemExit("This probe requires an arm64 Mac")
    with tempfile.TemporaryDirectory() as directory:
        work = Path(directory)
        if check_wheel(work / "host")[0] <= (11, 0, 0):
            raise SystemExit("Need a host build newer than macOS 11.0 for this probe")
        result = build(work / "lower", "11.0")
        if not result.returncode or "built for newer" not in result.stdout:
            raise RuntimeError(f"Expected a newer-object link failure\n{result.stdout}")
        print("Rejected deployment target 11.0 with newer Mojo objects")
        if options.aligned:
            exercise_aligned(work / "aligned")


if __name__ == "__main__":
    main()
