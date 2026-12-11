#!/usr/bin/env python3
"""Build and verify S3 locally using only the pinned Mojo and Python stdlib."""

import argparse
from datetime import datetime, timezone
import hashlib
import json
import math
from pathlib import Path
import platform
import random
import statistics
import struct
import subprocess
import sys
import tempfile
import time


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
MAX_LENGTH = 65536  # Independent literal checks the Mojo trial's boundary.
ORACLE_REL_L1 = 5e-13
ROUNDTRIP_REL_MAX = 5e-12
SEED = 20261211


def digest(data):
    return hashlib.sha256(data).hexdigest()


def command(args, **kwargs):
    result = subprocess.run(
        args, cwd=ROOT, text=True, capture_output=True, timeout=180, **kwargs
    )
    if result.returncode:
        raise RuntimeError(
            f"{args[0]} exited {result.returncode}\n"
            + result.stdout[-2000:] + result.stderr[-6000:]
        )
    return result


def direct_dft(samples, k, inverse):
    """Independent O(n) bin: defining DFT, reduced integer phases, math.fsum.

    No chirp, convolution, radix-2 algorithm, Mojo code, or FFT library is reused.
    """
    n = len(samples)
    sign = 1 if inverse else -1
    real_terms, imag_terms = [], []
    for j, x in enumerate(samples):
        phase = math.tau * ((j * k) % n) / n
        c, s = math.cos(phase), sign * math.sin(phase)
        real_terms.append(x.real * c - x.imag * s)
        imag_terms.append(x.real * s + x.imag * c)
    scale = 1 / n if inverse else 1
    return complex(math.fsum(real_terms) * scale, math.fsum(imag_terms) * scale)


def fixtures():
    rng = random.Random(SEED)
    assert all(65521 % divisor for divisor in range(2, math.isqrt(65521) + 1))

    def random_complex(n, scale=1):
        # Binary fractions make input generation independent of libm and lossless.
        return [complex(rng.randrange(-8192, 8193), rng.randrange(-8192, 8193))
                * (scale / 4096) for _ in range(n)]

    cases = [(f"sweep-{n}", random_complex(n)) for n in range(1, 66)]
    for n in [97, 127, 257, 1009, 4093, 4096, 65521, MAX_LENGTH]:
        cases.append((f"random-{n}", random_complex(n)))
    cases.extend([
        ("pure-imaginary-7", [complex(0, j - 3) for j in range(7)]),
        ("complex-dc-17", [complex(2, -3)] * 17),
        ("complex-impulse-17", [complex(2, -3)] + [0j] * 16),
        ("shifted-impulse-31", [0j] * 5 + [complex(-1, 2)] + [0j] * 25),
        ("alternating-64", [complex(1, -2) * (-1) ** j for j in range(64)]),
        ("zeros-17", [0j] * 17),
        ("small-magnitude-29", random_complex(29, 1e-100)),
        ("large-magnitude-29", random_complex(29, 1e100)),
    ])
    return cases


def encode(samples):
    # Signed decimal bit patterns match the existing Mojj differential harnesses.
    return " ".join(str(struct.unpack("<q", struct.pack("<d", lane))[0])
                    for x in samples for lane in (x.real, x.imag))


def decode(line, n):
    lanes = [struct.unpack("<d", struct.pack("<Q", int(word)))[0]
             for word in line.split()]
    assert len(lanes) == 2 * n, (len(lanes), n)
    assert all(map(math.isfinite, lanes)), "Nonfinite result"
    return [complex(lanes[j], lanes[j + 1]) for j in range(0, len(lanes), 2)]


def bins_to_check(n):
    if n <= 1009:
        return list(range(n))
    return sorted({0, 1, 2, 5, n // 7, n // 3, n // 2, n - 2, n - 1})


def check_cases(executable):
    cases = fixtures()
    payload = "\n".join(encode(samples) for _, samples in cases) + "\n"
    start = time.perf_counter()
    result = command([str(executable), "check"], input=payload)
    mojo_seconds = time.perf_counter() - start
    rows = result.stdout.splitlines()
    assert len(rows) == 3 * len(cases), (len(rows), len(cases))
    records = []
    for i, (name, samples) in enumerate(cases):
        n = len(samples)
        forward, inverse, restored = [decode(rows[3 * i + j], n) for j in range(3)]
        l1 = math.fsum(map(abs, samples))
        maximum = max(map(abs, samples))
        bins = bins_to_check(n)
        errors = []
        for inverse_flag, actual in [(False, forward), (True, inverse)]:
            scale = 1 / n if inverse_flag else 1
            bound = ORACLE_REL_L1 * l1 * scale
            absolute = max(abs(actual[k] - direct_dft(samples, k, inverse_flag))
                           for k in bins)
            assert absolute <= bound, (name, inverse_flag, absolute, bound)
            errors.append({
                "max_absolute_error": absolute,
                "absolute_bound": bound,
                "error_over_input_l1_scaled": absolute / (l1 * scale) if l1 else absolute,
            })
        roundtrip = max(abs(a - b) for a, b in zip(restored, samples))
        assert roundtrip <= ROUNDTRIP_REL_MAX * maximum, (name, roundtrip, maximum)

        # Analytical controls independently expose either missing normalization.
        if name == "complex-impulse-17":
            for f, inv in zip(forward, inverse):
                assert abs(f - samples[0]) <= 1e-12
                assert abs(inv - samples[0] / n) <= 1e-12 / n
        if name == "complex-dc-17":
            assert abs(forward[0] - n * samples[0]) <= 1e-12 * n
            assert abs(inverse[0] - samples[0]) <= 1e-12
            assert max(map(abs, forward[1:])) <= 1e-12 * n
            assert max(map(abs, inverse[1:])) <= 1e-12

        m = 0 if n == 1 else 1 << (2 * n - 2).bit_length()
        records.append({
            "case": name, "n": n,
            "nonzero_imaginary_input": any(x.imag for x in samples),
            "oracle_bins": "all" if len(bins) == n else bins,
            "oracle_bin_count_per_direction": len(bins),
            "forward": errors[0], "inverse": errors[1],
            "roundtrip_max_absolute_error": roundtrip,
            "roundtrip_error_over_input_max": roundtrip / maximum if maximum else roundtrip,
            "convolution_length": m, "scratch_payload_bytes": 32 * m,
        })
    return {
        "policy_and_ownership_assertions": "PASS (trial.mojo policies and per-case input equality)",
        "cases": records, "case_count": len(records),
        "independent_oracle_complex_bins": 2 * sum(r["oracle_bin_count_per_direction"] for r in records),
        "all_bin_roundtrip_complex_values": sum(len(samples) for _, samples in cases),
        "oracle_definition": "Python stdlib direct DFT with math.fsum; all bins n<=1009, nine otherwise",
        "oracle_rel_l1_budget": ORACLE_REL_L1,
        "roundtrip_rel_max_budget": ROUNDTRIP_REL_MAX,
        "fixture_seed": SEED,
        "fixture_wire_sha256": digest(payload.encode()),
        "output_wire_sha256": digest(result.stdout.encode()),
        "mojo_process_seconds_including_policies_and_text_io": mojo_seconds,
    }


def measure(executable):
    result = command([str(executable), "bench"])
    names = ("n", "sample", "reps", "m", "scratch_bytes", "pack_ns", "unpack_ns", "forward_ns", "inverse_ns")
    rows = [dict(zip(names, map(int, line.split(",")), strict=True))
            for line in result.stdout.splitlines()]
    assert len(rows) == 35
    summaries = []
    for n in sorted({r["n"] for r in rows}):
        group = [r for r in rows if r["n"] == n]
        assert sorted(r["sample"] for r in group) == list(range(7))
        m = 1 << (2 * n - 2).bit_length()
        assert all(r["m"] == m and r["scratch_bytes"] == 32 * m for r in group)
        summary = {"n": n, "m": m, "scratch_payload_bytes": 32 * m,
                   "input_plus_output_plus_scratch_payload_bytes": 32 * n + 32 * m}
        for operation in ["pack", "unpack", "forward", "inverse"]:
            samples = [r[operation + "_ns"] for r in group]
            summary[operation + "_ns"] = {
                "median": statistics.median(samples), "min": min(samples), "max": max(samples)
            }
        summaries.append(summary)
    return {
        "protocol": "single thread; one warm-up; seven allocation-inclusive batches; ns per call; no library speed comparison",
        "samples": rows, "summaries": summaries,
        "memory_scope": "Float64 payload accounting, not allocator capacity or measured RSS; text I/O and Python excluded",
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=HERE / "results.json")
    args = parser.parse_args()
    source_paths = [HERE / name for name in ["fft.mojo", "trial.mojo", "check.py"]]
    source_paths += [ROOT / name for name in ["pixi.toml", "pixi.lock", "src/mojj/nouns.mojo", "src/mojj/_noun_storage.mojo"]]
    hashes = {str(p.relative_to(ROOT)): digest(p.read_bytes()) for p in source_paths}
    compiler = command(["mojo", "--version"]).stdout.strip()
    assert compiler.startswith("Mojo 1.1.0 "), compiler
    with tempfile.TemporaryDirectory(prefix="mojj-s3-fft-") as temp:
        executable = Path(temp) / "trial"
        build_args = ["mojo", "build", "--fp-mode", "contract=off", "-O3", "-I", "src",
                      str((HERE / "trial.mojo").relative_to(ROOT)), "-o", str(executable)]
        start = time.perf_counter()
        command(build_args)
        build_seconds = time.perf_counter() - start
        checks = check_cases(executable)
        measurements = measure(executable)
    # Check the same sources were measured and described; no retained binaries.
    assert hashes == {str(p.relative_to(ROOT)): digest(p.read_bytes()) for p in source_paths}
    report = {
        "outcome": "PASS", "captured_at_utc": datetime.now(timezone.utc).isoformat(),
        "environment": {
            "compiler": compiler, "python": sys.version, "platform": platform.platform(),
            "machine": platform.machine(),
            "cpu": (command(["sysctl", "-n", "machdep.cpu.brand_string"]).stdout.strip()
                    if sys.platform == "darwin" else platform.processor()),
            "source_head": command(["git", "rev-parse", "HEAD"]).stdout.strip(),
            "planning_ref": command(["git", "rev-parse", "origin/project-planning"]).stdout.strip(),
            "source_branch": command(["git", "branch", "--show-current"]).stdout.strip(),
            "working_tree_status": command(["git", "status", "--short"]).stdout.splitlines(),
            "build_command": build_args[:-1] + ["<temporary executable>"],
            "build_seconds": build_seconds, "source_sha256": hashes,
        },
        "correctness": checks, "measurements": measurements,
        "limits": {
            "length": "1..65536 inclusive; empty transform rejected; singleton returns owned copy",
            "input": "finite Float64 [n,2] complex vector, moderate magnitudes; tested 1e-100..1e100",
            "not_verified": ["every large-length output against an independent oracle", "Linux/x86 or other toolchains",
                             "extreme finite overflow/underflow accuracy", "measured peak RSS or allocator overhead",
                             "axes, batches, plans, threading, public phrase or Python entry point"],
            "skipped": ["pixi run test", "pixi run demo", "pixi run package-smoke (no core changes)"],
        },
    }
    args.output.write_text(json.dumps(report, indent=2) + "\n")
    print(f"PASS: {checks['case_count']} cases, {checks['independent_oracle_complex_bins']} independent DFT bins, "
          f"{checks['all_bin_roundtrip_complex_values']} round-trip complex values; policy/ownership checks passed")
    print(f"Report: {args.output}")


if __name__ == "__main__":
    main()
