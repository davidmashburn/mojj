"""Patch and test an archived Mojj tree. Run Lean only with an installed bin path."""
import argparse
import os
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
REV = "a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e"
TRIAL = Path("tests/trials/lean-rewrite-checks")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path)
    parser.add_argument("--lean-bin", type=Path, help="Lean 4.36.0 bin directory")
    args = parser.parse_args()
    if not (args.mojj / ".pixi/envs/default/bin/mojo").is_file():
        parser.error("expected an existing Mojj Pixi environment")
    if args.lean_bin and not ((args.lean_bin / "lean").is_file() and
                              (args.lean_bin.parent / "lib/lean/Init.olean").is_file()):
        parser.error("use an installed Lean toolchain bin directory, not an elan shim")
    with tempfile.TemporaryDirectory() as folder:
        root = Path(folder)
        archive = subprocess.check_output(
            ["git", "archive", REV, "src/mojj", "tests/trials/polynomial", TRIAL,
             "pixi.toml", "pixi.lock"], cwd=args.mojj)
        subprocess.run(["tar", "-xf", "-"], input=archive, cwd=root, check=True)
        for name in ("pixi.toml", "pixi.lock"):
            if (args.mojj / name).read_bytes() != (root / name).read_bytes():
                parser.error(f"{name} differs from the archived revision")
        subprocess.run(["patch", "-p1", "-i", HERE / "extract.patch"], cwd=root, check=True)
        subprocess.run(["pixi", "run", "--frozen", "--no-install", "mojo", "run",
                        "--fp-mode", "contract=off", "-I", root / "src",
                        "-I", root / "tests/trials/polynomial", "-I", HERE.parent / "family-demo",
                        "-I", HERE.parent / "native-families", HERE / "probe.mojo"],
                       cwd=args.mojj, check=True)
        if args.lean_bin:
            subprocess.run(["patch", "-p1", "-i", HERE / "correspondence.patch"],
                           cwd=root, check=True)
            env = dict(os.environ, PATH=str(args.lean_bin.resolve()) + os.pathsep + os.environ["PATH"])
            subprocess.run([sys.executable, "-B", root / TRIAL / "check_polynomial.py"],
                           cwd=args.mojj, env=env, check=True)


if __name__ == "__main__":
    main()
