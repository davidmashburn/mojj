#!/usr/bin/env python3
"""Build, validate, and measure the isolated Float64 GEMM experiment."""
from __future__ import annotations

import argparse
import csv
import hashlib
import io
import json
import os
from pathlib import Path
import platform
import statistics
import subprocess
import tempfile
from datetime import datetime, timezone

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
SOURCE_FILES = ("trials.mojo", "accelerate.c", "run.py")
KEYS = ("m", "k", "n", "batch", "kernel", "scope")


def command(args: list[str], **kwargs) -> str:
    return subprocess.check_output(args, cwd=ROOT, text=True, **kwargs).strip()


def save_json(path: Path, value) -> None:
    path.write_text(json.dumps(value, indent=2) + "\n")


def inspect_sdk(sdk: Path) -> dict:
    headers = sdk / "System/Library/Frameworks/Accelerate.framework/Versions/A/Frameworks/vecLib.framework/Versions/A/Headers"
    blas_files = [headers / name for name in ("cblas.h", "cblas_new.h", "blas_new.h")]
    # Search the actual installed SDK, including modern interfaces, rather than
    # inferring the absence of a batch API from old web documentation.
    matches = []
    batch_gemm_lines = []
    for path in sorted(headers.rglob("*.h")):
        for number, line in enumerate(path.read_text(errors="replace").splitlines(), 1):
            lower = line.lower()
            if "gemm" in lower and "batch" in lower:
                batch_gemm_lines.append({"header": str(path.relative_to(sdk)), "line": number, "text": line.strip()})
            if any(token in line for token in ("BNNSMatMul(", "BNNSDataTypeFloat32 ", "BNNSDataTypeFloat16 ", "BNNSDataTypeBFloat16 ", "BLASSetThreading(", "BLASGetThreading()")):
                matches.append({"header": str(path.relative_to(sdk)), "line": number, "text": line.strip()})
    types_path = headers / "BNNS/bnns_constants.h"
    return {
        "sdk_path": str(sdk),
        "resolved_sdk_path": str(sdk.resolve()),
        "cblas_dgemm_declared": all("cblas_dgemm(" in p.read_text() for p in blas_files[:2]),
        "header_lines_containing_both_gemm_and_batch": batch_gemm_lines,
        "bnns_float64_enum_declared": "BNNSDataTypeFloat64" in types_path.read_text(),
        "relevant_declarations": matches,
        "header_sha256": {str(p.relative_to(sdk)): hashlib.sha256(p.read_bytes()).hexdigest() for p in (*blas_files, types_path, headers / "BNNS/bnns_graph.h", headers / "thread_api.h")},
        "interpretation": "No Float64 batched GEMM interface was found in these BLAS/BNNS headers. BNNS has a true tensor-batched matmul API, but no Float64 type. This trial uses a C loop of ordinary cblas_dgemm calls and does not label it a library batch API.",
    }


def summarize(rows: list[dict[str, str]], destination: Path) -> None:
    groups: dict[tuple[str, ...], list[dict[str, str]]] = {}
    for row in rows:
        groups.setdefault(tuple(row[key] for key in KEYS), []).append(row)
    result = []
    for key, group in groups.items():
        values = [float(row["ns_per_call"]) for row in group]
        quartiles = statistics.quantiles(values, n=4, method="inclusive") if len(values) > 1 else values * 3
        median = statistics.median(values)
        m, k, n, batch = map(int, key[:4])
        result.append(dict(zip(KEYS, key)) | {
            "samples": len(values), "median_ns": median,
            "p25_ns": quartiles[0], "p75_ns": quartiles[2],
            "min_ns": min(values), "max_ns": max(values),
            "median_ns_per_matrix": median / batch,
            "median_gflops": (2 * batch * m * k * n) / median if median else None,
            "input_output_bytes_aos": 8 * batch * (m*k + k*n + m*n),
        })
    with (destination / "summary.csv").open("w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=list(result[0]))
        writer.writeheader()
        writer.writerows(result)
    save_json(destination / "summary.json", result)
    indexed = {tuple(row[key] for key in KEYS): row for row in result}
    ratios = []
    for row in result:
        if row["kernel"] == "accelerate_dgemm_loop" or row["scope"] not in ("prepared", "allocating_aos_wrapper"):
            continue
        baseline = indexed[tuple(row[key] if key != "kernel" else "accelerate_dgemm_loop" for key in KEYS)]
        ratios.append({key: row[key] for key in KEYS} | {
            "accelerate_over_mojo_ratio_of_medians": baseline["median_ns"] / row["median_ns"],
            "mojo_median_ns": row["median_ns"],
            "accelerate_median_ns": baseline["median_ns"],
        })
    save_json(destination / "ratios.json", ratios)


def main() -> None:
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("--phase", choices=("build", "smoke", "measure"), default="smoke")
    parser.add_argument("--samples", type=int, default=9)
    parser.add_argument("--output", type=Path, default=HERE / "results")
    parser.add_argument("--build-dir", type=Path, default=Path(tempfile.gettempdir()) / "mojj-dense-gemm")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    args.build_dir.mkdir(parents=True, exist_ok=True)
    sdk = Path(command(["xcrun", "--show-sdk-path"]))
    obj = args.build_dir / "accelerate.o"
    binary = args.build_dir / "trials"
    build_commands = [
        ["xcrun", "clang", "-O3", "-c", str(HERE / "accelerate.c"), "-o", str(obj)],
        ["pixi", "run", "mojo", "build", "--fp-mode", "contract=off", "-O3", str(HERE / "trials.mojo"), "-Xlinker", str(obj), "-Xlinker", "-framework", "-Xlinker", "Accelerate", "-o", str(binary)],
    ]
    with (args.output / "build.log").open("w") as log:
        for build_command in build_commands:
            subprocess.run(build_command, cwd=ROOT, check=True, stdout=log, stderr=subprocess.STDOUT)
    save_json(args.output / "sdk-interfaces.json", inspect_sdk(sdk))
    manifest = {
        "started_at_utc": datetime.now(timezone.utc).isoformat(),
        "platform": platform.platform(),
        "cpu": command(["sysctl", "-n", "machdep.cpu.brand_string"]),
        "logical_cpus": command(["sysctl", "-n", "hw.logicalcpu"]),
        "memory_bytes": command(["sysctl", "-n", "hw.memsize"]),
        "mojo": command(["pixi", "run", "mojo", "--version"]),
        "clang": command(["xcrun", "clang", "--version"]).splitlines()[0],
        "git_head": command(["git", "rev-parse", "HEAD"]),
        "git_experiment_status": command(["git", "status", "--short", "--", str(HERE.relative_to(ROOT))]),
        "build_commands": build_commands,
        "source_sha256": {name: hashlib.sha256((HERE / name).read_bytes()).hexdigest() for name in SOURCE_FILES},
        "binary_sha256": hashlib.sha256(binary.read_bytes()).hexdigest(),
        "threading": "Mojo synchronous single thread; Accelerate BLASSetThreading(SINGLE_THREADED) and BLASGetThreading checked in each process; VECLIB_MAXIMUM_THREADS=1 also supplied",
        "data_type": "Float64",
        "scalars": {"alpha": 1, "beta": 0},
        "layout": "AoS row-major batch of independent matrices; SoA candidate explicitly packs matrix cells across padded batches into width-4 SIMD",
        "scopes": {
            "prepared": "Already allocated output and already packed inputs/output for SoA. Writes all output. Library-internal setup/packing remains inside cblas_dgemm.",
            "allocating_aos_wrapper": "Experiment wrapper accepts AoS inputs, allocates fresh output, computes, returns owned AoS output; SoA additionally allocates and packs two inputs plus scratch output and unpacks. Previous output destruction is included. This is not a shipped mojj API.",
            "pack_two_inputs": "Two AoS-to-SoA transforms into preallocated buffers including padding writes; no allocations.",
            "unpack_output": "SoA-to-AoS transform into preallocated output; no allocations.",
        },
        "validation": "Exact equality to independent scalar i,j,k reference for every final sample output element. Bounded dyadic inputs make all tested products/sums exactly representable. Extra guard checks use unaligned pointers and batch tails 1,2,3,4,5,7,8,9,17, for both 3x3 and 8x8.",
        "order": "Each sample is a fresh process. Kernel and scope order rotates with sample index; two warmup calls per path before each sample timer.",
        "timer": "std.time.perf_counter_ns; amortized repeated calls; raw elapsed and repetition count retained. Smoke timings are not used for performance claims.",
        "environment": {name: os.environ.get(name) for name in ("OMP_NUM_THREADS", "VECLIB_MAXIMUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS")},
        "phase": args.phase,
        "samples": args.samples if args.phase == "measure" else 1,
    }
    save_json(args.output / "manifest.json", manifest)
    if args.phase == "build":
        print(f"Built {binary}; evidence in {args.output}")
        return
    env = os.environ | {"VECLIB_MAXIMUM_THREADS": "1", "OMP_NUM_THREADS": "1"}
    if args.phase == "smoke":
        with (args.output / "smoke.csv").open("w") as output:
            subprocess.run([str(binary), "smoke", "0"], cwd=ROOT, env=env, check=True, stdout=output)
        print(f"Smoke passed; evidence in {args.output}")
        return
    rows = []
    with (args.output / "samples.csv").open("w", newline="") as output:
        writer = None
        for sample in range(args.samples):
            # Process output is retained only after successful full validation.
            raw = subprocess.check_output([str(binary), "bench", str(sample)], cwd=ROOT, env=env, text=True)
            incoming = list(csv.DictReader(io.StringIO(raw)))
            if len(incoming) != 148:
                raise RuntimeError(f"Expected 148 rows for sample {sample}, got {len(incoming)}")
            if writer is None:
                writer = csv.DictWriter(output, fieldnames=list(incoming[0]))
                writer.writeheader()
            writer.writerows(incoming)
            output.flush()
            rows.extend(incoming)
    summarize(rows, args.output)
    manifest["finished_at_utc"] = datetime.now(timezone.utc).isoformat()
    manifest["validated_rows"] = len(rows)
    manifest["validated_elements_across_rows"] = sum(int(row["validated_elements"]) for row in rows)
    save_json(args.output / "manifest.json", manifest)
    print(f"Measured {len(rows)} validated rows; evidence in {args.output}")


if __name__ == "__main__":
    main()
