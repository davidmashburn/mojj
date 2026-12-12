#!/usr/bin/env python3
"""Build and relocate in a task-owned Linux export; use private mounts for isolation.

Requires cached Pixi/uv dependencies and noninteractive sudo for unshare/mount.
The parent Python is the distro interpreter, outside Pixi. Never runs on the host.
"""
import argparse
import base64
import csv
from datetime import datetime, timezone
import hashlib
import io
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile


TRIAL = Path(__file__).resolve().parent
ROOT = TRIAL.parents[2]


def digest(data):
    return hashlib.sha256(data).hexdigest()


def payload(directory):
    return {str(path.relative_to(directory)): digest(path.read_bytes())
            for path in sorted(directory.rglob("*")) if path.is_file()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", required=True, type=Path)
    parser.add_argument("--source-manifest", required=True, type=Path)
    parser.add_argument("--build-dependencies", type=Path,
                        help="Optional local pure-Python build dependencies; never used for evaluation")
    args = parser.parse_args()
    assert sys.platform.startswith("linux") and sys.executable == "/usr/bin/python3"
    output = args.output_dir.resolve()
    assert output.is_relative_to(TRIAL)
    output.mkdir(parents=True, exist_ok=False)
    provenance = json.loads(args.source_manifest.read_text())
    for name, sha256 in provenance["build_input_sha256"].items():
        assert digest((ROOT / name).read_bytes()) == sha256, name
    scratch = TRIAL / ".work"
    scratch.mkdir(exist_ok=True)
    pixi = shutil.which("pixi")
    uv = shutil.which("uv")
    assert pixi and uv
    manifest = {
        "started_at": datetime.now(timezone.utc).isoformat(),
        **provenance,
        "test_python": sys.version,
        "test_executable": sys.executable,
        "os_release": Path("/etc/os-release").read_text(),
        "trial_sha256": {name: digest((TRIAL / name).read_bytes())
                         for name in ("linux.py", "linux-isolate.sh", "probe.py")},
    }
    runtime = ROOT / ".pixi/envs/default"
    with tempfile.TemporaryDirectory(prefix="linux-", dir=scratch) as temporary:
        work = Path(temporary)

        def save(name, text):
            for path, label in ((work, "$WORK"), (output, "$OUTPUT"), (ROOT, "$CHECKOUT"),
                                (Path.home(), "$HOME")):
                text = text.replace(str(path), label)
            (output / name).write_text(text)

        def run(command, **kwargs):
            return subprocess.run(list(map(str, command)), cwd=work, text=True,
                                  stdout=subprocess.PIPE, stderr=subprocess.PIPE, **kwargs)

        def checked(command, name, **kwargs):
            result = run(command, **kwargs)
            save(name, result.stdout + result.stderr)
            result.check_returncode()
            return result.stdout.strip()

        manifest["mojo"] = checked([pixi, "run", "--frozen", "--manifest-path", ROOT / "pixi.toml",
                                    "mojo", "--version"], "mojo-version.txt")
        manifest["uv"] = checked([uv, "--version"], "uv-version.txt")
        build_environment = dict(os.environ)
        isolation = []
        if args.build_dependencies:
            dependencies = args.build_dependencies.resolve(strict=True)
            assert dependencies.is_relative_to(TRIAL / ".work")
            manifest["build_dependencies_sha256"] = payload(dependencies)
            for wheel_metadata in dependencies.glob("*.dist-info/WHEEL"):
                assert "Tag: py3-none-any" in wheel_metadata.read_text(), wheel_metadata
            manifest["build_dependency_metadata"] = {
                str(path.relative_to(dependencies)): path.read_text()
                for path in dependencies.glob("*.dist-info/WHEEL")}
            build_environment["PYTHONPATH"] = str(dependencies)
            isolation = ["--no-build-isolation"]
        checked([pixi, "run", "--frozen", "--manifest-path", ROOT / "pixi.toml", uv,
                 "build", "--offline", "--wheel", *isolation, "--python", runtime / "bin/python3",
                 "--out-dir", work / "dist", ROOT / "python"], "build.log", env=build_environment)
        wheel, = (work / "dist").glob("*.whl")
        shutil.copy2(wheel, output / wheel.name)
        manifest["wheel"] = {"file": wheel.name, "sha256": digest(wheel.read_bytes())}
        with zipfile.ZipFile(wheel) as archive:
            members = {name: archive.read(name) for name in archive.namelist() if not name.endswith("/")}
        record, = (data for name, data in members.items() if name.endswith(".dist-info/RECORD"))
        for name, encoded_hash, size in csv.reader(io.StringIO(record.decode())):
            if not encoded_hash:
                continue
            algorithm, encoded = encoded_hash.split("=", 1)
            assert algorithm == "sha256"
            assert encoded == base64.urlsafe_b64encode(hashlib.sha256(members[name]).digest()).decode().rstrip("=")
            assert int(size) == len(members[name])
        manifest["wheel"]["members"] = {name: digest(data) for name, data in members.items()}
        manifest["wheel"]["record_verified"] = True
        original = work / "original-install"
        checked([uv, "pip", "install", "--offline", "--no-deps", "--no-index", "--no-compile-bytecode",
                 "--python", sys.executable, "--target", original, wheel], "install.log")
        relocated = work / "relocated-install"
        original.rename(relocated)
        assert not original.exists()
        for name, data in members.items():
            if not name.endswith(".dist-info/RECORD"):
                assert (relocated / name).read_bytes() == data, name
        before = payload(relocated)
        manifest["installed_sha256"] = before
        manifest["installed_matches_wheel"] = True
        manifest["original_install_absent"] = True
        libraries = sorted((relocated / "mojj").glob("*.so"))
        runtime_libraries = [runtime / "lib" / name for name in (
            "libKGENCompilerRTShared.so", "libMSupportGlobals.so", "libAsyncRTRuntimeGlobals.so",
        )]
        for name, binaries in (("wheel-dependencies.txt", libraries), ("runtime-dependencies.txt", runtime_libraries)):
            lines = []
            for binary in binaries:
                for command in (["/usr/bin/readelf", "-d", binary], ["/usr/bin/readelf", "--version-info", binary],
                                ["/usr/bin/ldd", binary]):
                    result = run(command)
                    result.check_returncode()
                    lines.append(" ".join(map(str, command)) + "\n" + result.stdout + result.stderr)
            save(name, "\n".join(lines))
        metadata = json.loads((runtime / "conda-meta/mojo-compiler-1.1.0-release.json").read_text())
        manifest["compiler_package"] = {key: metadata.get(key) for key in ("name", "version", "license")}
        manifest["compiler_package"]["license_files"] = [name for name in metadata["files"]
            if any(word in name.lower() for word in ("license", "copying", "notice"))]
        manifest["runtime_sha256"] = {path.name: digest(path.read_bytes()) for path in runtime_libraries}
        shutil.rmtree(work / "dist")
        for folder in ("home", "tmp", "cwd", "empty"):
            (work / folder).mkdir()
        environment = {"PATH": "/usr/bin:/bin", "HOME": str(work / "home"),
                       "TMPDIR": str(work / "tmp"), "LANG": "C"}
        command = [sys.executable, "-I", "-S", "-B", TRIAL / "probe.py", relocated]
        control = run(command, env=environment)
        save("control.json", control.stdout)
        save("control.stderr", control.stderr)
        isolated_command = ["/usr/bin/sudo", "-n", "/usr/bin/unshare", "--mount", "--net",
            "--propagation", "private", "--", "/bin/sh", TRIAL / "linux-isolate.sh", work / "empty",
            os.getuid(), os.getgid(), ROOT, Path.home(), "/usr/bin/env", "-i",
            *[f"{key}={value}" for key, value in environment.items()], *command]
        for path in (ROOT / ".pixi", ROOT / "src", ROOT / "python", Path.home()):
            isolated_command += ["--forbid", path]
        for path in (runtime / "lib/libKGENCompilerRTShared.so", ROOT / "python/setup.py"):
            assert path.is_file()
            isolated_command += ["--absent", path]
        isolated = run(isolated_command)
        save("isolated.json", isolated.stdout)
        save("isolated.stderr", isolated.stderr)
        manifest["commands"] = {"control": list(map(str, command)), "isolated": list(map(str, isolated_command))}
        manifest["control_exit"] = control.returncode
        manifest["isolated_exit"] = isolated.returncode
        manifest["installed_unchanged_after_probes"] = before == payload(relocated)
        assert manifest["installed_unchanged_after_probes"]
        manifest["scratch_removed_after_run"] = True
        manifest["finished_at"] = datetime.now(timezone.utc).isoformat()
        save("manifest.json", json.dumps(manifest, indent=2) + "\n")
        print(json.dumps({"output": str(output), "control_exit": control.returncode,
                          "isolated_exit": isolated.returncode, "wheel_sha256": manifest["wheel"]["sha256"]}))
        return 0 if control.returncode == isolated.returncode == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
