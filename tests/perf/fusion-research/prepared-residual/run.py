"""Build from a disposable source copy, install a wheel, run serially, clean up.

Needs the pinned Mojo on PATH, uv, and this interpreter's NumPy 2.5.5.
No package/environment changes are made in either source checkout.
"""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tempfile

import numpy as np


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=Path(__file__).resolve().parent / "results")
    parser.add_argument("--blocks", type=int, default=7)
    args = parser.parse_args()
    here = Path(__file__).resolve().parent
    root = here.parents[3]
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    assert np.__version__ == "2.5.5", np.__version__
    mojo = shutil.which("mojo")
    assert mojo and shutil.which("uv"), "Put the pinned Mojo and uv on PATH"
    version = subprocess.check_output([mojo, "--version"], text=True).strip()
    assert version.startswith("Mojo 1.1.0 "), version
    metadata = dict(timestamp_utc=datetime.now(timezone.utc).isoformat(),
                    revision=subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip(),
                    planning_revision=subprocess.check_output(["git", "rev-parse", "origin/project-planning"], cwd=root, text=True).strip(),
                    python=sys.version, numpy=np.__version__, mojo=version,
                    platform=platform.platform(), machine=platform.machine(), cpu_count=os.cpu_count(),
                    loadavg_before=os.getloadavg(), blocks=args.blocks, seeds=[4771, 9323],
                    fp_mode="contract=off", gil="held for both libraries", source_sha256={})
    if sys.platform == "darwin":
        metadata["cpu"] = subprocess.check_output(["sysctl", "-n", "machdep.cpu.brand_string"], text=True).strip()
    with tempfile.TemporaryDirectory(prefix="mojj-prepared-residual-") as temporary:
        work = Path(temporary)
        snapshot = work / "source"
        snapshot.mkdir()
        for directory in ("src", "python"):
            shutil.copytree(root / directory, snapshot / directory,
                            ignore=shutil.ignore_patterns("build", "*.egg-info", "__pycache__", "*.pyc"))
        for filename in ("pixi.toml", "THIRD_PARTY_NOTICES.txt"):
            shutil.copy2(root / filename, snapshot / filename)
        for path in sorted(snapshot.rglob("*")):
            if path.is_file():
                metadata["source_sha256"][str(path.relative_to(snapshot))] = digest(path)
        metadata["experiment_sha256"] = {p.name: digest(p) for p in (here / "run.py", here / "experiment.py", here / "trial.mojo")}
        metadata["infrastructure_sha256"] = {str(p.relative_to(root)): digest(p) for p in
                                              (here.parent / "prepared-borrow/timing.py",
                                               here.parent / "prepared-borrow/count_mojo_allocs.c")}
        env = {**os.environ, "PYTHONDONTWRITEBYTECODE": "1"}
        # A PATH-only invocation of an existing Pixi toolchain also needs its
        # standard-library location. Set it only in these child processes.
        env.setdefault("MODULAR_HOME", str(Path(mojo).resolve().parent.parent / "share/max"))
        with (out / "build.log").open("w") as build_log:
            def build(command):
                subprocess.run(command, cwd=work, env=env, stdout=build_log,
                               stderr=subprocess.STDOUT, check=True)

            build(["uv", "build", "--offline", "--wheel", "--python", sys.executable,
                   "--out-dir", str(work / "dist"), str(snapshot / "python")])
            wheel, = (work / "dist").glob("*.whl")
            metadata["wheel_sha256"] = digest(wheel)
            build(["uv", "pip", "install", "--offline", "--python", sys.executable,
                   "--target", str(work / "site"), str(wheel)])
            installed_library, = (work / "site/mojj").glob("libmojj_python.*")
            metadata["installed_library_sha256"] = digest(installed_library)
            for filename in ("__init__.py", "_arrays.py", "_native.py"):
                assert digest(work / "site/mojj" / filename) == digest(snapshot / "python/src/mojj" / filename)
            library = work / ("trial.dylib" if sys.platform == "darwin" else "trial.so")
            build([mojo, "build", "--emit", "shared-lib", "--fp-mode", "contract=off",
                   "-I", str(snapshot / "src"), "-I", str(snapshot / "python"),
                   str(here / "trial.mojo"), "-o", str(library)])
            metadata["trial_library_sha256"] = digest(library)
        (work / "reference-unused").write_text("")
        with (out / "verification.log").open("w") as log:
            subprocess.run([sys.executable, "-I", str(snapshot / "python/tests/test_api.py"),
                            str(work / "site"), str(work / "reference-unused"),
                            "NumpyTests.test_prepared_unary_composition"],
                           cwd=work, env=env, stdout=log, stderr=subprocess.STDOUT, check=True)
            command = [sys.executable, "-I", str(here / "experiment.py"), str(work / "site"),
                       str(library), str(out), "--blocks", str(args.blocks)]
            metadata["loadavg_timing_start"] = os.getloadavg()
            subprocess.run(command, cwd=work, env=env, stdout=log, stderr=subprocess.STDOUT, check=True)
            metadata["loadavg_timing_end"] = os.getloadavg()
            if sys.platform == "darwin":
                interposer = work / "count.dylib"
                runtime = Path(mojo).resolve().parent.parent / "lib"
                subprocess.run(["cc", "-O2", "-dynamiclib", str(here.parent / "prepared-borrow/count_mojo_allocs.c"),
                                "-L", str(runtime), "-lKGENCompilerRTShared", f"-Wl,-rpath,{runtime}",
                                "-o", str(interposer)], cwd=work, stdout=log, stderr=subprocess.STDOUT, check=True)
                subprocess.run([*command, "--interposer", str(interposer)], cwd=work,
                               env={**env, "DYLD_INSERT_LIBRARIES": str(interposer)},
                               stdout=log, stderr=subprocess.STDOUT, check=True)
            else:
                metadata["allocations"] = "not measured: existing interposer is macOS-only"
        # The copied tree, installed wheel, libraries, and build products go away
        # together; logs, hashes, checks and raw samples are the deliverables.
    metadata["completed_utc"] = datetime.now(timezone.utc).isoformat()
    metadata["scratch_removed"] = not work.exists()
    (out / "metadata.json").write_text(json.dumps(metadata, indent=2) + "\n")
    print(f"PASS: installed-wheel check, experiment and cleanup; results in {out}")


if __name__ == "__main__":
    main()
