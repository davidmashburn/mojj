"""Match the relocation probes to the locked compiler archives. Requires Python 3.14+."""

import argparse
from hashlib import file_digest, sha256
import json
from pathlib import Path
import re
import subprocess
import sys
import tarfile
import tempfile
import zipfile


TRIAL = Path(__file__).resolve().parent
ROOT = TRIAL.parents[2]
RELEASE = "mojo-compiler-1.1.0-release"
TARGETS = {"osx-arm64": "macos", "linux-64": "linux"}
LICENSES = ("info/licenses/LICENSE", "info/licenses/Third-Party-Notices")


def read_members(archive, component, paths):
    found = {}
    with archive.open(f"{component}-{RELEASE}.tar.zst") as stream:
        with tarfile.open(fileobj=stream, mode="r|zst") as entries:
            for entry in entries:
                if entry.name in paths:
                    if entry.name in found or not entry.isfile():
                        raise ValueError(f"Expected one regular file for {entry.name}")
                    found[entry.name] = entries.extractfile(entry).read()
    if found.keys() != set(paths):
        raise ValueError(f"Missing archive members {set(paths) - found.keys()}")
    return found


def macos_metadata(path):
    subprocess.run(["/usr/bin/codesign", "--verify", "--strict", path], check=True)
    signature = subprocess.check_output(
        ["/usr/bin/codesign", "-dv", path], stderr=subprocess.STDOUT, text=True
    )
    commands = subprocess.check_output(["/usr/bin/otool", "-l", path], text=True)
    minimum, = re.findall(r"^\s*minos (\S+)$", commands, re.MULTILINE)
    kind, = re.findall(r"^Signature=(.+)$", signature, re.MULTILINE)
    return {"minos": minimum, "signature": kind}


def inspect(target, source):
    lock = (ROOT / "pixi.lock").read_text()
    url = f"https://conda.modular.com/max/{target}/{RELEASE}.conda"
    expected, = re.findall(rf"^- conda: {re.escape(url)}\n  sha256: ([a-f0-9]{{64}})$", lock, re.M)
    probe = TRIAL / "results" / TARGETS[target] / "manifest.json"
    libraries = json.loads(probe.read_text())["runtime_sha256"]
    with source.open("rb") as stream:
        if file_digest(stream, "sha256").hexdigest() != expected:
            raise ValueError(f"{target} archive differs from pixi.lock")
        with zipfile.ZipFile(stream) as archive:
            info = read_members(archive, "info", [*LICENSES, "info/index.json"])
            binaries = read_members(archive, "pkg", ["lib/" + name for name in libraries])
    index = json.loads(info["info/index.json"])
    if index["subdir"] != target:
        raise ValueError(f"Unexpected package target {index['subdir']}")
    report = {
        "archive_sha256": expected,
        "license": index["license"],
        "license_sha256": {key: sha256(info[key]).hexdigest() for key in LICENSES},
        "runtime": {},
    }
    with tempfile.TemporaryDirectory() as scratch:
        for name, digest in libraries.items():
            data = binaries["lib/" + name]
            if sha256(data).hexdigest() != digest:
                raise ValueError(f"{name} differs from {probe}")
            record = {"sha256": digest}
            if target == "osx-arm64" and sys.platform == "darwin":
                path = Path(scratch) / Path(name).name
                path.write_bytes(data)
                record.update(macos_metadata(path))
            report["runtime"][name] = record
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archives", type=Path, help="Directory with osx-arm64.conda and linux-64.conda")
    args = parser.parse_args()
    results = {target: inspect(target, args.archives / f"{target}.conda") for target in TARGETS}
    print(json.dumps(results, sort_keys=True, indent=2))


if __name__ == "__main__":
    main()
