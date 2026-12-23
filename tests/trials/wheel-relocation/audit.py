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


def check_preload(directory, manifest, control, isolated):
    report = json.loads((directory / "preload.json").read_text())
    assert manifest["preload_exit"] == 0 and report["outcome"] == "pass"
    assert report["calls"] == control["calls"]
    for field in ("unreadable_checks", "absent_checks", "forbidden_prefixes"):
        assert report[field] == isolated[field], field
    assert len(report["unreadable_checks"]) == 2
    assert all(item["permission_denied"] for item in report["unreadable_checks"])
    names = ("libMSupportGlobals.dylib", "libAsyncRTRuntimeGlobals.dylib",
             "libKGENCompilerRTShared.dylib")
    expected = {name: manifest["runtime_sha256"][name] for name in names}
    assert manifest["runtime_private_copies"] == {
        name: {"sha256": digest} for name, digest in expected.items()
    }
    assert report["preloaded_libraries"] == [
        {"path": f"$WORK/runtime-private/{name}", "sha256": digest}
        for name, digest in expected.items()
    ]
    observed = {path for path in report["loaded_images"] if Path(path).name in names}
    assert observed == {item["path"] for item in report["preloaded_libraries"]}
    return report


def check_configured(directory, manifest, control, isolated, preload):
    names = set(manifest["runtime_private_copies"])
    reports = []
    for label in ("configured", "empty", "relative", "missing", "mismatch"):
        report = json.loads((directory / f"{label}.json").read_text())
        reports.append(report)
        assert "preloaded_libraries" not in report
        assert set(report["environment_keys"]) == set(isolated["environment_keys"]) | {"MOJJ_RUNTIME_DIR"}
        for field in ("unreadable_checks", "absent_checks", "forbidden_prefixes"):
            assert report[field] == isolated[field]
        observed = {path for path in report["loaded_images"] if Path(path).name in names}
        if label == "configured":
            assert manifest[label + "_exit"] == 0 and report["outcome"] == "pass"
            assert report["calls"] == control["calls"]
            assert observed == {item["path"] for item in preload["preloaded_libraries"]}
        else:
            assert manifest[label + "_exit"] != 0 and report["outcome"] == "fail"
            assert "ImportError:" in report["error"] and "MOJJ_RUNTIME_DIR" in report["error"]
            assert "calls" not in report and not observed
    return reports


def check_adjacent(directory, manifest, control, isolated):
    adjacent = json.loads((directory / "adjacent.json").read_text())
    local = json.loads((directory / "local.json").read_text())
    assert manifest["adjacent_exit"] != 0 and adjacent["outcome"] == "fail"
    assert adjacent["failure_kind"] == "missing_runtime" and "calls" not in adjacent
    assert manifest["local_exit"] == 0 and local["outcome"] == "pass"
    assert local["calls"] == control["calls"]
    for report in (adjacent, local):
        assert "preloaded_libraries" not in report
        for field in ("unreadable_checks", "absent_checks", "forbidden_prefixes"):
            assert report[field] == isolated[field]
        assert len(report["unreadable_checks"]) == 2
        assert all(item["permission_denied"] for item in report["unreadable_checks"])
    names = {"libMSupportGlobals.dylib", "libAsyncRTRuntimeGlobals.dylib", "libKGENCompilerRTShared.dylib"}
    assert manifest["adjacent_sha256"] == {name: manifest["runtime_sha256"][name] for name in names}
    assert manifest["local_bridge_sha256"] != manifest["installed_sha256"]["mojj/libmojj_python.dylib"]
    observed = {path for path in local["loaded_images"] if Path(path).name in names}
    assert observed == {f"$WORK/relocated-install/mojj/{name}" for name in names}
    commands = (directory / "local-dependencies.txt").read_text()
    assert "path @loader_path (offset" in commands and "$CHECKOUT/.pixi" not in commands
    return adjacent, local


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
        reports = [control, isolated]
        if manifest.get("preload_runtime"):
            assert manifest["isolated_failure_kind"] == isolated["failure_kind"] == "missing_runtime"
            preload = check_preload(directory, manifest, control, isolated)
            reports.append(preload)
            if "configured_exit" in manifest:
                reports.extend(check_configured(directory, manifest, control, isolated, preload))
                print("Configured directory passes 8 calls. Four invalid settings load no runtime images.")
        if "adjacent_exit" in manifest:
            reports.extend(check_adjacent(directory, manifest, control, isolated))
            print("Adjacent files alone fail. The local bridge loads all three and passes 8 calls.")
        for report in reports:
            assert report["python_flags"] == {"isolated": 1, "no_site": 1, "dont_write_bytecode": 1}
            assert not any(name.startswith(("PIXI", "CONDA", "MODULAR", "MOJO", "DYLD", "LD_", "PYTHON"))
                           for name in report["environment_keys"])
        source_maps.append(manifest["build_input_sha256"])
        print(f"PASS {directory.name}: {len(members)} retained wheel members; recorded installed hashes reconcile; "
              "8 control calls pass; isolation catches missing runtime")
        if manifest.get("preload_runtime"):
            print("8 sandboxed calls match control with three verified private runtime copies.")
    assert all(mapping == source_maps[0] for mapping in source_maps)
    if len(source_maps) > 1:
        print("Build-input hashes match across these runs; platform behavior is assessed separately.")


if __name__ == "__main__":
    main()
