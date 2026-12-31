"""Compile an isolated demo against the pinned Mojj source and existing toolchain."""
import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
REV = "a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path)
    args = parser.parse_args()
    archive = subprocess.check_output(["git", "archive", REV, "src"], cwd=args.mojj)
    with tempfile.TemporaryDirectory() as folder:
        root = Path(folder)
        subprocess.run(["tar", "-xf", "-"], input=archive, cwd=root, check=True)
        shutil.copyfile(HERE / "demo.mojo", root / "demo.mojo")
        shutil.copyfile(HERE.parent / "native-families/deferred.mojo", root / "deferred.mojo")
        subprocess.run(
            ["pixi", "run", "--frozen", "--no-install", "mojo", "run",
             "-I", str(root / "src"), str(root / "demo.mojo")],
            cwd=args.mojj, check=True,
        )


if __name__ == "__main__":
    main()
