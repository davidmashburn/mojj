"""Serial, targeted builds in a disposable snapshot; no wheel or broad suite."""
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
import sysconfig
import tempfile


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True, help="Fresh evidence directory")
    args = parser.parse_args()
    here = Path(__file__).resolve().parent
    root = here.parents[3]
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if any(out.iterdir()):
        parser.error("Use an empty output directory; do not mix runs")
    mojo = shutil.which("mojo")
    assert mojo, "Put the pinned Mojo on PATH"
    version = subprocess.check_output([mojo, "--version"], text=True).strip()
    assert version.startswith("Mojo 1.1.0 "), version
    metadata = dict(timestamp_utc=datetime.now(timezone.utc).isoformat(),
                    revision=subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip(),
                    planning_revision=subprocess.check_output(["git", "rev-parse", "origin/project-planning"], cwd=root, text=True).strip(),
                    python=sys.version, mojo=version, platform=platform.platform(),
                    machine=platform.machine(), loadavg_before=os.getloadavg(),
                    fp_mode="contract=off", source_sha256={})
    if sys.platform == "darwin":
        metadata["cpu"] = subprocess.check_output(["sysctl", "-n", "machdep.cpu.brand_string"], text=True).strip()
    with tempfile.TemporaryDirectory(prefix="mojj-residual-lowering-") as temporary:
        work = Path(temporary)
        snapshot = work / "source"
        snapshot.mkdir()
        for directory in ("src", "python"):
            shutil.copytree(root / directory, snapshot / directory,
                            ignore=shutil.ignore_patterns("build", "*.egg-info", "__pycache__", "*.pyc"))
        support = work / "support"
        support.mkdir()
        shutil.copy2(here.parent / "prepared-residual/trial.mojo", support / "trial.mojo")
        for path in sorted(snapshot.rglob("*")):
            if path.is_file():
                metadata["source_sha256"][str(path.relative_to(snapshot))] = digest(path)
        metadata["experiment_sha256"] = {p.name: digest(p) for p in sorted(here.glob("*.py"))}
        metadata["experiment_sha256"]["bridge.mojo"] = digest(here / "bridge.mojo")
        metadata["reused_trial_sha256"] = digest(support / "trial.mojo")
        metadata["context_sha256"] = {str(p.relative_to(root)): digest(p) for p in
                                      (here.parent / "prepared-borrow/timing.py",
                                       here.parent / "prepared-residual/results/samples.csv",
                                       here.parent / "prepared-residual/results/metadata.json")}
        site = work / "site"
        shutil.copytree(snapshot / "python/src/mojj", site / "mojj")
        suffix = ".dylib" if sys.platform == "darwin" else ".so"
        baseline = site / "mojj" / ("libmojj_python" + suffix)
        library = work / ("lowered" + suffix)
        env = {**os.environ, "PYTHONDONTWRITEBYTECODE": "1"}
        env.setdefault("MODULAR_HOME", str(Path(mojo).resolve().parent.parent / "share/max"))
        commands = []
        with (out / "build.log").open("w") as log:
            def build(command):
                commands.append([str(x).replace(str(work), "<scratch>").replace(str(root), "<checkout>")
                                 for x in command])
                subprocess.run(command, cwd=work, env=env, stdout=log,
                               stderr=subprocess.STDOUT, check=True)

            flags = [mojo, "build", "--emit", "shared-lib", "--fp-mode", "contract=off",
                     "-I", str(snapshot / "src"), "-I", str(snapshot / "python")]
            # Exact unmodified native ABI/parser/evaluator, not a handwritten
            # eager expression. Build just this library and its tiny CPython shim.
            build([*flags, str(snapshot / "python/native.mojo"), "-o", str(baseline)])
            extension = site / "mojj/_prepared.abi3.so"
            linker = (["-undefined", "dynamic_lookup", "-Wl,-rpath,@loader_path"]
                      if sys.platform == "darwin" else ["-Wl,-rpath,$ORIGIN"])
            build(["cc", "-O2", "-shared", "-fPIC", "-DPy_LIMITED_API=0x030B0000",
                   "-I", sysconfig.get_path("include"), str(snapshot / "python/prepared.c"),
                   "-L", str(site / "mojj"), "-lmojj_python", *linker, "-o", str(extension)])
            build([*flags, "-I", str(support), str(here / "bridge.mojo"), "-o", str(library)])
        for filename in ("__init__.py", "_arrays.py", "_native.py"):
            assert digest(site / "mojj" / filename) == digest(snapshot / "python/src/mojj" / filename)
        metadata["commands"] = commands
        metadata["binaries"] = {}
        with (out / "code-size.txt").open("w") as log:
            for label, path in (("unmodified-native", baseline), ("lowering-additional-image", library),
                                ("unchanged-cpython-shim", extension)):
                metadata["binaries"][label] = dict(file_bytes=path.stat().st_size, sha256=digest(path))
                log.write(label + "\n")
                log.flush()
                command = ["size", "-m", str(path)] if sys.platform == "darwin" else ["size", "-A", str(path)]
                subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, check=True)
        with (out / "verification.log").open("w") as log:
            metadata["loadavg_measurement_start"] = os.getloadavg()
            subprocess.run([sys.executable, "-I", str(here / "experiment.py"), str(site), str(library), str(out)],
                           cwd=work, env=env, stdout=log, stderr=subprocess.STDOUT, check=True)
        metadata["loadavg_after"] = os.getloadavg()
        metadata["sources_unchanged"] = all(digest(root / p) == value
                                             for p, value in metadata["source_sha256"].items())
        assert metadata["sources_unchanged"]
    metadata["scratch_removed"] = not work.exists()
    metadata["completed_utc"] = datetime.now(timezone.utc).isoformat()
    # Keep evidence portable and avoid retaining irrelevant workstation paths.
    for name in ("build.log", "code-size.txt", "verification.log"):
        path = out / name
        path.write_text(path.read_text().replace(str(work), "<scratch>")
                        .replace(str(root), "<checkout>").replace(str(Path.home()), "<home>"))
    metadata["commands"] = [[arg.replace(str(Path.home()), "<home>") for arg in cmd] for cmd in commands]
    metadata["evidence_sha256"] = {p.name: digest(p) for p in sorted(out.iterdir()) if p.is_file()}
    (out / "metadata.json").write_text(json.dumps(metadata, indent=2) + "\n")
    print("PASS: extraction, emitted-plan execution, preparation/size evidence; scratch removed")


if __name__ == "__main__":
    main()
