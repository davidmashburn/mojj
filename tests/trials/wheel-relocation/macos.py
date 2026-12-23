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

from probe import FailureKind, Outcome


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
    parser.add_argument("--preload-runtime", action="store_true",
                        help="Test private runtime copies by manual preload and by MOJJ_RUNTIME_DIR")
    parser.add_argument("--adjacent-runtime", action="store_true",
                        help="Try adjacent runtime files in a temporary installation without preloading")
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
        runtime_glob = sorted((runtime / "lib").glob("lib*Globals.dylib"))
        runtime_libraries = runtime_glob + [runtime / "lib/libKGENCompilerRTShared.dylib"]
        runtime_preload_order = [
            runtime / "lib/libMSupportGlobals.dylib",
            runtime / "lib/libAsyncRTRuntimeGlobals.dylib",
            runtime / "lib/libKGENCompilerRTShared.dylib",
        ]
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
        manifest["preload_runtime"] = args.preload_runtime
        runtime_private = work / "runtime-private"
        if args.preload_runtime:
            runtime_private.mkdir()
            private_runtime = {}
            for runtime_path in runtime_preload_order:
                target = runtime_private / runtime_path.name
                shutil.copy2(runtime_path, target)
                private_runtime[runtime_path.name] = {"sha256": digest(target.read_bytes())}
                assert private_runtime[runtime_path.name]["sha256"] == manifest["runtime_sha256"][runtime_path.name]
            manifest["runtime_private_copies"] = private_runtime
        # The build source and wheel are physically absent from the evaluation directory.
        shutil.rmtree(source)
        shutil.rmtree(work / "dist")
        for folder in ("home", "tmp", "cwd"):
            (work / folder).mkdir()
        environment = {"PATH": "/usr/bin:/bin", "HOME": str(work / "home"),
                       "TMPDIR": str(work / "tmp"), "LANG": "C"}
        forbidden = [ROOT / ".pixi", ROOT / "src", ROOT / "python", Path.home() / ".pixi",
                     Path.home() / ".modular", Path.home() / "Library/Caches/rattler",
                     Path.home() / ".cache"]
        canaries = (runtime / "lib/libKGENCompilerRTShared.dylib", ROOT / "python/setup.py")
        for path in canaries:
            assert path.is_file()

        def sandboxed_probe(*, preload=False):
            command = [python, "-I", "-S", "-B", TRIAL / "probe.py", relocated]
            for path in forbidden:
                command += ["--forbid", path]
            for path in canaries:
                command += ["--unreadable", path]
            if preload:
                expected = work / "preload-expected.json"
                expected.write_text(json.dumps(manifest["runtime_sha256"]))
                for path in runtime_preload_order:
                    command += ["--preload", runtime_private / path.name]
                command += ["--preload-expected-sha256", expected]
            return ["/usr/bin/sandbox-exec", "-f", work / "isolate.sb", *map(str, command)]

        command = [python, "-I", "-S", "-B", TRIAL / "probe.py", relocated]
        control = run(command, cwd=work / "cwd", env=environment)
        save("control.json", control.stdout)
        save("control.stderr", control.stderr)
        profile = "(version 1)\n(allow default)\n(deny network*)\n" + "".join(
            f"(deny file-read* (subpath {json.dumps(str(path))}))\n" for path in forbidden)
        (work / "isolate.sb").write_text(profile)
        save("sandbox.sb", profile)
        isolated_command = sandboxed_probe(preload=False)
        isolated = run(isolated_command, cwd=work / "cwd", env=environment)
        save("isolated.json", isolated.stdout)
        save("isolated.stderr", isolated.stderr)
        isolated_report = json.loads(isolated.stdout or "{}")
        manifest["isolated_failure_kind"] = isolated_report.get("failure_kind")
        preload_exit = None
        if args.preload_runtime:
            preload_command = sandboxed_probe(preload=True)
            preload = run(preload_command, cwd=work / "cwd", env=environment)
            save("preload.json", preload.stdout)
            save("preload.stderr", preload.stderr)
            preload_exit = preload.returncode
            preload_report = json.loads(preload.stdout or "{}")
            manifest["preload_exit"] = preload_exit

            # Use the original command, without a ctypes preload in the probe.
            def configured_run(label, directory):
                result = run(isolated_command, cwd=work / "cwd",
                             env={**environment, "MOJJ_RUNTIME_DIR": str(directory)})
                save(f"{label}.json", result.stdout)
                save(f"{label}.stderr", result.stderr)
                manifest[label + "_exit"] = result.returncode
                return json.loads(result.stdout)

            configured = configured_run("configured", runtime_private)
            names = set(private_runtime)
            actual = {Path(image).resolve() for image in configured["loaded_images"]
                      if Path(image).name in names}
            assert manifest["configured_exit"] == 0, configured.get("error")
            assert actual == {runtime_private / name for name in names}
            assert configured["calls"] == preload_report["calls"]
            # Invalid input must be rejected before loading even the first
            # library. The final dependency is deliberately wrong or absent.
            last = runtime_private / runtime_preload_order[-1].name
            last.unlink()
            for label, directory, reason in (
                ("empty", "", "absolute path"),
                ("relative", "../runtime-private", "absolute path"),
                ("missing", runtime_private, last.name),
                ("mismatch", runtime_private, "different build of " + last.name),
            ):
                if label == "mismatch":
                    last.write_bytes(b"mismatched fixture")
                rejected = configured_run(label, directory)
                assert manifest[label + "_exit"] != 0
                assert "ImportError:" in rejected["error"] and reason in rejected["error"]
                assert "calls" not in rejected
                assert not any(Path(image).name in names for image in rejected["loaded_images"])

        if args.adjacent_runtime:
            # Use the unmodified isolated command in fresh processes. Only the
            # disposable install changes. Never put private files in the wheel.
            adjacent = relocated / "mojj"
            staged = {}
            for original_path in runtime_preload_order:
                path = adjacent / original_path.name
                assert not path.exists()
                shutil.copy2(original_path, path)
                staged[path.name] = digest(path.read_bytes())
                assert staged[path.name] == manifest["runtime_sha256"][path.name]
            manifest["adjacent_sha256"] = staged
            adjacent_run = run(isolated_command, cwd=work / "cwd", env=environment)
            save("adjacent.json", adjacent_run.stdout)
            save("adjacent.stderr", adjacent_run.stderr)
            manifest["adjacent_exit"] = adjacent_run.returncode
            # The extension already has @loader_path, but _native loads the
            # Mojo library first. Modify only that disposable Mach-O copy.
            bridge = adjacent / "libmojj_python.dylib"
            backup = work / bridge.name
            shutil.copy2(bridge, backup)
            checked(["/usr/bin/install_name_tool", "-rpath", runtime / "lib",
                     "@loader_path", bridge], "rpath.log")
            checked(["/usr/bin/codesign", "--force", "--sign", "-", bridge], "adhoc.log")
            checked(["/usr/bin/codesign", "--verify", bridge], "verify.log")
            checked(["/usr/bin/otool", "-l", bridge], "local-dependencies.txt")
            manifest["local_bridge_sha256"] = digest(bridge.read_bytes())
            local = run(isolated_command, cwd=work / "cwd", env=environment)
            save("local.json", local.stdout)
            save("local.stderr", local.stderr)
            manifest["local_exit"] = local.returncode
            backup.replace(bridge)
            for name in staged:
                (adjacent / name).unlink()

        manifest["commands"] = {"control": list(map(str, command)), "isolated": list(map(str, isolated_command))}
        if args.preload_runtime:
            manifest["commands"]["preload"] = list(map(str, preload_command))
        manifest["control_exit"] = control.returncode
        manifest["isolated_exit"] = isolated.returncode
        manifest["installed_unchanged_after_probes"] = before == payload(relocated)
        assert manifest["installed_unchanged_after_probes"]
        manifest["scratch_removed_after_run"] = True
        manifest["finished_at"] = datetime.now(timezone.utc).isoformat()
        save("manifest.json", json.dumps(manifest, indent=2) + "\n")
        summary = {"output": str(output), "control_exit": control.returncode,
                   "isolated_exit": isolated.returncode, "isolated_failure_kind": manifest["isolated_failure_kind"],
                   "wheel_sha256": manifest["wheel"]["sha256"]}
        if preload_exit is not None:
            summary["preload_exit"] = preload_exit
            summary["configured_exit"] = manifest["configured_exit"]
        if args.adjacent_runtime:
            summary["adjacent_exit"] = manifest["adjacent_exit"]
            summary["local_exit"] = manifest["local_exit"]
        print(json.dumps(summary))
        if args.adjacent_runtime and (adjacent_run.returncode == 0 or local.returncode != 0):
            return 2
        if control.returncode != 0:
            return 2
        if args.preload_runtime and (
            preload_exit != 0 or preload_report.get("outcome") != Outcome.PASS
            or len(preload_report.get("calls", {})) != 8
        ):
            return 2
        if isolated.returncode == 0:
            return 0
        return 1 if manifest["isolated_failure_kind"] == FailureKind.MISSING_RUNTIME else 2


if __name__ == "__main__":
    raise SystemExit(main())
