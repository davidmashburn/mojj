#!/usr/bin/env python3
"""Independently read the two S6 files in an isolated NumPy-only environment."""

import argparse
from datetime import datetime, timezone
import hashlib
import importlib.util
import io
import json
from pathlib import Path
import sys

import numpy as np


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input-dir", type=Path, required=True)
    arguments = parser.parse_args()
    assert sys.flags.isolated and sys.prefix != sys.base_prefix
    assert importlib.util.find_spec("mojj") is None, "Consumer must not have Mojj"

    # Deliberately independent of check.py, its success report and its oracle.
    expected_source = np.array([
        [0.25, -4.0, 1000.0], [1.5, 8.0, 1001.5],
        [-2.0, -0.0, 999.25], [4.75, -16.0, 1004.0],
        [3.0, 2.0, 996.5], [-1.25, 4.0, 1002.25],
        [6.5, -2.0, 998.0], [3.25, 0.0, 998.5],
    ], dtype=np.float64)
    expected_summary = np.array([2.0, -1.0, 1000.0], dtype=np.float64)
    digests = {}
    for filename, expected in (
        ("samples.npy", expected_source), ("channel-mean.npy", expected_summary),
    ):
        path = arguments.input_dir / filename
        actual = np.load(path, allow_pickle=False)
        assert type(actual) is np.ndarray
        assert actual.shape == expected.shape and actual.dtype == expected.dtype
        np.testing.assert_array_equal(actual.view(np.uint64), expected.view(np.uint64))
        # Check full file bytes against an independently serialized literal fixture.
        fixture = io.BytesIO()
        np.save(fixture, expected, allow_pickle=False)
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        assert digest == hashlib.sha256(fixture.getvalue()).hexdigest()
        digests[filename] = digest

    result = {
        "outcome": "PASS",
        "captured_at_utc": datetime.now(timezone.utc).isoformat(),
        "python": sys.version,
        "numpy_version": np.__version__,
        "mojj_available": False,
        "isolated_venv": True,
        "comparison": "literal fixtures: exact shape, native Float64 dtype, all bits and file hashes",
        "sha256": digests,
    }
    report = arguments.input_dir / "consumer.json"
    with report.open("x") as stream:
        stream.write(json.dumps(result, indent=2) + "\n")
    print("PASS: separate NumPy-only consumer checked both files and signed zero")


if __name__ == "__main__":
    main()
