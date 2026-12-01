#!/usr/bin/env python3
"""Build, install locally, and test outside the checkout; no environment mutation."""
import argparse
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--numpy-python", help="Optional interpreter with NumPy for array tests")
    arguments = parser.parse_args()
    root = Path(__file__).resolve().parent
    uv = shutil.which("uv")
    if uv is None:
        parser.error("uv is required for this local package-build and install check")
    with tempfile.TemporaryDirectory(prefix="mojj-python-installed-") as temporary:
        work = Path(temporary)
        wheels = work / "dist"
        install = work / "installed"
        subprocess.run([uv, "build", "--wheel", "--python", sys.executable,
                        "--out-dir", str(wheels), str(root)], check=True)
        wheel, = wheels.glob("*.whl")
        subprocess.run([uv, "pip", "install", "--python", sys.executable,
                        "--target", str(install), str(wheel)], check=True)
        reference = work / "prepared-reference.tsv"
        with reference.open("w") as stream:
            subprocess.run(["mojo", "run", "--fp-mode", "contract=off", "-I", str(root.parent / "src"),
                            str(root / "tests" / "prepared_reference.mojo")], stdout=stream, check=True)
        suite = [str(root / "tests" / "test_api.py"), str(install), str(reference)]
        # -I and -S exclude checkout imports, environment overrides, site packages
        # and therefore NumPy. Import and all evaluations disable process launch.
        subprocess.run([sys.executable, "-I", "-S", *suite], cwd=work, check=True)
        if arguments.numpy_python:
            subprocess.run([arguments.numpy_python, "-I", *suite], cwd=work, check=True)


if __name__ == "__main__":
    main()
