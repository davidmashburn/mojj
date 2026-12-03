"""Run balanced paired blocks; save all samples and deterministic percentile intervals."""
import argparse
import csv
import itertools
import random
import statistics
import subprocess
from collections import defaultdict
from pathlib import Path

NAMES = ["area", "variation", "abs_sum_control"]
METHODS = ["expr", "materialized", "hand"]

def summarize(rows):
    groups = defaultdict(dict)
    for row in rows:
        key = (row["phrase"], int(row["n"]), int(row["block"]))
        groups[key][row["method"]] = int(row["elapsed_ns"]) / int(row["reps"])
    rng = random.Random(9372)
    for name, n in sorted({(k[0], k[1]) for k in groups}):
        blocks = [b for (p, size, _), b in groups.items() if (p, size) == (name, n)]
        for method in METHODS[:2]:
            ratios = [b[method] / b["hand"] for b in blocks]
            bootstrap = sorted(statistics.median(rng.choices(ratios, k=len(ratios))) for _ in range(10000))
            print(name, n, method, len(ratios), f"{statistics.median(b[method] for b in blocks):.2f}",
                  f"{statistics.median(b['hand'] for b in blocks):.2f}", f"{statistics.median(ratios):.3f}",
                  f"{bootstrap[249]:.3f}", f"{bootstrap[9749]:.3f}", sep=",")

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path)
    parser.add_argument("samples", type=Path)
    parser.add_argument("--summarize", action="store_true")
    parser.add_argument("--blocks", type=int, default=12)
    parser.add_argument("--seed", type=int, default=493772)
    parser.add_argument("--sizes", type=int, nargs="+", default=[32, 8192])
    args = parser.parse_args()
    if not args.summarize:
        if args.blocks < 6 or args.blocks % 6:
            parser.error("blocks must be a positive multiple of 6")
        rng = random.Random(args.seed)
        schedule = []
        for p, n in itertools.product(range(3), args.sizes):
            orders = list(itertools.permutations("012")) * (args.blocks // 6)
            rng.shuffle(orders)
            schedule.extend((p, n, b, "".join(order)) for b, order in enumerate(orders))
        rng.shuffle(schedule)
        with args.samples.open("w", newline="") as stream:
            writer = csv.writer(stream)
            writer.writerow(("phrase", "n", "block", "position", "method", "reps", "elapsed_ns", "mean_sink"))
            for phrase, n, block, order in schedule:
                raw = subprocess.check_output([str(args.binary.resolve()), str(phrase), str(n), order], text=True)
                batch = list(csv.reader(raw.splitlines()))
                assert [r[2] for r in batch] == list(order) and len({r[-1] for r in batch}) == 1, batch
                for position, (p, size, method, reps, elapsed, sink) in enumerate(batch):
                    assert (int(p), int(size)) == (phrase, n)
                    writer.writerow((NAMES[phrase], n, block, position, METHODS[int(method)], reps, elapsed, sink))
                stream.flush()
    with args.samples.open() as stream:
        print("phrase,n,method,blocks,median_ns,hand_ns,ratio,ci_low,ci_high")
        summarize(list(csv.DictReader(stream)))

if __name__ == "__main__":
    main()
