"""Build the composable producers, check the results, and regenerate samples.csv."""
import csv
from pathlib import Path
import subprocess


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
BINARY = ROOT / "build/fusion-evaluation/composition"


def main():
    BINARY.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["pixi", "run", "mojo", "build", "--fp-mode", "contract=off", "-I", "src",
                    HERE / "probe.mojo", "-o", BINARY], cwd=ROOT, check=True)
    rows = []
    for n in (32, 1024, 8192):
        for sample in range(7):
            order = "reverse" if sample % 2 else "forward"
            output = subprocess.check_output([BINARY, str(n), order], text=True)
            records = list(csv.reader(output.splitlines()))
            for convolution in ("False", "True"):
                pair = [r for r in records if r[0] == convolution]
                assert len(pair) == 2 and {r[1] for r in pair} == {"False", "True"}
                assert pair[0][2:4] == pair[1][2:4] and pair[0][5] == pair[1][5]
            rows.extend([sample, *record] for record in records)
    with (HERE / "samples.csv").open("w", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(("sample", "convolution", "fused", "n", "reps", "total_ns", "checksum"))
        writer.writerows(rows)


if __name__ == "__main__":
    main()
