"""Run the offline NumPy corpus against source or a precompiled Mojj package."""
import argparse
from pathlib import Path
import subprocess


def main():
    root = Path(__file__).resolve().parents[2]
    corpus = root / "tests" / "numpy"
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mojj-root", required=True, type=Path, help="src or build")
    parser.add_argument("--list-only", action="store_true")
    args = parser.parse_args()
    # Signal has dedicated source and package tasks.
    replays = [corpus / "replay.mojo"]
    replays.extend(p for p in sorted(corpus.glob("*/replay.mojo")) if p.parent.name != "signal")
    for replay in replays:
        print(replay.relative_to(root), flush=True)
        if not args.list_only:
            subprocess.run(["mojo", "run", "--fp-mode", "contract=off",
                            "-I", str(root / args.mojj_root), "-I", str(corpus),
                            str(replay)], cwd=root, check=True)


if __name__ == "__main__":
    main()
