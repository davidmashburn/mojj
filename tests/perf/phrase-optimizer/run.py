#!/usr/bin/env python3
"""Build and run all 71 matched phrase/control comparisons in one process."""

import argparse
import csv
import hashlib
import json
import os
import platform
import shutil
import statistics
import subprocess
import time
from collections import defaultdict
from datetime import datetime, timezone
from pathlib import Path

from generate import generate

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
MATCHED_NAMES = {
    "numpy.diff", "numpy.var", "numpy.std", "numpy.linalg.norm", "scipy.linalg.norm",
    "scipy.integrate.trapezoid", "numpy.trapezoid", "scipy.spatial.distance.euclidean",
    "scipy.spatial.distance.sqeuclidean", "scipy.spatial.distance.cityblock", "scipy.stats.hmean",
}


def command_output(command):
    return subprocess.check_output(command, cwd=ROOT, text=True, stderr=subprocess.STDOUT).strip()


def fingerprint(path):
    return {str(file.relative_to(path)): hashlib.sha256(file.read_bytes()).hexdigest()
            for file in sorted(path.rglob("*.mojo"))}


def environment():
    cpu_command = ["sysctl", "-n", "machdep.cpu.brand_string"] if platform.system() == "Darwin" else ["uname", "-m"]
    return {
        "captured_utc": datetime.now(timezone.utc).isoformat(),
        "platform": platform.platform(), "machine": platform.machine(),
        "cpu": command_output(cpu_command), "load_average": os.getloadavg(),
        "git_head": command_output(["git", "rev-parse", "HEAD"]),
        "git_status": command_output(["git", "status", "--porcelain"]),
        "mojo": command_output(["pixi", "run", "mojo", "--version"]),
        "flags": ["--fp-mode", "contract=off"],
    }


def summarize(output):
    grouped = defaultdict(dict)
    accuracy = []
    with (output / "samples.csv").open() as handle:
        data = []
        for line in handle:
            if line.startswith("# accuracy,"):
                accuracy.append(line.strip().split(","))
            elif not line.startswith("#"):
                data.append(line)
    for row in csv.DictReader(data):
        key = (int(row["case_id"]), row["name"], int(row["size"]), int(row["sample"]))
        grouped[key][row["method"]] = float(row["ns_per_call"])
    cases = defaultdict(list)
    for (case, name, size, sample), methods in grouped.items():
        assert set(methods) == {"before", "after", "hand"}, (case, name, size, sample, methods)
        cases[(case, name, size)].append(methods)
    rows = []
    for (case, name, size), samples in sorted(cases.items()):
        rows.append({
            "case": case, "name": name, "size": size, "samples": len(samples),
            "before_ns": statistics.median(sample["before"] for sample in samples),
            "after_ns": statistics.median(sample["after"] for sample in samples),
            "hand_ns": statistics.median(sample["hand"] for sample in samples),
            "before_over_hand": statistics.median(sample["before"] / sample["hand"] for sample in samples),
            "after_over_hand": statistics.median(sample["after"] / sample["hand"] for sample in samples),
            "before_over_after": statistics.median(sample["before"] / sample["after"] for sample in samples),
            "before_ratio_min": min(sample["before"] / sample["hand"] for sample in samples),
            "before_ratio_max": max(sample["before"] / sample["hand"] for sample in samples),
            "after_ratio_min": min(sample["after"] / sample["hand"] for sample in samples),
            "after_ratio_max": max(sample["after"] / sample["hand"] for sample in samples),
        })
    assert len(rows) == 142, f"Expected 71 cases at 2 sizes, got {len(rows)}"
    assert len(accuracy) == 142 and all(row[-1] == "PASS" for row in accuracy), accuracy
    with (output / "summary.csv").open("w") as handle:
        writer = csv.DictWriter(handle, fieldnames=rows[0].keys())
        writer.writeheader()
        writer.writerows(rows)
    corpus = json.loads((HERE / "cases.json").read_text())
    summary = {
        "corpus_names": len(corpus),
        "distinct_phrases": len({case["phrase"] for case in corpus}),
        "matched_names": len(MATCHED_NAMES),
        "matched_distinct_phrases": len({case["phrase"] for case in corpus if case["name"] in MATCHED_NAMES}),
        "accuracy": f"{len(accuracy)}/142 initial shape, dtype and element checks; 142/142 perturbed checks",
        "sizes": {},
    }
    for size in sorted({row["size"] for row in rows}):
        subset = [row for row in rows if row["size"] == size]
        result = {}
        for threshold in [1.25, 2.0]:
            before = [row for row in subset if row["before_over_hand"] <= threshold]
            after = [row for row in subset if row["after_over_hand"] <= threshold]
            crossed = [row["name"] for row in subset if row["before_over_hand"] > threshold >= row["after_over_hand"]]
            lost = [row["name"] for row in subset if row["before_over_hand"] <= threshold < row["after_over_hand"]]
            result[str(threshold)] = {"before_count": len(before), "after_count": len(after), "newly_competitive": crossed, "no_longer_competitive": lost,
                                      "after_sample_range_spans_threshold": [row["name"] for row in subset if row["after_ratio_min"] <= threshold < row["after_ratio_max"]]}
        summary["sizes"][str(size)] = result
    summary["matched_11"] = {}
    for size in sorted({row["size"] for row in rows}):
        subset = [row for row in rows if row["size"] == size and row["name"] in MATCHED_NAMES]
        assert len(subset) == 11
        summary["matched_11"][str(size)] = {
            "names": [row["name"] for row in subset],
            "before_over_hand": [row["before_over_hand"] for row in subset],
            "after_over_hand": [row["after_over_hand"] for row in subset],
            "speedup": [row["before_over_after"] for row in subset],
            "before_ratio_median": statistics.median(row["before_over_hand"] for row in subset),
            "before_ratio_min": min(row["before_over_hand"] for row in subset),
            "before_ratio_max": max(row["before_over_hand"] for row in subset),
            "after_ratio_median": statistics.median(row["after_over_hand"] for row in subset),
            "after_ratio_min": min(row["after_over_hand"] for row in subset),
            "after_ratio_max": max(row["after_over_hand"] for row in subset),
            "speedup_median": statistics.median(row["before_over_after"] for row in subset),
            "speedup_min": min(row["before_over_after"] for row in subset),
            "speedup_max": max(row["before_over_after"] for row in subset),
            "regressions": [row["name"] for row in subset if row["before_over_after"] < 1.0],
        }
    (output / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    return summary


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--before-src", type=Path, help="preserved pre-optimizer src directory")
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--samples", type=int, default=12, help="multiple of six; covers every method order")
    parser.add_argument("--target-ns", type=int, default=2_000_000)
    parser.add_argument("--summarize-only", action="store_true")
    parser.add_argument("--rerun", action="store_true", help="reuse the already built and fingerprinted binary")
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    if args.summarize_only:
        print(json.dumps(summarize(output), indent=2))
        return
    if args.samples < 6 or args.samples % 6:
        parser.error("--samples must be a positive multiple of six")
    if not args.rerun:
        if args.before_src is None:
            parser.error("--before-src is required for a build")
        packages = output / "packages"
        packages.mkdir(exist_ok=True)
        shutil.copytree(args.before_src / "mojj", packages / "mojj_before")
        shutil.copytree(ROOT / "src" / "mojj", packages / "mojj")
        metadata = environment()
        metadata["before_source"] = str(args.before_src.resolve())
        metadata["before_files"] = fingerprint(packages / "mojj_before")
        metadata["after_files"] = fingerprint(packages / "mojj")
        metadata["corpus_sha256"] = hashlib.sha256((HERE / "cases.json").read_bytes()).hexdigest()
        metadata["samples"] = args.samples
        metadata["target_ns"] = args.target_ns
        (output / "metadata.json").write_text(json.dumps(metadata, indent=2) + "\n")
        generated = output / "benchmark.mojo"
        generate(generated)
        command = ["pixi", "run", "mojo", "build", "--fp-mode", "contract=off", "-I", str(packages), str(generated), "-o", str(output / "benchmark")]
        started = time.monotonic()
        with (output / "build.log").open("w") as handle:
            subprocess.run(command, cwd=ROOT, stdout=handle, stderr=subprocess.STDOUT, check=True)
        metadata["build_seconds"] = time.monotonic() - started
        metadata["command"] = command
        (output / "metadata.json").write_text(json.dumps(metadata, indent=2) + "\n")
    run_metadata = environment()
    run_metadata["samples"] = args.samples
    run_metadata["target_ns"] = args.target_ns
    started = time.monotonic()
    with (output / "samples.csv").open("w") as handle, (output / "stderr.log").open("w") as errors:
        subprocess.run([str(output / "benchmark"), str(args.samples), str(args.target_ns)], cwd=ROOT, stdout=handle, stderr=errors, check=True)
    run_metadata["run_seconds"] = time.monotonic() - started
    run_metadata["ending_load_average"] = os.getloadavg()
    (output / "run-metadata.json").write_text(json.dumps(run_metadata, indent=2) + "\n")
    print(json.dumps(summarize(output), indent=2))


if __name__ == "__main__":
    main()
