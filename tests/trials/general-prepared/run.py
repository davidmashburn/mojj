#!/usr/bin/env python3
"""Build and exercise only this trial, in a disposable local Pixi environment."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from time import perf_counter_ns


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]


def run(command, work, label, cwd=None):
    log = work / (label + ".log")
    start = perf_counter_ns()
    with log.open("w") as stream:
        result = subprocess.run(command, cwd=cwd, stdout=stream, stderr=subprocess.STDOUT, timeout=600)
    if result.returncode:
        # Scratch logs are disposable; never retain private host paths in evidence.
        detail = log.read_text()[-12000:].replace(str(ROOT), "<checkout>").replace(str(work), "<scratch>")
        detail = detail.replace(str(Path.home()), "<home>")
        raise RuntimeError(f"{label} failed ({result.returncode}):\n{detail}")
    return perf_counter_ns() - start


def build_binding(work):
    # Wheel tools may create build/ and egg-info beside their input. Give them a
    # copy so neither this checkout nor any shared checkout is a build target.
    source = work / "source"
    source.mkdir()
    for name in ("python", "src"):
        shutil.copytree(ROOT / name, source / name,
                        ignore=shutil.ignore_patterns("__pycache__", "*.pyc", "build", "*.egg-info"))
    for name in ("pixi.toml", "THIRD_PARTY_NOTICES.txt"):
        shutil.copy2(ROOT / name, source / name)
    dist = work / "dist"
    dist.mkdir()
    build_ns = {}
    build_ns["wheel"] = run(["uv", "build", "--wheel", "--python", sys.executable,
                             "--out-dir", str(dist), str(source / "python")], work, "wheel")
    wheel, = dist.glob("*.whl")
    install = work / "installed"
    run(["uv", "pip", "install", "--python", sys.executable, "--no-deps",
         "--target", str(install), str(wheel)], work, "install")
    library = work / ("trial.dylib" if sys.platform == "darwin" else "trial.so")
    common = ["mojo", "build", "--fp-mode", "contract=off", "-I", str(ROOT / "src"),
              "-I", str(ROOT / "python")]
    build_ns["fixture_shared_library"] = run(
        [*common, "--emit", "shared-lib", str(HERE / "bridge.mojo"), "-o", str(library)], work, "bridge")
    return install, library, wheel, build_ns, common


def inside(work, check_only):
    install, library, wheel, build_ns, common = build_binding(work)
    direct = work / "direct"
    build_ns["direct_executable"] = run(
        [*common, str(HERE / "direct.mojo"), "-o", str(direct)], work, "direct")
    build = {
        "build_ns": build_ns,
        "wheel_sha256": hashlib.sha256(wheel.read_bytes()).hexdigest(),
        "mojo_version": subprocess.check_output(["mojo", "--version"], text=True).strip(),
        "source_revision": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
        "planning_revision": subprocess.check_output(
            ["git", "rev-parse", "origin/project-planning"], cwd=ROOT, text=True).strip(),
        "fixture_sha256": {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
                           for p in sorted(HERE.glob("*")) if p.suffix in (".py", ".mojo")},
        "installed_outside_source": True,
    }
    manifest = work / "build.json"
    manifest.write_text(json.dumps(build))
    command = [sys.executable, "-I", "-S", "-B", str(HERE / "trial.py"), str(install), str(library),
               str(direct), str(manifest)]
    if check_only:
        command.append("--check-only")
    run(command, work, "trial", cwd=work)
    print((work / "trial.log").read_text(), end="")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inside", type=Path, help=argparse.SUPPRESS)
    parser.add_argument("--check-only", action="store_true", help="Skip all timing loops")
    args = parser.parse_args()
    if args.inside:
        inside(args.inside, args.check_only)
        return
    with tempfile.TemporaryDirectory(prefix=".run-", dir=HERE) as temporary:
        work = Path(temporary)
        environment = work / "environment"
        environment.mkdir()
        for name in ("pixi.toml", "pixi.lock"):
            shutil.copy2(ROOT / name, environment / name)
        command = ["pixi", "run", "--frozen", "--manifest-path", str(environment / "pixi.toml"),
                   "python", str(Path(__file__).resolve()), "--inside", str(work)]
        if args.check_only:
            command.append("--check-only")
        run(command, work, "environment")
        print((work / "environment.log").read_text(), end="")


if __name__ == "__main__":
    main()
