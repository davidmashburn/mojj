#!/usr/bin/env python3
"""Bounded native Linux research repeat; no product-tree edits or downloads."""
import argparse
from collections import defaultdict
import csv
from datetime import datetime, timezone
from enum import IntEnum, StrEnum
import hashlib
import io
import json
import math
import os
from pathlib import Path
import platform
import signal
import statistics as stats
import subprocess
import tarfile
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
BASE = "50433693590f5101e653906567758e1f9bbbac25"
SEED = "38a0100fbd84308bf25692e07f9e9dbb807f61bb"
MODES = ("default", "contract-off")
SEEDS = (117, 261, 501)
BLOCKS = 12
TARGET_NS = 5_000_000
MIN_NS = 250_000
MAX_NS = 250_000_000
MAX_REPS = 100_000
BUDGET_SECONDS = 660
REPLAY_ROWS = 5538
MASK = (1 << 64) - 1


class Case(IntEnum):
    FINITE = 0
    SINGLE_QUIET = 1
    SINGLE_SIGNALING = 2
    CONFLICT_AB = 3
    CONFLICT_BA = 4


class Arm(StrEnum):
    BASELINE_EAGER = "baseline-eager"
    BASELINE_COMPILED = "baseline-compiled"
    CANDIDATE_EAGER = "candidate-eager"
    CANDIDATE_COMPILED = "candidate-compiled"


class Decision(StrEnum):
    INCONCLUSIVE = "hold-inconclusive-or-no-useful-gain"
    FALLBACK = "finite-gain-merits-fallback-work-no-promotion"
    GUARDS = "finite-gain-merits-guard-work-no-promotion"
    FOLLOWUP = "merits-independent-repeat-and-full-validation"


ARMS = tuple(Arm)
A, B, C, D = ARMS
# Four-sequence Williams design: each arm occupies every position, and each
# ordered predecessor pair occurs once. Repeat once per input seed.
ORDERS = ((A, B, D, C), (B, C, A, D), (C, D, B, A), (D, A, C, B))
FIELDS = ("mode", "n", "case", "mean", "seed", "block", "position", "arm",
          "reps", "ns", "sink", "wanted", "oracle", "first_bits", "last_bits")
CELLS = tuple((n, case, mean) for n in (0, 32, 8192, 65536)
              for case in Case if n or case == Case.FINITE for mean in (0, 1))


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2) + "\n")


def uint64(value):
    # Never parse bit patterns as floats: NaN sign/payload bits are evidence.
    if not isinstance(value, str) or not value.isascii() or not value.isdecimal():
        raise ValueError("non-integer UInt64 field")
    result = int(value)
    if not 0 <= result <= MASK:
        raise ValueError("out-of-range UInt64 field")
    return result


def nan_bits(bits):
    return bits & 0x7fffffffffffffff > 0x7ff0000000000000


def parse_sample(text, n, case, mean, seed, reps, compiled, timed):
    rows = list(csv.DictReader(io.StringIO(text)))
    if len(rows) != 1:
        raise ValueError("expected exactly one sample row")
    row = rows[0]
    expected = dict(n=n, case=int(case), mean=mean, seed=seed, reps=reps, compiled=compiled)
    if any(int(row[k]) != v for k, v in expected.items()):
        raise ValueError("sample input/arm/repetition mismatch")
    ns = int(row["ns"])
    if (timed and ns <= 0) or (not timed and ns != 0):
        raise ValueError("invalid clock field")
    bits = {k: uint64(row[k]) for k in ("sink", "wanted", "oracle", "first_bits", "last_bits")}
    if bits["sink"] != bits["wanted"]:
        raise ValueError("bitwise rolling sink mismatch")
    expect_nan = case != Case.FINITE or (n == 0 and mean == 1)
    if any(nan_bits(bits[k]) != expect_nan for k in ("first_bits", "last_bits")):
        raise ValueError("unexpected result class")
    return row


def replay_bits(text):
    lines = text.splitlines()
    if not lines or lines[-1] != "log_expit map-reduce replay passed":
        raise ValueError("missing replay completion marker")
    results = []
    for line in lines[:-1]:
        tag, phrase, eager, compiled = line.split(",")
        if tag != "bits" or phrase not in ("numpy_sum of scipy_special_log_expit", "numpy_mean of scipy_special_log_expit"):
            raise ValueError("unexpected replay row")
        if uint64(eager) != uint64(compiled):
            raise ValueError("replay eager/compiled bit mismatch")
        results.append((phrase, eager, compiled))
    if len(results) != REPLAY_ROWS or not any(nan_bits(uint64(r[1])) for r in results):
        raise ValueError("incomplete replay transcript")
    return results


def validate(samples):
    groups = defaultdict(dict)
    for row in samples:
        key = (row["mode"], int(row["n"]), Case(int(row["case"])), int(row["mean"]), int(row["block"]))
        mode, n, case, mean, block = key
        arm = Arm(row["arm"])
        if mode not in MODES or (n, case, mean) not in CELLS or not 0 <= block < BLOCKS:
            raise ValueError("unexpected sample cell/block")
        position = int(row["position"])
        if arm in groups[key] or position not in range(4) or ORDERS[block % 4][position] != arm:
            raise ValueError("duplicate arm or incorrect counterbalance")
        if int(row["seed"]) != SEEDS[block // 4] or not 1 <= int(row["reps"]) <= MAX_REPS or int(row["ns"]) <= 0:
            raise ValueError("invalid input seed/repetitions/clock")
        for field in ("sink", "wanted", "oracle", "first_bits", "last_bits"):
            uint64(row[field])
        if row["sink"] != row["wanted"]:
            raise ValueError("sink mismatch")
        expect_nan = case != Case.FINITE or (n == 0 and mean == 1)
        if any(nan_bits(uint64(row[k])) != expect_nan for k in ("first_bits", "last_bits")):
            raise ValueError("unexpected sample result class")
        groups[key][arm] = row
    expected = {(mode, *cell, block) for mode in MODES for cell in CELLS for block in range(BLOCKS)}
    if set(groups) != expected:
        raise ValueError("missing cells or blocks")
    for entries in groups.values():
        if set(entries) != set(ARMS):
            raise ValueError("incomplete four-arm block")
        for field in ("seed", "reps", "sink", "wanted", "oracle", "first_bits", "last_bits"):
            if len({row[field] for row in entries.values()}) != 1:
                raise ValueError(f"cross-arm bit/input mismatch: {field}")
    return groups


def comparison(blocks, control, candidate):
    ratios = []
    by_order = defaultdict(list)
    per_call = {control: [], candidate: []}
    durations = []
    for entries in blocks:
        a, b = entries[control], entries[candidate]
        av = int(a["ns"]) / int(a["reps"])
        bv = int(b["ns"]) / int(b["reps"])
        ratio = av / bv
        ratios.append(ratio)
        by_order[int(a["position"]) < int(b["position"])].append(ratio)
        per_call[control].append(av)
        per_call[candidate].append(bv)
        durations.extend((int(a["ns"]), int(b["ns"])))
    median = stats.median(ratios)
    q1, _, q3 = stats.quantiles(ratios, n=4, method="inclusive")
    orders = [stats.median(v) for v in by_order.values()]
    credible = (MIN_NS <= min(durations) and max(durations) <= MAX_NS
                and (q3 - q1) / median <= 0.25 and len(orders) == 2)
    return dict(median_control_ns_call=stats.median(per_call[control]),
                median_candidate_ns_call=stats.median(per_call[candidate]),
                paired_median_ratio=median, paired_median_saved_ns_call=stats.median(
                    x - y for x, y in zip(per_call[control], per_call[candidate])),
                ratios=ratios, relative_iqr=(q3-q1)/median,
                order_medians=orders, credible=credible,
                useful_gain=credible and median >= 1.10 and sum(x >= 1.05 for x in ratios) >= 10 and min(orders) >= 1.05,
                within_five_percent=credible and 1/1.05 <= median <= 1.05
                    and sum(1/1.10 <= x <= 1.10 for x in ratios) >= 10
                    and all(1/1.10 <= x <= 1.10 for x in orders),
                fallback_acceptable=credible and median >= 1/1.10
                    and sum(x >= 1/1.15 for x in ratios) >= 10 and min(orders) >= 1/1.15,
                no_material_regression=credible and median >= 1/1.05
                    and sum(x >= 1/1.10 for x in ratios) >= 10 and min(orders) >= 1/1.10)


def summarize(groups, host_credible):
    cells = []
    for mode in MODES:
        for n, case, mean in CELLS:
            blocks = [groups[mode, n, case, mean, b] for b in range(BLOCKS)]
            controls = comparison(blocks, A, C)
            baseline = comparison(blocks, A, B)
            expression = comparison(blocks, B, D)
            eager = comparison(blocks, C, D)
            cells.append(dict(mode=mode, n=n, case=case.name, mean=bool(mean),
                              eager_control=controls, baseline_expression_control=baseline,
                              expression_comparison=expression, candidate_vs_eager=eager,
                              credible=host_credible and controls["within_five_percent"]
                                  and baseline["within_five_percent"] and expression["credible"] and eager["credible"]))
    large = [c for c in cells if c["n"] >= 8192]
    finite = [c for c in large if c["case"] == Case.FINITE.name]
    single = [c for c in large if c["case"] in (Case.SINGLE_QUIET.name, Case.SINGLE_SIGNALING.name)]
    conflict = [c for c in large if c["case"] in (Case.CONFLICT_AB.name, Case.CONFLICT_BA.name)]
    finite_gain = all(c["credible"] and c["expression_comparison"]["useful_gain"]
                      and c["candidate_vs_eager"]["useful_gain"] for c in finite)
    nan_acceptable = all(c["credible"] and c["expression_comparison"]["no_material_regression"] for c in single)
    fallback = all(c["credible"] and c["expression_comparison"]["fallback_acceptable"] for c in conflict)
    small_ok = all(c["credible"] and c["expression_comparison"]["no_material_regression"] for c in cells if c["n"] <= 32)
    decision = Decision.INCONCLUSIVE
    if finite_gain:
        if not fallback:
            decision = Decision.FALLBACK
        elif not nan_acceptable or not small_ok:
            decision = Decision.GUARDS
        else:
            decision = Decision.FOLLOWUP
    return dict(cells=cells, finite_gain=finite_gain, single_nan_acceptable=nan_acceptable,
                conflicting_nan_fallback_acceptable=fallback, small_acceptable=small_ok,
                decision=decision, production_promotion=False,
                scope="one shared hosted VM; within-run research evidence only")


def protocol():
    return dict(base=BASE, seed=SEED, modes=MODES, cells=[(n, c.name, m) for n,c,m in CELLS],
                arms=ARMS, orders=ORDERS, seeds=SEEDS, blocks=BLOCKS,
                target_ns=TARGET_NS, min_ns=MIN_NS, max_ns=MAX_NS, max_reps=MAX_REPS,
                calibration_attempts=2, budget_seconds=BUDGET_SECONDS,
                compile_timeout_seconds=70, replay_timeout_seconds=40, observation_timeout_seconds=12,
                semantics="exact UInt64 equality within each FP mode, across all four arms; NaNs included",
                gates="fixed in comparison()/summarize() and README; never retry/select blocks after results")


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--output", type=Path, required=True)
    args = cli.parse_args()
    if platform.system() != "Linux" or platform.machine() != "x86_64":
        raise SystemExit("native x86-64 Linux only; no workstation timings")
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    deadline = time.monotonic() + BUDGET_SECONDS
    env = dict(os.environ, MODULAR_TELEMETRY_ENABLED="0")
    samples, calibrations = [], []
    write_json(out / "protocol.json", protocol())

    def record_command(entry):
        with (out/"commands.jsonl").open("a") as stream:
            stream.write(json.dumps(entry) + "\n")

    def command(argv, label, limit=12):
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise TimeoutError("eleven-minute driver budget exhausted")
        argv = list(map(str, argv))
        entry = dict(label=label, argv=argv, started_at=datetime.now(timezone.utc).isoformat())
        record_command(entry)
        with (out/f"{label}.stdout").open("w") as stdout, (out/f"{label}.stderr").open("w") as stderr:
            with subprocess.Popen(argv, cwd=ROOT, env=env, stdout=stdout, stderr=stderr, start_new_session=True) as proc:
                try:
                    code = proc.wait(timeout=min(limit, remaining))
                except subprocess.TimeoutExpired:
                    os.killpg(proc.pid, signal.SIGKILL)
                    proc.wait()
                    entry["timeout"] = True
                    record_command(entry)
                    raise
        entry.update(returncode=code, finished_at=datetime.now(timezone.utc).isoformat())
        record_command(entry)
        if code:
            raise subprocess.CalledProcessError(code, argv)
        return (out/f"{label}.stdout").read_text()

    def save_samples():
        with (out/"samples.csv").open("w", newline="") as stream:
            writer = csv.DictWriter(stream, FIELDS)
            writer.writeheader()
            writer.writerows(samples)

    try:
        head = command(["git", "rev-parse", "HEAD"], "head").strip()
        command(["git", "merge-base", "--is-ancestor", SEED, head], "seed-check")
        for reference, label in (("HEAD", "dirty-product"), (BASE, "base-product")):
            if command(["git", "diff", reference, "--", "src", "pixi.toml", "pixi.lock"], label):
                raise ValueError("library/toolchain must match base exactly")
        cpu = min(os.sched_getaffinity(0))
        metadata = dict(at=datetime.now(timezone.utc).isoformat(), head=head, base=BASE, seed=SEED,
                        cpu_affinity=[cpu], platform=platform.platform(),
                        host_class="standard ubuntu-24.04 hosted VM; not dedicated bare metal",
                        github={k:env.get(k) for k in ("GITHUB_RUN_ID", "GITHUB_RUN_ATTEMPT", "GITHUB_SHA", "ImageOS", "ImageVersion", "RUNNER_ARCH")})
        for label, argv in (("compiler", ["mojo", "--version"]), ("pixi", ["pixi", "--version"]),
                            ("lscpu", ["lscpu", "--json"]), ("status", ["git", "status", "--short"])):
            metadata[label] = command(argv, label).strip()
        if not metadata["compiler"].startswith("Mojo 1.1.0 "):
            raise ValueError("expected the pinned Mojo 1.1.0 compiler")
        for filename in ("/proc/cpuinfo", "/proc/self/status", "/proc/loadavg", "/proc/stat"):
            (out/(Path(filename).name+".txt")).write_text(Path(filename).read_text())
        metadata["source_sha256"] = {str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest()
                                     for p in [ROOT/"pixi.toml", ROOT/"pixi.lock", *sorted(HERE.glob("*.*"))] if p.is_file()}
        write_json(out/"environment.json", metadata)
        provenance = json.loads((HERE/"provenance.json").read_text())
        if hashlib.sha256((HERE/"candidate-source.mojo").read_bytes()).hexdigest() != provenance["original_m4_files_sha256"]["candidate-source.mojo"]:
            raise ValueError("candidate differs from existing M4 candidate")
        command(["python3", "-m", "unittest", "discover", "-s", HERE, "-p", "test_*.py"], "driver-tests", 30)
        # Archives never touch the checkout. Candidate differs in exactly one file.
        archive = out/"base.tar"
        command(["git", "archive", "-o", archive, BASE, "src"], "archive")
        trees = {}
        for arm in ("baseline", "candidate"):
            tree = out/arm
            tree.mkdir()
            with tarfile.open(archive) as tar:
                tar.extractall(tree, filter="data")
            trees[arm] = tree/"src"
        target = Path("mojj/_mapped_numpy_sum.mojo")
        (trees["candidate"]/target).write_bytes((HERE/"candidate-source.mojo").read_bytes())
        hashes = {arm:{str(p.relative_to(tree)):hashlib.sha256(p.read_bytes()).hexdigest()
                       for p in sorted(tree.rglob("*")) if p.is_file()} for arm,tree in trees.items()}
        if set(hashes["baseline"]) != set(hashes["candidate"]) or [p for p in hashes["baseline"] if hashes["baseline"][p] != hashes["candidate"][p]] != [str(target)]:
            raise ValueError("unexpected candidate library delta")
        write_json(out/"library-sha256.json", hashes)
        binaries = {}
        replay_records = {}
        for mode in MODES:
            flags = [] if mode == MODES[0] else ["--fp-mode", "contract=off"]
            for arm in ("baseline", "candidate"):
                for source in ("trial", "replay"):
                    binary = out/f"{source}-{mode}-{arm}"
                    command(["mojo", "build", *flags, "-I", trees[arm], HERE/f"{source}.mojo", "-o", binary], f"build-{source}-{mode}-{arm}", 70)
                    binaries[mode,arm,source] = binary
                text = command([binaries[mode,arm,"replay"], *(["selected"] if arm == "candidate" else [])], f"replay-{mode}-{arm}", 40)
                replay_records[mode,arm] = replay_bits(text)
            if replay_records[mode,"baseline"] != replay_records[mode,"candidate"]:
                raise ValueError("baseline/candidate replay transcript differs")
        write_json(out/"semantic-checks.json", {m:dict(rows=len(replay_records[m,"baseline"]), exact=True) for m in MODES})
        write_json(out/"binary-sha256.json", {p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in binaries.values()})

        def observe(mode, cell, seed, reps, arm, label, timed=True):
            n, case, mean = cell
            candidate = arm in (C,D)
            compiled = int(arm in (B,D))
            binary = binaries[mode,"candidate" if candidate else "baseline","trial"]
            text = command(["taskset", "-c", cpu, binary, n, int(case), seed, reps, compiled, mean, int(timed)], label)
            return parse_sample(text, n, case, mean, seed, reps, compiled, timed)

        # Untimed smoke on every cell/arm/mode before any timed calibration.
        for mode in MODES:
            for cell in CELLS:
                records = [observe(mode, cell, SEEDS[0], 17, arm, f"smoke-{mode}-{cell[0]}-{int(cell[1])}-{cell[2]}-{arm}", False) for arm in ARMS]
                if len({(r["sink"],r["oracle"]) for r in records}) != 1:
                    raise ValueError("cross-arm clock-free smoke differs")
        cpu_line = lambda: [int(x) for x in Path("/proc/stat").read_text().splitlines()[cpu+1].split()[1:9]]
        cpu_start = cpu_line()
        # Calibration takes the slowest arm; equal repetitions in the four-arm block.
        for mode in MODES:
            for cell_index, cell in enumerate(CELLS):
                reps = max(1, min(MAX_REPS, 100_000 // max(cell[0], 1)))
                for attempt in range(2):
                    order = ORDERS[(cell_index + attempt) % 4]
                    rows = [observe(mode, cell, SEEDS[0], reps, arm, f"cal-{mode}-{cell_index}-{attempt}-{arm}") for arm in order]
                    slow = max(int(r["ns"]) for r in rows)
                    calibrations.append(dict(mode=mode, cell=cell_index, attempt=attempt, reps=reps, rows=rows))
                    reps = max(1, min(MAX_REPS, math.ceil(reps * TARGET_NS / slow)))
                write_json(out/"calibration.json", calibrations)
                for block in range(BLOCKS):
                    for position, arm in enumerate(ORDERS[block % 4]):
                        row = observe(mode, cell, SEEDS[block//4], reps, arm, f"sample-{mode}-{cell_index}-{block}-{position}")
                        row.pop("compiled")
                        row.update(mode=mode, block=block, position=position, arm=arm)
                        samples.append(row)
                    save_samples()
        cpu_end = cpu_line()
        ticks = [b-a for a,b in zip(cpu_start,cpu_end)]
        steal = ticks[7]/max(1,sum(ticks))
        write_json(out/"host-interval.json", dict(cpu=cpu, start=cpu_start, end=cpu_end, steal_fraction=steal, credible=steal <= 0.01))
        summary = summarize(validate(samples), steal <= 0.01)
        write_json(out/"summary.json", summary)
        write_json(out/"COMPLETE.json", dict(at=datetime.now(timezone.utc).isoformat(), rows=len(samples),
                                            semantic_checks=True, decision=summary["decision"], production_promotion=False))
    except BaseException as exc:
        save_samples()
        write_json(out/"FAILED.json", dict(type=type(exc).__name__, error=str(exc), partial_rows=len(samples)))
        raise


if __name__ == "__main__":
    main()
