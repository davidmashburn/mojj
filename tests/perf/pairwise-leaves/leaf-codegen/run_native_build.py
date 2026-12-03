#!/usr/bin/env python3
"""Clock-free native Linux build/check for leaf throughput binaries.

This is not the frozen leaf-timing protocol: no measurement phase, no idle
attestation, and no claim that CI substitutes for same-boot manual review.
"""
import argparse
import csv
import datetime as dt
import hashlib
import json
import os
import platform
import shutil
import sys
from pathlib import Path

from corpus_gates import counts, historical, matrix
from design import MODES, BuildStatus
from guarded import Guard

ROOT = Path(__file__).resolve().parent
sha = lambda p: hashlib.sha256(Path(p).read_bytes()).hexdigest()

EXPERIMENT_FILES = (
    "README.md",
    "candidates.mojo",
    "counted_candidates.mojo",
    "counter.c",
    "counts.mojo",
    "historical-probe.mojo",
    "matrix.mojo",
    "minimal.mojo",
    "native_trial.py",
    "summarize.py",
)


def verify_manifest(scratch):
    expected = json.loads((scratch / "INPUTS.json").read_text())
    for name, digest in expected.items():
        if sha(scratch / name) != digest:
            raise ValueError("input checksum mismatch: " + name)
    return sha(scratch / "INPUTS.json")


def build(args, g, scratch, out, env):
    g.run([args.mojo, "--version"], "mojo-version", scratch)
    version = (out / "mojo-version.stdout").read_text() + (out / "mojo-version.stderr").read_text()
    if "1.1.0 (8189361e)" not in version:
        raise ValueError("pinned Mojo 1.1.0 (8189361e) required")
    g.run(["lscpu"], "lscpu", scratch)
    g.run([args.cc, "--version"], "cc-version", scratch)
    g.run([args.objdump, "--version"], "objdump-version", scratch)
    g.run([args.cc, "-O2", "-fPIC", "-c", scratch / "timing_support.c", "-o", out / "timing_support.o"], "cc-timing", scratch)
    g.run([args.cc, "-fPIC", "-c", scratch / "counter.c", "-o", out / "counter.o"], "cc-counter", scratch)
    shutil.copyfile(scratch / "historical-probe.mojo", out / "probe.mojo")
    results = {}
    for mode in MODES:
        flags = [] if str(mode) == "default" else ["--fp-mode", "contract=off"]
        common = [args.mojo, "build", *flags, "-I", scratch / "src", "-I", scratch]
        for name, source in [
            ("historical", out / "probe.mojo"),
            ("minimal", scratch / "minimal.mojo"),
            ("matrix", scratch / "matrix.mojo"),
            ("counts", scratch / "counts.mojo"),
            ("throughput", scratch / "throughput.mojo"),
        ]:
            g.check()
            link = []
            if name == "throughput":
                link = ["-Xlinker", out / "timing_support.o"]
            if name == "counts":
                link = [
                    "-Xlinker",
                    out / "counter.o",
                    "-Xlinker",
                    "--wrap=KGEN_CompilerRT_AlignedAlloc",
                    "-Xlinker",
                    "--wrap=KGEN_CompilerRT_AlignedFree",
                ]
            binary = out / (name + "-" + str(mode))
            g.run([*common, *link, source, "-o", binary], "build-" + name + "-" + str(mode), scratch)
            g.run([binary, *(["--check"] if name == "throughput" else [])], name + "-" + str(mode), scratch)
        h = historical(out / f"historical-{mode}.stdout")
        m = matrix(out / f"matrix-{mode}.stdout")
        c = counts(out / f"counts-{mode}.stdout")
        if h["direct_bad"] <= 0 or not all(
            s["direct_bad"] > 0 and all(v == 0 for v in s["candidate_bad"].values()) for s in m["suites"].values()
        ):
            raise ValueError("aggregate reproduction or A-D corpus gate failed")
        checked = list(csv.reader((out / f"throughput-{mode}.stdout").open()))
        if [int(r[1]) for r in checked if r[0] == "check"] != list(range(9)) or ["negative_sink", "PASS"] not in checked:
            raise ValueError("throughput preflight/sink gate incomplete")
        results[str(mode)] = {
            "historical": h,
            "matrix": m,
            "counts": c,
            "timing_oracles": {r[1]: r[2] for r in checked if r[0] == "check"},
        }
        g.run(
            [*common, "--emit", "asm", scratch / "throughput.mojo", "-o", out / f"throughput-{mode}.s"],
            "asm-throughput-" + str(mode),
            scratch,
        )
        g.run([args.objdump, "-d", "--no-show-raw-insn", out / f"throughput-{mode}"], "elf-throughput-" + str(mode), scratch)
        g.run([args.objdump, "--syms", out / f"throughput-{mode}"], "syms-throughput-" + str(mode), scratch)
        g.run([args.objdump, "-d", "--no-show-raw-insn", out / "timing_support.o"], "elf-timing-support-" + str(mode), scratch)
    g.run(
        [sys.executable, ROOT / "audit_codegen.py", out, out / "codegen", "--stem", "throughput", "--objdump", args.objdump],
        "codegen-edge-gate",
        scratch,
    )
    g.run([sys.executable, ROOT / "codegen_loops.py", out], "codegen-loop-shape-gate", scratch)
    g.run(
        [sys.executable, ROOT / "selfcheck.py", "--analysis-negative-only", "--out", out / "analyzer-check"],
        "analyzer-negative-gate",
        scratch,
    )
    files = {
        str(p.relative_to(out)): sha(p)
        for p in sorted(out.rglob("*"))
        if p.is_file() and p.name not in ("REVIEW-BUNDLE.json", "result.json")
    }
    bundle = {
        "status": BuildStatus.REVIEW_REQUIRED,
        "scope": "BUILD_CHECK_ONLY_NOT_TIMING_PROTOCOL",
        "input_manifest_sha256": verify_manifest(scratch),
        "results": results,
        "files": files,
        "required_review": [
            "Actual one shared _ListSource specialization and eager/leaf/replay edges in BOTH assembly and exact ELF",
            "A recursive physical operands versus List; D guard/replay; root +0 and one mean divide",
            "Timed repetition loop calls external barrier, evaluate and integer sink; no hoisting; C separate object, no LTO",
            "Inspect CPU/OS/toolchain/flags and all correctness logs; CI does not attest idle host",
        ],
        "measurement_authorized": False,
        "idle_attested": False,
        "timing_phase": "FORBIDDEN_ON_THIS_ARTIFACT",
    }
    (out / "REVIEW-BUNDLE.json").write_text(json.dumps(bundle, indent=2) + "\n")
    (out / "result.json").write_text(
        json.dumps(
            {
                "status": "NATIVE_BUILD_CHECK_PASS",
                "scope": bundle["scope"],
                "bundle_sha256": sha(out / "REVIEW-BUNDLE.json"),
            },
            indent=2,
        )
        + "\n",
    )
    print("Native build/check PASS; codegen review required. Bundle SHA256:", sha(out / "REVIEW-BUNDLE.json"))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--mojo", required=True, type=Path)
    p.add_argument("--stop-root", required=True, type=Path)
    p.add_argument("--deadline", required=True)
    p.add_argument("--out", required=True, type=Path)
    p.add_argument("--scratch", type=Path, help="flat scratch tree with src/ and experiment readers; defaults to staged driver directory")
    p.add_argument("--cc", default="cc")
    p.add_argument("--objdump", default="objdump")
    p.add_argument("--cpu", type=int, help="optional pinned CPU for affinity; omit for whole-affinity build/check")
    args = p.parse_args()
    if platform.system() != "Linux" or platform.machine() not in ("x86_64", "amd64"):
        p.error("native Linux x86_64 required for this build/check artifact")
    if not args.mojo.is_file() or not args.stop_root.is_dir():
        p.error("Mojo executable and stop-root must already exist")
    if args.out.exists():
        p.error("new output directory required; do not overwrite a registered run")
    scratch = (args.scratch or ROOT).resolve()
    if not (scratch / "src").is_dir():
        p.error(f"scratch must contain src/: {scratch}")
    for name in EXPERIMENT_FILES:
        if not (scratch / name).is_file():
            p.error(f"missing experiment reader at scratch: {name}")
    for name in ("throughput.mojo", "timing_support.c", "PROVENANCE.json", "INPUTS.json"):
        if not (scratch / name).is_file() and not (ROOT / name).is_file():
            p.error("missing harness file: " + name)
    if ROOT != scratch:
        p.error("run the driver from its staged scratch tree")
    args.mojo = args.mojo.resolve()
    args.stop_root = args.stop_root.resolve()
    args.out = args.out.resolve()
    if args.cpu is not None:
        if args.cpu not in os.sched_getaffinity(0):
            p.error("CPU outside allowed affinity")
        os.sched_setaffinity(0, {args.cpu})
    env = os.environ.copy()
    env["PATH"] = str(args.mojo.parent) + ":" + env.get("PATH", "")
    env["MODULAR_TELEMETRY_ENABLED"] = "0"
    g = Guard(args.stop_root, args.deadline, 180, args.out, env)
    try:
        manifest = verify_manifest(scratch)
        g.check()
        (args.out / "environment.json").write_text(
            json.dumps(
                {
                    "utc": dt.datetime.now(dt.timezone.utc).isoformat(),
                    "platform": platform.platform(),
                    "uname": list(platform.uname()),
                    "cpuinfo": Path("/proc/cpuinfo").read_text(),
                    "boot_id": Path("/proc/sys/kernel/random/boot_id").read_text().strip(),
                    "affinity": sorted(os.sched_getaffinity(0)),
                    "loadavg": list(os.getloadavg()),
                    "native_attested": True,
                    "idle_attested": False,
                    "build_only": True,
                    "phase": "build-check",
                    "input_manifest_sha256": manifest,
                    "argv": sys.argv,
                    "product": json.loads((ROOT / "PROVENANCE.json").read_text())["product"],
                    "experiment": json.loads((ROOT / "PROVENANCE.json").read_text())["experiment"],
                },
                indent=2,
            )
            + "\n",
        )
        build(args, g, scratch, args.out, env)
        g.check()
    except BaseException as exc:
        (args.out / "INCOMPLETE.txt").write_text(str(exc) + "\n")
        print("HOLD: " + str(exc), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
