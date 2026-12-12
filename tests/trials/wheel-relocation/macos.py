#!/usr/bin/env python3
"""Build/install/move a wheel, then compare accessible and denied Pixi runtimes.

Run in the pinned Pixi environment, but --python MUST name a non-Pixi Python.
An isolation failure is recorded and returns 1; it is never treated as a pass.
"""
import argparse
import base64
import csv
from datetime import datetime, timezone
import hashlib
import io
import json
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
    parser.add_argument("--python", required=True, type=Path)
    parser.add_argument("--output-dir", required=True, type=Path)
    args = parser.parse_args()
    if sys.platform != "darwin":
        parser.error("This runner uses the macOS sandbox; it makes no Linux claim")
    python = args.python.resolve(strict=True)
    runtime = ROOT / ".pixi/envs/default"
    if python.is_relative_to(runtime) or ".pixi" in python.parts:
        parser.error("Choose a non-Pixi Python interpreter")
    output = args.output_dir.resolve()
    if not output.is_relative_to(TRIAL):
        parser.error("Keep output inside this trial")
    output.mkdir(parents=True, exist_ok=False)
    scratch = TRIAL / ".work"
    scratch.mkdir(exist_ok=True)
    uv = shutil.which("uv")
    assert uv is not None, "uv is required"
    build_paths = ["src", "python", "pixi.toml", "pixi.lock", "THIRD_PARTY_NOTICES.txt"]
    manifest = {
        "started_at": datetime.now(timezone.utc).isoformat(),
        "source_revision": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
        "build_inputs_status": subprocess.check_output(["git", "status", "--porcelain", "--", *build_paths],
                                                       cwd=ROOT, text=True),
        "mojo": subprocess.check_output(["mojo", "--version"], text=True).strip(),
        "build_python": sys.version,
        "test_python": str(python),
        "uv": subprocess.check_output([uv, "--version"], text=True).strip(),
        "trial_sha256": {name: digest((TRIAL / name).read_bytes()) for name in ("macos.py", "probe.py")},
    }
    with tempfile.TemporaryDirectory(prefix="macos-", dir=scratch) as temporary:
        work = Path(temporary)

        def sanitize(text):
            for path, label in ((work, "$WORK"), (output, "$OUTPUT"), (ROOT, "$CHECKOUT"),
                                (Path.home(), "$HOME")):
                text = text.replace(str(path), label)
            return text

        def save(name, content):
            (output / name).write_text(sanitize(content))

        def run(command, *, cwd=work, env=None):
            return subprocess.run(list(map(str, command)), cwd=cwd, env=env, text=True,
                                  stdout=subprocess.PIPE, stderr=subprocess.PIPE)

        def checked(command, name):
            result = run(command)
            save(name, result.stdout + result.stderr)
            result.check_returncode()
            return result.stdout

        # Export tracked build inputs as they exist now; record dirty state and every byte.
        source = work / "source"
        source.mkdir()
        files = subprocess.check_output(["git", "ls-files", "-z", "--", *build_paths], cwd=ROOT).split(b"\0")
        inputs = {}
        for encoded in files:
            if not encoded:
                continue
            name = encoded.decode()
            data = (ROOT / name).read_bytes()
            inputs[name] = digest(data)
            target = source / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
        manifest["build_input_sha256"] = inputs
        checked([uv, "build", "--offline", "--wheel", "--python", sys.executable,
                 "--out-dir", work / "dist", source / "python"], "build.log")
        wheel, = (work / "dist").glob("*.whl")
        retained_wheel = output / wheel.name
        shutil.copy2(wheel, retained_wheel)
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
                 "--python", python, "--target", original, wheel], "install.log")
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
        libraries = sorted((relocated / "mojj").glob("*.so")) + sorted((relocated / "mojj").glob("*.dylib"))
        runtime_libraries = sorted((runtime / "lib").glob("lib*Globals.dylib")) + [runtime / "lib/libKGENCompilerRTShared.dylib"]
        for name, binaries in (("wheel-dependencies.txt", libraries), ("runtime-dependencies.txt", runtime_libraries)):
            lines = []
            for binary in binaries:
                for flags in ("-L", "-l"):
                    result = run(["/usr/bin/otool", flags, binary])
                    result.check_returncode()
                    lines.append(result.stdout)
            save(name, "\n".join(lines))
        metadata = json.loads((runtime / "conda-meta/mojo-compiler-1.1.0-release.json").read_text())
        manifest["compiler_package"] = {key: metadata.get(key) for key in ("name", "version", "license")}
        manifest["compiler_package"]["license_files"] = [name for name in metadata["files"]
            if any(word in name.lower() for word in ("license", "copying", "notice"))]
        manifest["runtime_sha256"] = {path.name: digest(path.read_bytes()) for path in runtime_libraries}
        # The build source and wheel are physically absent from the evaluation directory.
        shutil.rmtree(source)
        shutil.rmtree(work / "dist")
        for folder in ("home", "tmp", "cwd"):
            (work / folder).mkdir()
        environment = {"PATH": "/usr/bin:/bin", "HOME": str(work / "home"),
                       "TMPDIR": str(work / "tmp"), "LANG": "C"}
        command = [python, "-I", "-S", "-B", TRIAL / "probe.py", relocated]
        control = run(command, cwd=work / "cwd", env=environment)
        save("control.json", control.stdout)
        save("control.stderr", control.stderr)
        forbidden = [ROOT / ".pixi", ROOT / "src", ROOT / "python", Path.home() / ".pixi",
                     Path.home() / ".modular", Path.home() / "Library/Caches/rattler",
                     Path.home() / ".cache"]
        profile = "(version 1)\n(allow default)\n(deny network*)\n" + "".join(
            f"(deny file-read* (subpath {json.dumps(str(path))}))\n" for path in forbidden)
        (work / "isolate.sb").write_text(profile)
        save("sandbox.sb", profile)
        isolated_command = ["/usr/bin/sandbox-exec", "-f", work / "isolate.sb", *command]
        for path in forbidden:
            isolated_command += ["--forbid", path]
        for path in (runtime / "lib/libKGENCompilerRTShared.dylib", ROOT / "python/setup.py"):
            assert path.is_file()
            isolated_command += ["--unreadable", path]
        isolated = run(isolated_command, cwd=work / "cwd", env=environment)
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
        control.check_returncode()
        return 0 if isolated.returncode == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
