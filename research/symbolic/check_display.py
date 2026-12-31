"""Run against a clean Mojj checkout and a locally available Moxi revision."""
from pathlib import Path
import argparse
import shutil
import subprocess
import tempfile

MOXI = "f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f"
MOJJ = "48e4c5bee74653c93ee7fb8b40507f317782d127"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path)
    parser.add_argument("moxi", type=Path)
    args = parser.parse_args()
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=args.mojj, text=True)
    if revision.strip() != MOJJ or subprocess.check_output(
        ["git", "status", "--porcelain", "--", "src", "pixi.toml", "pixi.lock"], cwd=args.mojj
    ):
        parser.error(f"use Mojj {MOJJ} with clean sources and Pixi files")
    with tempfile.TemporaryDirectory() as folder:
        trial = Path(folder) / "display.mojo"
        shutil.copyfile(Path(__file__).with_name(trial.name), trial)
        trial.with_name("model.mojo").write_bytes(subprocess.check_output(
            ["git", "show", f"{MOXI}:src/moxi_math/model.mojo"], cwd=args.moxi
        ))
        subprocess.run(["pixi", "run", "mojo", "run", "-I", "src", str(trial)],
                       cwd=args.mojj, check=True)


if __name__ == "__main__":
    main()
