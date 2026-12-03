#!/usr/bin/env python3
"""Synthetic controls for analyzer/guard mechanics on the build-only harness."""
import argparse
import collections
import csv
import datetime as dt
import json
import platform
import subprocess
import sys
import tempfile
from pathlib import Path

from analyze import analyze, validate
from design import Arm, schedule, FIELDS, sink_hash
from guarded import Guard

ROOT = Path(__file__).resolve().parent


def synthetic(kind="gain"):
    rows = []
    hashes = {}
    seen = collections.Counter()
    from design import CELLS, ATOMS

    for job in schedule():
        n, s, m = CELLS[job["cell"]]
        reps = max(1, ATOMS // n)
        bits = 0x7FF8000000000001 if s else 0x4011000000000000
        if (bits, reps) not in hashes:
            hashes[bits, reps] = sink_hash(bits, reps)
        k = (job["mode"], job["cell"])
        ordinal = seen[k]
        seen[k] += 1
        for pos, a in enumerate(job["order"]):
            ns = 5_000_000 if a == Arm.EAGER else 4_000_000
            if kind == "equality":
                ns = 5_000_000
            if kind == "regression" and s and a == Arm.NODE:
                ns = 6_000_000
            if kind == "drift" and ordinal >= 12:
                ns *= 2
            values = [
                job["mode"],
                job["cell"],
                job["block"],
                pos,
                a,
                n,
                s,
                int(m),
                reps,
                ns,
                bits,
                bits,
                reps,
                0,
                hashes[bits, reps],
            ]
            rows.append(dict(zip(FIELDS, map(str, values))))
    return rows


def reject(rows):
    try:
        validate(rows)
    except ValueError:
        return
    raise AssertionError("corrupt synthetic corpus accepted")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--analysis-negative-only", action="store_true")
    a = p.parse_args()
    a.out.mkdir(parents=True, exist_ok=False)
    rows = synthetic()
    validate(rows)
    corrupted = [r.copy() for r in rows]
    corrupted[0]["last_bits"] = str(int(corrupted[0]["last_bits"]) ^ 1)
    reject(corrupted)
    record = {"synthetic_complete_rows": len(rows), "injected_wrong_result_rejected": True}
    with (a.out / "synthetic.csv").open("w") as f:
        w = csv.DictWriter(f, fieldnames=FIELDS)
        w.writeheader()
        w.writerows(rows)
    deadline = (dt.datetime.now(dt.timezone.utc) + dt.timedelta(seconds=10)).isoformat()
    command = [
        sys.executable,
        ROOT / "analyze.py",
        a.out / "synthetic.csv",
        a.out / "must-not-exist.json",
        "--validate-only",
        "--inject-bitflip",
        "--stop-root",
        a.out,
        "--deadline",
        deadline,
    ]
    r = subprocess.run(command, capture_output=True, text=True)
    (a.out / "negative-cli.stderr").write_text(r.stderr)
    assert r.returncode != 0 and "oracle/count/sink gate failed" in r.stderr and not (a.out / "must-not-exist.json").exists()
    record["injected_CSV_bitflip_CLI_rejected"] = True
    if not a.analysis_negative_only:
        orders = collections.defaultdict(collections.Counter)
        for j in schedule():
            orders[j["mode"], j["cell"]][tuple(j["order"])] += 1
        assert len(orders) == 18 and all(sorted(v.values()) == [4] * 6 for v in orders.values())
        if platform.system() == "Darwin":
            r = subprocess.run(
                [
                    sys.executable,
                    ROOT / "run_native_build.py",
                    "--mojo",
                    sys.executable,
                    "--stop-root",
                    ROOT,
                    "--deadline",
                    "2026-12-03T12:27:00Z",
                    "--out",
                    a.out / "forbidden-run",
                ],
                capture_output=True,
                text=True,
            )
            assert r.returncode != 0 and "native Linux x86_64 required" in r.stderr and not (a.out / "forbidden-run").exists()
            record["Mac_native_build_rejected_before_output"] = "PASS"
        with tempfile.TemporaryDirectory(prefix="leaf-guard-") as temp:
            base = Path(temp)
            future = (dt.datetime.now(dt.timezone.utc) + dt.timedelta(seconds=10)).isoformat()
            for name in ("event.json", "closed"):
                (base / name).write_text("stop")
                try:
                    Guard(base, future, 5, base / "unused")
                except RuntimeError:
                    pass
                else:
                    raise AssertionError("marker ignored")
                (base / name).unlink()
    (a.out / "selfcheck.json").write_text(json.dumps(record, indent=2) + "\n")
    print(json.dumps(record))


if __name__ == "__main__":
    main()