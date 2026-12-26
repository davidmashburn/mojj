#!/usr/bin/env python3
"""Time the real Mojj prompt, its original phrase session, and an appended replay."""

import time

ENTRY_NS = time.perf_counter_ns()

import argparse
from contextlib import nullcontext
import csv
import hashlib
import importlib.machinery
import importlib.util
import json
import os
from pathlib import Path
import platform
import resource
import signal
import statistics
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from enum import Enum

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SESSION = HERE.parent / "phrase-extensibility" / "examples.mojj"
EXPECTED = ["9.0", "9.0", "[3.0, -2.0, 4.0]", "9.0", "9.0", "5.0"]


class Phase(str, Enum):
    STARTUP = "startup"
    DEFINITION = "definition"
    FIRST_APPLICATION = "first_application"
    REUSE = "reuse"


class Cache(str, Enum):
    EMPTY = "empty"
    WARM = "warm"
    EXISTING = "existing"


class Outcome(str, Enum):
    COMPLETE = "complete"
    TIMEOUT = "timeout"


def command(args):
    return subprocess.check_output(args, cwd=ROOT, text=True).strip()


def fingerprint():
    paths = sorted((ROOT / "src").rglob("*.mojo"))
    paths += sorted((ROOT / "bin").glob("*.py")) + [ROOT / "bin" / "mojj"]
    return {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest()
            for path in paths}


def host():
    return {"utc": datetime.now(timezone.utc).isoformat(),
            "load_average": list(os.getloadavg())}


def cache_stats(path):
    files = [item for item in path.rglob("*") if item.is_file()]
    return {"files": len(files), "bytes": sum(item.stat().st_size for item in files)}


def worker(args):
    sys.path.insert(0, str(ROOT / "bin"))
    loader = importlib.machinery.SourceFileLoader("prompt_cli", str(ROOT / "bin" / "mojj"))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    cli = importlib.util.module_from_spec(spec)
    loader.exec_module(cli)
    lines = SESSION.read_text().splitlines()
    assert len(lines) == 11 and all(lines), "This probe expects the established 11-line session"
    events = []
    exchange = cli.exchange
    submit = cli.submit
    ready_ns = None
    pending = None
    seen = set()

    def checkpoint():
        args.worker.write_text(json.dumps({"worker_entry_ns": ENTRY_NS,
            "run_start_ns": run_start, "ready_ns": ready_ns,
            "events": events, "pending": pending, "completed": False}, indent=2) + "\n")

    def timed_exchange(proc, code, **options):
        nonlocal ready_ns
        result = exchange(proc, code, **options)
        if ready_ns is None:
            ready_ns = time.perf_counter_ns()
            checkpoint()
        return result

    def timed_submit(proc, sentence, modules, scope, **options):
        nonlocal pending
        index = len(events)
        assignment = cli.ASSIGN.fullmatch(sentence)
        expanded = cli.expand_verbs(assignment.group(2) if assignment else sentence, modules.verbs).strip()
        phase = Phase.DEFINITION if assignment else (
            Phase.REUSE if expanded in seen else Phase.FIRST_APPLICATION)
        if not assignment:
            seen.add(expanded)
        pending = {"pass": index // len(lines), "line": index % len(lines) + 1,
                   "phase": phase.value, "sentence": sentence, "expanded": expanded}
        checkpoint()
        start = time.perf_counter_ns()
        submit(proc, sentence, modules, scope, **options)
        end = time.perf_counter_ns()
        events.append({"pass": index // len(lines), "line": index % len(lines) + 1,
                       "phase": phase.value, "sentence": sentence, "expanded": expanded,
                       "start_ns": start, "end_ns": end, "elapsed_ns": end - start})
        pending = None
        checkpoint()

    cli.exchange = timed_exchange
    cli.submit = timed_submit
    run_start = time.perf_counter_ns()
    checkpoint()
    status = cli.run(iter(lines * (args.replays + 1)), SESSION.parent)
    run_end = time.perf_counter_ns()
    usage = resource.getrusage(resource.RUSAGE_CHILDREN)
    result = {"worker_entry_ns": ENTRY_NS, "run_start_ns": run_start,
              "ready_ns": ready_ns, "run_end_ns": run_end, "returncode": status,
              "child_user_seconds": usage.ru_utime, "child_system_seconds": usage.ru_stime,
              "events": events, "pending": None, "completed": True}
    args.worker.write_text(json.dumps(result, indent=2) + "\n")
    return status


def summarize(output):
    rows = []
    for path in sorted(output.glob("pair-*.json")):
        run = json.loads(path.read_text())
        if not run.get("completed"):
            continue
        cache = Cache(run["cache"])
        for event in run["events"]:
            event["phase"] = Phase(event["phase"])
        original = [event for event in run["events"] if event["pass"] == 0]
        phases = {phase: sum(event["elapsed_ns"] for event in original
                             if event["phase"] is phase)
                  for phase in (Phase.DEFINITION, Phase.FIRST_APPLICATION)}
        replay = [event for event in run["events"] if event["pass"] > 0
                  and event["phase"] is not Phase.DEFINITION]
        rows.append({"run": path.stem, "cache": cache.value,
                     "to_final_result_s": (original[-1]["end_ns"] - run["launch_ns"]) / 1e9,
                     "launcher_and_import_s": (run["run_start_ns"] - run["launch_ns"]) / 1e9,
                     "startup_s": (run["ready_ns"] - run["run_start_ns"]) / 1e9,
                     "definitions_s": phases[Phase.DEFINITION] / 1e9,
                     "first_applications_s": phases[Phase.FIRST_APPLICATION] / 1e9,
                     "original_reuse_s": sum(e["elapsed_ns"] for e in original if e["phase"] is Phase.REUSE) / 1e9,
                     "replay_application_median_s": statistics.median(e["elapsed_ns"] for e in replay) / 1e9,
                     "replay_applications_s": sum(e["elapsed_ns"] for e in replay) / 1e9,
                     "replay_definitions_s": sum(e["elapsed_ns"] for e in run["events"] if e["pass"] > 0 and e["phase"] is Phase.DEFINITION) / 1e9,
                     "teardown_s": (run["run_end_ns"] - run["events"][-1]["end_ns"]) / 1e9,
                     "full_process_s": (run["exit_ns"] - run["launch_ns"]) / 1e9})
    if not rows:
        print("No completed samples; inspect the saved checkpoint and manifest.")
        return
    with (output / "summary.csv").open("w", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=rows[0], lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    for cache in Cache:
        selected = [row for row in rows if row["cache"] == cache.value]
        if not selected:
            continue
        print(cache.value, f"n={len(selected)}")
        for key in rows[0]:
            if key.endswith("_s"):
                values = [row[key] for row in selected]
                print(f"  {key}: median={statistics.median(values):.6f}, range={min(values):.6f}..{max(values):.6f}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, nargs="?", default=HERE / "results")
    parser.add_argument("--pairs", type=int, default=1)
    parser.add_argument("--replays", type=int, default=1)
    parser.add_argument("--existing-cache", action="store_true",
                        help="use the existing cache for one fresh process per pair")
    parser.add_argument("--summarize", action="store_true")
    parser.add_argument("--worker", type=Path, help=argparse.SUPPRESS)
    args = parser.parse_args()
    if args.worker:
        return worker(args)
    if args.summarize:
        summarize(args.output)
        return 0
    if args.pairs < 1 or args.replays < 1:
        parser.error("pairs and replays must be positive")
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    if list(output.glob("pair-*.json")):
        parser.error("choose a new output directory; existing samples are preserved")
    manifest = {"started": host(), "platform": platform.platform(),
                "cpu": command(["sysctl", "-n", "machdep.cpu.brand_string"]),
                "logical_cpus": os.cpu_count(), "mojo": command(["pixi", "run", "--locked", "mojo", "--version"]),
                "python": sys.version, "git_head": command(["git", "rev-parse", "HEAD"]),
                "git_status": command(["git", "status", "--short"]),
                "source_before": fingerprint(), "session_sha256": hashlib.sha256(SESSION.read_bytes()).hexdigest(),
                "pairs": args.pairs, "replays": args.replays,
                "cache_policy": "Existing cache preserved" if args.existing_cache else
                    "Each pair gets a new MODULAR_CACHE_DIR; warm reuses it. No OS caches are purged."}
    (output / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    for pair in range(1, args.pairs + 1):
        context = nullcontext(None) if args.existing_cache else tempfile.TemporaryDirectory(prefix="cache-", dir=output)
        with context as cache_dir:
            env = dict(os.environ)
            if cache_dir is not None:
                env["MODULAR_CACHE_DIR"] = cache_dir
            reported = subprocess.check_output(["pixi", "run", "--locked", "mojo", "--print-cache-location"],
                                               cwd=ROOT, env=env, text=True).strip()
            if cache_dir is not None:
                assert Path(reported).is_relative_to(cache_dir), reported
            cache_path = Path(cache_dir or reported)
            for cache in ([Cache.EXISTING] if args.existing_cache else [Cache.EMPTY, Cache.WARM]):
                stem = f"pair-{pair}-{cache.value}"
                result_path = output / f"{stem}.json"
                before = host()
                before_cache = cache_stats(cache_path)
                argv = ["pixi", "run", "--locked", "python3", os.path.relpath(HERE / "run.py", ROOT),
                        "--worker", os.path.relpath(result_path, ROOT), "--replays", str(args.replays)]
                launch = time.perf_counter_ns()
                with subprocess.Popen(argv, cwd=ROOT, env=env, text=True,
                                      stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                      start_new_session=True) as proc:
                    outcome = Outcome.COMPLETE
                    try:
                        stdout, stderr = proc.communicate(timeout=300)
                    except subprocess.TimeoutExpired:
                        outcome = Outcome.TIMEOUT
                        os.killpg(proc.pid, signal.SIGTERM)
                        try:
                            stdout, stderr = proc.communicate(timeout=5)
                        except subprocess.TimeoutExpired:
                            os.killpg(proc.pid, signal.SIGKILL)
                            stdout, stderr = proc.communicate()
                    result = subprocess.CompletedProcess(argv, proc.returncode, stdout, stderr)
                exit_ns = time.perf_counter_ns()
                (output / f"{stem}.stdout").write_text(result.stdout)
                (output / f"{stem}.stderr").write_text(result.stderr)
                run = json.loads(result_path.read_text()) if result_path.exists() else {
                    "completed": False, "events": [], "pending": None}
                run.update({"cache": cache.value, "pair": pair, "launch_ns": launch,
                            "exit_ns": exit_ns, "command": argv, "host_before": before,
                            "host_after": host(), "cache_before": before_cache,
                            "cache_after": cache_stats(cache_path), "outcome": outcome.value,
                            "output_verified": result.returncode == 0 and result.stdout.splitlines() == EXPECTED * (args.replays + 1)})
                result_path.write_text(json.dumps(run, indent=2) + "\n")
                if outcome == Outcome.TIMEOUT:
                    manifest.update({"finished": host(), "source_after": fingerprint(), "outcome": outcome.value})
                    manifest["source_unchanged"] = manifest["source_before"] == manifest["source_after"]
                    (output / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
                    return 1
                assert run["output_verified"], (stem, result.stderr, result.stdout)
                assert len(run["events"]) == 11 * (args.replays + 1)
                print(f"{stem}: passed 11-line session and {args.replays} replay(s)", flush=True)
            if pair == args.pairs:
                before = host()
                start = time.perf_counter_ns()
                result = subprocess.run(["pixi", "run", "--locked", "mojj"], input=SESSION.read_text(),
                                        cwd=ROOT, env=env, text=True, capture_output=True, timeout=300)
                elapsed = time.perf_counter_ns() - start
                (output / "plain.stdout").write_text(result.stdout)
                (output / "plain.stderr").write_text(result.stderr)
                assert result.returncode == 0 and result.stdout.splitlines() == EXPECTED, result
                (output / "plain.json").write_text(json.dumps({"elapsed_ns": elapsed,
                    "command": ["pixi", "run", "--locked", "mojj"], "cache": cache.value,
                    "output_verified": True, "host_before": before, "host_after": host()}, indent=2) + "\n")
    manifest.update({"finished": host(), "source_after": fingerprint()})
    manifest["source_unchanged"] = manifest["source_before"] == manifest["source_after"]
    (output / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    summarize(output)
    return 0


if __name__ == "__main__":
    sys.exit(main())
