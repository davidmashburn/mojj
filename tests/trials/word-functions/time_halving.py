"""Balanced adjacent pairs after warmup, one host. Ratio is expanded / counted."""
from pathlib import Path
from random import Random
from statistics import median
import csv
import subprocess
from derive import derive, read

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "build/word-functions"
SOURCE = Path(__file__).with_suffix(".mojo")
REPS = 64


def main():
    phrase = derive(read("modifier twice f is f of f\nprobe is halve twice twice twice"), "probe")
    assert f'comptime EXPANDED = "{phrase}"' in SOURCE.read_text()
    OUT.mkdir(parents=True, exist_ok=True)
    binary = OUT / "time_halving"
    subprocess.run(["pixi", "run", "--locked", "mojo", "build", "--fp-mode", "contract=off",
                    "-I", "src", str(SOURCE), "-o", str(binary)], cwd=ROOT, check=True)
    rng = Random(412)
    with (OUT / "halving-timings.csv").open("w") as stream:
        writer = csv.writer(stream)
        writer.writerow(["length", "pair", "order", "expanded_batch_ns", "counted_batch_ns", "reps"])
        for size in (32, 256):
            pairs = ["ec", "ce"] * 6
            rng.shuffle(pairs)
            lines = subprocess.check_output([binary, str(size), str(REPS), "ecce" + "".join(pairs)],
                                            text=True, timeout=60).splitlines()[4:]
            assert len(lines) == 2*len(pairs)
            ratios = []
            for i, order in enumerate(pairs):
                samples = dict(line.split(",") for line in lines[2*i:2*i+2])
                assert "".join(samples) == order
                e, c = int(samples["e"]), int(samples["c"])
                writer.writerow([size, i, order, e, c, REPS])
                ratios.append(e/c)
            print(f"{size} elements: median paired expanded/counted {median(ratios):.2f}, "
                  f"range {min(ratios):.2f} to {max(ratios):.2f}")


if __name__ == "__main__":
    main()
