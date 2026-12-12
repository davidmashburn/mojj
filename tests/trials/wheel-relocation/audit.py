#!/usr/bin/env python3
"""Audit retained evidence of the CURRENT missing-runtime failure, not portability.

This audit intentionally needs updating if a future builder fixes relocation.
No removed installation or runtime is claimed to be inspected by this audit.
"""
import argparse
import hashlib
import json
from pathlib import Path
import zipfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("results", type=Path, nargs="+")
    args = parser.parse_args()
    source_maps = []
    for directory in args.results:
        manifest = json.loads((directory / "manifest.json").read_text())
        control = json.loads((directory / "control.json").read_text())
        isolated = json.loads((directory / "isolated.json").read_text())
        wheel = directory / manifest["wheel"]["file"]
        assert hashlib.sha256(wheel.read_bytes()).hexdigest() == manifest["wheel"]["sha256"]
        with zipfile.ZipFile(wheel) as archive:
            members = {name: hashlib.sha256(archive.read(name)).hexdigest()
                       for name in archive.namelist() if not name.endswith("/")}
        assert members == manifest["wheel"]["members"]
        for name, sha256 in members.items():
            if not name.endswith(".dist-info/RECORD"):
                assert sha256 == manifest["installed_sha256"][name], name
        assert manifest["wheel"]["record_verified"]
        assert manifest["installed_matches_wheel"]
        assert manifest["installed_unchanged_after_probes"]
        assert manifest["original_install_absent"]
        assert manifest["build_inputs_status"] == ""
        for name, sha256 in manifest["trial_sha256"].items():
            assert hashlib.sha256((Path(__file__).parent / name).read_bytes()).hexdigest() == sha256, name
        assert manifest["control_exit"] == 0 and control["outcome"] == "pass"
        assert len(control["calls"]) == 8
        assert manifest["isolated_exit"] != 0 and isolated["outcome"] == "fail"
        assert "libKGENCompilerRTShared" in isolated["error"]
        assert "calls" not in isolated
        assert any("$CHECKOUT/.pixi/" in path and "libKGENCompilerRTShared" in path
                   for path in control["loaded_images"])
        assert not any("libKGENCompilerRTShared" in path for path in isolated["loaded_images"])
        canaries = isolated["unreadable_checks"] + isolated["absent_checks"]
        assert len(canaries) == 2
        for report in (control, isolated):
            assert report["python_flags"] == {"isolated": 1, "no_site": 1, "dont_write_bytecode": 1}
            assert not any(name.startswith(("PIXI", "CONDA", "MODULAR", "MOJO", "DYLD", "LD_", "PYTHON"))
                           for name in report["environment_keys"])
        source_maps.append(manifest["build_input_sha256"])
        print(f"PASS {directory.name}: {len(members)} retained wheel members; recorded installed hashes reconcile; "
              "8 control calls pass; isolation catches missing runtime")
    assert all(mapping == source_maps[0] for mapping in source_maps)
    if len(source_maps) > 1:
        print("Build-input hashes match across these runs; platform behavior is assessed separately.")


if __name__ == "__main__":
    main()
