#!/usr/bin/env python3
"""Build S6 from exact committed inputs; install and check in two disposable venvs."""

import argparse
import base64
import csv
from datetime import datetime, timezone
import hashlib
import io
import json
import os
from pathlib import Path
import re
import shlex
import sys
import shutil
import subprocess
import tarfile
import tempfile
import zipfile


REVISION = "22c231d3c2a1fde5a262fed953dd633132e798cb"
BUILD_PATHS = ("src", "python", "pixi.toml", "pixi.lock", "THIRD_PARTY_NOTICES.txt")
TRIAL = Path(__file__).resolve().parent
ROOT = TRIAL.parents[2]


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def source_hashes(source, entries):
    hashes = {}
    for entry in entries.split(b"\0"):
        if not entry:
            continue
        metadata, filename = entry.decode().split("\t")
        mode, kind, blob = metadata.split()
        assert mode in ("100644", "100755") and kind == "blob"
        data = (source / filename).read_bytes()
        # Verify the archive's bytes against the commit's actual Git blob IDs.
        assert hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest() == blob
        hashes[filename] = {"git_blob": blob, "sha256": sha256(data)}
    return hashes


def verify_install(wheel, site):
    with zipfile.ZipFile(wheel) as archive:
        members = {name: archive.read(name) for name in archive.namelist() if not name.endswith("/")}
    record, = (name for name in members if name.endswith(".dist-info/RECORD"))
    wheel_record = list(csv.reader(io.StringIO(members[record].decode())))
    assert len(wheel_record) == len(members)
    assert {row[0] for row in wheel_record} == set(members)
    for name, digest, size in wheel_record:
        if name == record:
            assert not digest and not size
        else:
            assert digest == "sha256=" + base64.urlsafe_b64encode(
                hashlib.sha256(members[name]).digest()
            ).decode().rstrip("=")
            assert int(size) == len(members[name])

    payload = {name: sha256(data) for name, data in members.items() if name != record}
    for name, digest in payload.items():
        assert sha256((site / name).read_bytes()) == digest, name
    # Installers rewrite RECORD and add metadata. Check those hashes independently too.
    installed_record = list(csv.reader(io.StringIO((site / record).read_text())))
    recorded_names = {row[0] for row in installed_record}
    assert len(recorded_names) == len(installed_record), "duplicate installed RECORD row"
    assert members.keys() <= recorded_names, "installed RECORD omits wheel members"
    unhashed = []
    for name, digest, size in installed_record:
        if not digest:
            assert name == record and not size, "unexpected unhashed installed entry"
            unhashed.append(name)
            continue
        data = (site / name).read_bytes()
        assert digest == "sha256=" + base64.urlsafe_b64encode(
            hashlib.sha256(data).digest()
        ).decode().rstrip("=")
        assert int(size) == len(data)
    return {
        "filename": wheel.name,
        "sha256": sha256(wheel.read_bytes()),
        "member_sha256": {name: sha256(data) for name, data in members.items()},
        "installed_payload_sha256": payload,
        "all_payload_bytes_match": True,
        "installed_record_hashed_entries_checked": len(installed_record) - len(unhashed),
        "installed_record_unhashed_entries": unhashed,
        "installed_record_sha256": sha256((site / record).read_bytes()),
    }


DEPLOYMENT = "mojj/_deployment.py"
MACOS_RUNTIME = ("libMSupportGlobals.dylib", "libAsyncRTRuntimeGlobals.dylib",
                 "libKGENCompilerRTShared.dylib")


def linked_minimum(commands):
    versions = []
    for command in commands.split("Load command "):
        if "cmd LC_BUILD_VERSION" in command or "cmd LC_VERSION_MIN_MACOSX" in command:
            field = "minos" if "cmd LC_BUILD_VERSION" in command else "version"
            version, = re.findall(r"^\s*" + field + r" (\d+(?:\.\d+){0,2})\s*$",
                                  command, re.MULTILINE)
            versions.append(tuple(map(int, (version.split(".") + ["0", "0"])[:3])))
    if not versions:
        raise ValueError("missing linked macOS minimum")
    return max(versions)


def verify_python(payload, before, generated, site, runtime, run):
    expected = {name.removeprefix("python/src/"): entry["sha256"]
                for name, entry in before.items()
                if name.startswith("python/src/mojj/") and name.endswith(".py")}
    evidence = {}
    if generated:
        images = ("mojj/libmojj_python.dylib", "mojj/_prepared.abi3.so")
        minima = {name: linked_minimum(run(["otool", "-l", site / name])) for name in images}
        fingerprints = {name: sha256((runtime / name).read_bytes()) for name in MACOS_RUNTIME}
        manifest = (f"MINIMUM_MACOS = {max(minima.values())!r}\n"
                    f"RUNTIME_SHA256 = {fingerprints!r}\n")
        expected[DEPLOYMENT] = sha256(manifest.encode())
        evidence = {"linked_minima": minima, "runtime_sha256": fingerprints}
    actual = {name: digest for name, digest in payload.items()
              if name.startswith("mojj/") and name.endswith(".py")}
    assert actual == expected, "installed Python sources or deployment manifest differ"
    return evidence


def main():
    if not __debug__:
        raise SystemExit("Run with Python assertions enabled for provenance checks")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, required=True, help="Must not exist")
    parser.add_argument("--python", default="3.13", help="Already available CPython (default: 3.13)")
    parser.add_argument("--revision", default=REVISION, help="Full trusted Git commit ID")
    arguments = parser.parse_args()
    if not re.fullmatch(r"[0-9a-f]{40}", arguments.revision):
        parser.error("--revision must be a full lowercase Git commit ID")
    for tool in ("git", "uv", "mojo"):
        if shutil.which(tool) is None:
            parser.error(f"{tool} is required; activate the pinned Pixi toolchain")
    if not os.environ.get("MODULAR_HOME"):
        parser.error("Activate the pinned Pixi environment (including MODULAR_HOME)")
    output = arguments.output_dir.resolve()
    output.mkdir(parents=True, exist_ok=False)

    # Keep exports, builds, installs and the uv cache in this disposable directory.
    with tempfile.TemporaryDirectory(prefix=".reproduce-", dir=TRIAL) as temporary, (
        output / "run.log"
    ).open("w") as log:
        work = Path(temporary)
        (work / "tmp").mkdir()
        environment = dict(os.environ, UV_CACHE_DIR=str(work / "cache"),
                           UV_PYTHON_DOWNLOADS="never", TMPDIR=str(work / "tmp"))

        def sanitize(text):
            for path, alias in ((work, "$WORK"), (output, "$OUTPUT"),
                                (ROOT, "$CHECKOUT"), (Path.home(), "$HOME")):
                text = text.replace(str(path), alias)
            return text

        def run(command, *, cwd=work):
            command = [str(argument) for argument in command]
            log.write("$ " + sanitize(shlex.join(command)) + "\n")
            log.flush()
            completed = subprocess.run(command, cwd=cwd, env=environment,
                                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            log.write(sanitize(completed.stdout) + f"[exit {completed.returncode}]\n")
            log.flush()
            if completed.returncode:
                raise RuntimeError(f"{command[0]} failed; see {output / 'run.log'}")
            return completed.stdout.strip()

        revision = run(["git", "rev-parse", "--verify", arguments.revision + "^{commit}"], cwd=ROOT)
        assert revision == arguments.revision
        tree = run(["git", "rev-parse", revision + "^{tree}"], cwd=ROOT)
        archive = work / "source.tar"
        run(["git", "archive", "--format=tar", "--output", archive, revision, *BUILD_PATHS], cwd=ROOT)
        source = work / "source"
        with tarfile.open(archive) as exported:
            exported.extractall(source, filter="data")
        entries = subprocess.check_output(
            ["git", "ls-tree", "-rz", revision, "--", *BUILD_PATHS], cwd=ROOT
        )
        before = source_hashes(source, entries)
        assert sorted(path.relative_to(source).as_posix() for path in source.rglob("*") if path.is_file()) == sorted(before)
        toolchain = {
            "mojo": run(["mojo", "--version"]),
            "mojo_executable_sha256": sha256(Path(shutil.which("mojo")).read_bytes()),
            "uv": run(["uv", "--version"]),
            "modular_home": sanitize(os.environ["MODULAR_HOME"]),
            "modular_config_sha256": sha256(
                (Path(os.environ["MODULAR_HOME"]) / "modular.cfg").read_bytes()
            ),
        }
        toolchain_root = Path(shutil.which("mojo")).resolve().parent.parent
        toolchain["runtime_sha256"] = {
            str(path.relative_to(toolchain_root)): sha256(path.read_bytes())
            for path in (toolchain_root / "lib" / "mojo" / "std.mojoc",
                         *sorted((toolchain_root / "lib").glob("libKGENCompilerRTShared.*")))
            if path.is_file()
        }
        # Same build path as python/test_installed.py; setup.py compiles and checks the pin.
        build_python = run(["uv", "python", "find", arguments.python])
        run(["uv", "build", "--wheel", "--python", build_python,
             "--out-dir", work / "dist", source / "python"])
        wheel, = (work / "dist").glob("*.whl")
        assert source_hashes(source, entries) == before

        interpreters = {}
        for name, requirements in (("producer", ["numpy==2.5.5", str(wheel)]),
                                   ("consumer", ["numpy==2.5.5"])):
            venv = work / name
            run(["uv", "venv", "--python", build_python, venv])
            python = venv / "bin" / "python"
            run(["uv", "pip", "install", "--only-binary", ":all:",
                 "--python", python, *requirements])
            interpreters[name] = python
        site = Path(run([interpreters["producer"], "-I", "-c",
                         "import sysconfig; print(sysconfig.get_path('purelib'))"]))
        installed = verify_install(wheel, site)
        generated = (sys.platform == "darwin" and
                     "_deployment.py" in (source / "python/setup.py").read_text())
        deployment = verify_python(installed["installed_payload_sha256"], before, generated,
                                   site, toolchain_root / "lib", run)
        assert installed["installed_payload_sha256"]["mojj/THIRD_PARTY_NOTICES.txt"] == before["THIRD_PARTY_NOTICES.txt"]["sha256"]
        run([interpreters["producer"], "-I", "-B", TRIAL / "check.py",
             "--output-dir", output / "arrays"])
        run([interpreters["consumer"], "-I", "-B", TRIAL / "consume.py",
             "--input-dir", output / "arrays"])
        assert verify_install(wheel, site) == installed
        producer = json.loads((output / "arrays" / "result.json").read_text())
        consumer = json.loads((output / "arrays" / "consumer.json").read_text())
        assert producer["phrase"] == "numpy.mean axis 0 samples"
        assert producer["environment"]["mojj_installed_sha256"] == {
            name: digest for name, digest in installed["installed_payload_sha256"].items()
            if name.startswith("mojj/")
        }
        assert producer["source"]["sha256_before"] == producer["source"]["sha256_after"] == consumer["sha256"]["samples.npy"]
        assert producer["summary"]["sha256"] == consumer["sha256"]["channel-mean.npy"]
        result = {
            "outcome": "PASS",
            "captured_at_utc": datetime.now(timezone.utc).isoformat(),
            "source": {
                "revision": revision, "tree": tree, "build_paths": BUILD_PATHS,
                "archive_sha256": sha256(archive.read_bytes()),
                "clean_git_export": True, "tracked_inputs_unchanged_after_build": True,
                "files": before,
            },
            "toolchain": toolchain,
            "wheel": installed,
            "checks": {
                "producer": "arrays/result.json", "numpy_only_consumer": "arrays/consumer.json",
                "wheel_record_verified": True, "installed_record_verified": True,
                "committed_python_sources_match": True,
                "generated_macos_deployment": deployment or None,
                "wheel_and_installed_bytes_unchanged_after_evaluation": True,
            },
            "trial_sha256": {name: sha256((TRIAL / name).read_bytes())
                             for name in ("reproduce.py", "check.py", "consume.py")},
            "retention": "Source export, wheel, venvs and uv cache are disposable; hashes and logs retained.",
        }
    (output / "provenance.json").write_text(json.dumps(result, indent=2) + "\n")
    print(f"PASS: clean {revision} -> fresh wheel -> isolated producer + NumPy-only consumer")
    print(f"Evidence: {output}")


if __name__ == "__main__":
    main()
