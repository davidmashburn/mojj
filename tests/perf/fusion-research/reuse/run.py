"""From the implementation checkout, run: python tests/perf/fusion-research/reuse/run.py"""
import csv
from pathlib import Path
from statistics import median
import subprocess


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
BINARY = ROOT / "build/fusion-evaluation/reuse"
PRODUCERS = ("square", "sin")
WIDTHS = (1, 7, 31)
N = 8192
REPS = 10


def call(*args):
    return subprocess.check_output([BINARY, *map(str, args)], text=True).strip()


def main():
    BINARY.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["pixi", "run", "mojo", "build", "--fp-mode", "contract=off",
                    "-I", "src", HERE / "trial.mojo", "-o", BINARY], cwd=ROOT, check=True)
    rows = []
    for producer in PRODUCERS:
        for width in WIDTHS:
            # Nonmultiple of the tile width exercises a tail in all three schedules.
            call(producer, 137, width, 0, 1, "check")
            for block in range(7):
                tiles = [0, 64, N]
                start = block % 3
                sinks = set()
                for tile in tiles[start:] + tiles[:start]:
                    duration, sink = call(producer, N, width, tile, REPS, "time").split(",")
                    sinks.add(sink)
                    rows.append((producer, N, width, tile, block, REPS, int(duration), sink))
                assert len(sinks) == 1
    with (HERE / "samples.csv").open("w", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(("producer", "n", "width", "tile", "block", "reps", "elapsed_ns", "sink"))
        writer.writerows(rows)
    for producer in PRODUCERS:
        for width in WIDTHS:
            medians = [median(r[6] / r[5] / 1000 for r in rows
                              if (r[0], r[2], r[3]) == (producer, width, tile)) for tile in (0, 64, N)]
            print(producer, width, *(round(v, 2) for v in medians))


if __name__ == "__main__":
    main()
