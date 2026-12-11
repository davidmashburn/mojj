#!/usr/bin/env python3
"""Build a local wheel offline in scratch; run only the S5 continuation trial."""

import argparse
import hashlib
import importlib.metadata
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import tomllib


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
TOOLS = {"numpy": "2.5.5", "setuptools": "84.2.1", "wheel": "0.48.0"}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, required=True, help="Must not already exist")
    args = parser.parse_args()
    output = args.output_dir.resolve()
    if output.exists():
        parser.error("--output-dir must not already exist")
    assert sys.version_info[:3] == (3, 13, 11), sys.version
    assert {p: importlib.metadata.version(p) for p in TOOLS} == TOOLS
    mojo_version = subprocess.check_output(["mojo", "--version"], text=True).strip()
    pinned = tomllib.loads((ROOT / "pixi.toml").read_text())["dependencies"]["mojo"]
    assert mojo_version.split()[:2] == ["Mojo", pinned.removeprefix("==")], mojo_version

    with tempfile.TemporaryDirectory(prefix="mojj-s5-build-") as temporary:
        work = Path(temporary)

        def command(argv, label):
            log = work / f"{label}.log"
            with log.open("w") as stream:
                result = subprocess.run(argv, cwd=work, stdout=stream, stderr=subprocess.STDOUT, timeout=600)
            if result.returncode:
                raise RuntimeError(f"{label} failed ({result.returncode}):\n{log.read_text()[-6000:]}")
            return log

        # Existing general-prepared trial pattern: wheel building must never
        # write build/ or egg-info into this or another checkout.
        source = work / "source"
        source.mkdir()
        for name in ("python", "src"):
            shutil.copytree(ROOT / name, source / name,
                            ignore=shutil.ignore_patterns("__pycache__", "*.pyc", "build", "*.egg-info"))
        for name in ("pixi.toml", "THIRD_PARTY_NOTICES.txt"):
            shutil.copy2(ROOT / name, source / name)
        files = sorted(p for p in source.rglob("*") if p.is_file())
        snapshot = hashlib.sha256()
        for path in files:
            snapshot.update(str(path.relative_to(source)).encode() + b"\0" + path.read_bytes() + b"\0")
        wheel_dir = work / "dist"
        command(["uv", "build", "--offline", "--no-build-isolation", "--wheel", "--python", sys.executable,
                 "--out-dir", str(wheel_dir), str(source / "python")], "build")
        wheel, = wheel_dir.glob("*.whl")
        install = work / "installed"
        command(["uv", "pip", "install", "--offline", "--no-deps", "--python", sys.executable,
                 "--target", str(install), str(wheel)], "install")
        log = command([sys.executable, "-I", "-B", str(HERE / "trial.py"),
                       "--installed", str(install), "--output-dir", str(output)], "trial")
        report_path = output / "result.json"
        report = json.loads(report_path.read_text())
        report["build"] = {
            "mojo_version": mojo_version, "tools": TOOLS, "wheel_sha256": digest(wheel),
            "source_snapshot_sha256": snapshot.hexdigest(),
            "source_revision": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
            "planning_revision": subprocess.check_output(
                ["git", "rev-parse", "origin/project-planning"], cwd=ROOT, text=True).strip(),
            "source_changes": subprocess.check_output(
                ["git", "status", "--porcelain", "--", "src", "python", "pixi.toml"], cwd=ROOT, text=True).strip(),
            "trial_sha256": {p.name: digest(p) for p in (HERE / "run.py", HERE / "trial.py")},
            "build_and_install_offline": True, "installed_outside_checkout": True,
        }
        report_path.write_text(json.dumps(report, indent=2, allow_nan=False) + "\n")
        print(log.read_text(), end="")
    print("Removed scratch source, build products, wheel, installation, worker JSON and logs.")


if __name__ == "__main__":
    main()
