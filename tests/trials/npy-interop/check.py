#!/usr/bin/env python3
"""S6: NumPy owns .npy files; an installed Mojj phrase summarizes the data."""

import argparse
import hashlib
import importlib.metadata
import json
import math
from pathlib import Path
import platform
import sys
from datetime import datetime, timezone

import mojj as jj
import numpy as np


PHRASE = "numpy.mean axis 0 samples"
# Rows are samples; columns are three synthetic measurement channels.
# Binary fractions keep every partial sum exact for this small fixture.
SAMPLES = (
    (0.25, -4.0, 1000.0),
    (1.5, 8.0, 1001.5),
    (-2.0, -0.0, 999.25),
    (4.75, -16.0, 1004.0),
    (3.0, 2.0, 996.5),
    (-1.25, 4.0, 1002.25),
    (6.5, -2.0, 998.0),
    (3.25, 0.0, 998.5),
)


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def check_array(actual, expected):
    assert type(actual) is np.ndarray, type(actual)
    assert actual.shape == expected.shape, (actual.shape, expected.shape)
    assert actual.dtype == np.dtype(np.float64), actual.dtype
    np.testing.assert_array_equal(actual, expected)


def run(output_dir):
    assert sys.flags.isolated, "Run with python -I"
    assert sys.prefix != sys.base_prefix, "Use a dedicated virtual environment"
    distribution = importlib.metadata.distribution("mojj")
    package = Path(jj.__file__).resolve().parent
    assert package == Path(distribution.locate_file("mojj")).resolve()
    assert package.is_relative_to(Path(sys.prefix).resolve()), "Use this venv's wheel"
    checkout = Path(__file__).resolve().parents[3]
    assert package != checkout / "python" / "src" / "mojj", "Use an installed wheel"

    source_path = output_dir / "samples.npy"
    summary_path = output_dir / "channel-mean.npy"
    report_path = output_dir / "result.json"
    # Do not overwrite an earlier trial or leave its success report on failure.
    output_dir.mkdir(parents=True, exist_ok=False)
    samples = np.array(SAMPLES, dtype=np.float64)
    reference = np.array([
        math.fsum(row[channel] for row in SAMPLES) / len(SAMPLES)
        for channel in range(samples.shape[1])
    ], dtype=np.float64)

    np.save(source_path, samples, allow_pickle=False)
    source_digest = sha256(source_path)
    mapped = np.load(source_path, mmap_mode="r", allow_pickle=False)
    assert isinstance(mapped, np.memmap)
    assert mapped.mode == "r" and not mapped.flags.writeable
    assert mapped.shape == samples.shape and mapped.dtype == samples.dtype
    np.testing.assert_array_equal(mapped.view(np.uint64), samples.view(np.uint64))

    summarize = jj.prepare(PHRASE)
    summary = summarize(samples=mapped)
    check_array(summary, reference)
    assert summary.flags.owndata and not np.shares_memory(summary, mapped)
    assert not mapped.flags.writeable
    np.testing.assert_array_equal(mapped.view(np.uint64), samples.view(np.uint64))
    del mapped  # No mapping needs to survive the call or the persisted result.

    np.save(summary_path, summary, allow_pickle=False)
    # Ordinary NumPy reopens both files, without a Mojj format wrapper.
    reopened_summary = np.load(summary_path, allow_pickle=False)
    check_array(reopened_summary, reference)
    reopened_source = np.load(source_path, allow_pickle=False)
    check_array(reopened_source, samples)
    np.testing.assert_array_equal(
        reopened_source.view(np.uint64), samples.view(np.uint64)
    )
    assert sha256(source_path) == source_digest, "Source .npy bytes changed"

    installed_files = {
        str(file): sha256(Path(distribution.locate_file(file)))
        for file in distribution.files
        if str(file).startswith("mojj/")
    }
    result = {
        "outcome": "PASS",
        "captured_at_utc": datetime.now(timezone.utc).isoformat(),
        "phrase": PHRASE,
        "reference": "math.fsum of each fixture column / sample count",
        "comparison": "exact shape, Float64 dtype and values; no tolerance",
        "source": {
            "file": source_path.name,
            "shape": list(samples.shape),
            "dtype": samples.dtype.str,
            "load_mode": "r",
            "writeable_during_evaluation": False,
            "sha256_before": source_digest,
            "sha256_after": sha256(source_path),
            "reopened_bits_match_fixture": True,
        },
        "summary": {
            "file": summary_path.name,
            "shape": list(reopened_summary.shape),
            "dtype": reopened_summary.dtype.str,
            "values": reopened_summary.tolist(),
            "reference_values": reference.tolist(),
            "sha256": sha256(summary_path),
            "independent_owned_result": True,
        },
        "environment": {
            "python": sys.version,
            "platform": platform.platform(),
            "numpy_version": np.__version__,
            "mojj_version": distribution.version,
            "mojj_wheel_metadata": distribution.read_text("WHEEL"),
            "mojj_installed_sha256": installed_files,
        },
    }
    report_path.write_text(json.dumps(result, indent=2) + "\n")
    print(f"PASS: read-only {samples.shape} Float64 .npy -> prepared per-channel mean")
    print(f"PASS: ordinary NumPy reopened {summary_path.name}: {reference.tolist()}")
    print("PASS: reopened source shape, dtype, bits and full-file SHA-256 unchanged")
    print(f"Evidence: {report_path}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--output-dir", type=Path, required=True,
        help="New directory for the two .npy files and successful result.json",
    )
    arguments = parser.parse_args()
    run(arguments.output_dir.resolve())


if __name__ == "__main__":
    main()
