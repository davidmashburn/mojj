"""Compare the public stable sorts against a plain, singleton-run stable merge."""

import argparse
import csv
from pathlib import Path
import random
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
LAYOUTS = [
    ("tiny", 1, 7, 1, 2100),
    ("row", 128, 64, 1, 18),
    ("column", 128, 64, 0, 18),
    ("long", 1, 8192, 1, 12),
]
MODES = ["random", "ascending", "eight_values", "bool"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--blocks", type=int, default=5)
    args = parser.parse_args()
    if args.blocks < 1:
        parser.error("--blocks must be positive")
    rng = random.Random(67737)
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        shutil.copytree(ROOT / "src", work / "src")
        subprocess.run(["patch", "-p1", "-i", HERE / "plain-merge.patch"], cwd=work, check=True)
        for version, src in (("plain", work / "src"), ("public", ROOT / "src")):
            subprocess.run(["pixi", "run", "mojo", "build", "-I", src, HERE / "trial.mojo",
                            "-o", work / version], cwd=ROOT, check=True)
        with args.output.open("w", newline="") as out:
            writer = csv.writer(out, lineterminator="\n")
            writer.writerow(["block", "layout", "rows", "cols", "axis", "repetitions",
                             "distribution", "operation", "seed", "first", "plain_ns", "public_ns", "sink"])
            for block in range(args.blocks):
                tasks = [(layout, mode, indices) for layout in LAYOUTS
                         for mode in range(len(MODES)) for indices in range(2)]
                rng.shuffle(tasks)
                for (layout, rows, cols, axis, reps), mode, indices in tasks:
                    seed = rng.randrange(1, 2**20)
                    order = ["plain", "public"]
                    rng.shuffle(order)
                    observed = {}
                    for version in order:
                        command = [work / version, *map(str, (rows, cols, axis, mode, indices, reps, seed))]
                        ns, sink = subprocess.check_output(command, text=True).split()
                        observed[version] = (int(ns), sink)
                    plain, public = observed["plain"], observed["public"]
                    if plain[1] != public[1]:
                        raise ValueError(f"sink mismatch: {layout} {mode} {indices} {seed}")
                    writer.writerow([block, layout, rows, cols, axis, reps, MODES[mode],
                                     "argsort" if indices else "sort", seed, order[0],
                                     plain[0], public[0], public[1]])


if __name__ == "__main__":
    main()
