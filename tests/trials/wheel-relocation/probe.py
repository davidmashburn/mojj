#!/usr/bin/env python3
"""Exercise an installed wheel under -I -S; print one JSON report, even on failure."""
from array import array
import argparse
import ctypes
import hashlib
from enum import StrEnum
import importlib.util
import json
import os
from pathlib import Path
import platform
import sys
import traceback


class Outcome(StrEnum):
    PASS = "pass"
    FAIL = "fail"


class FailureKind(StrEnum):
    MISSING_RUNTIME = "missing_runtime"
    UNEXPECTED = "unexpected"


def sha256_file(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def preload_libraries(paths, *, expected_sha256):
    loaded = []
    for path in paths:
        path = path.resolve()
        digest = sha256_file(path)
        if digest != expected_sha256[path.name]:
            raise ValueError(f"Runtime digest mismatch for {path.name}")
        ctypes.CDLL(str(path), mode=ctypes.RTLD_GLOBAL)
        loaded.append({"path": str(path), "sha256": digest})
    return loaded


def images():
    if sys.platform == "darwin":
        process = ctypes.CDLL(None)
        count = process._dyld_image_count
        count.restype = ctypes.c_uint32
        name = process._dyld_get_image_name
        name.argtypes = [ctypes.c_uint32]
        name.restype = ctypes.c_char_p
        return sorted({os.fsdecode(name(i)) for i in range(count())})
    return sorted({line.split()[-1] for line in Path("/proc/self/maps").read_text().splitlines()
                   if "/" in line and not line.endswith("(deleted)")})


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("installed", type=Path)
    parser.add_argument("--forbid", type=Path, action="append", default=[])
    parser.add_argument("--unreadable", type=Path, action="append", default=[])
    parser.add_argument("--absent", type=Path, action="append", default=[])
    parser.add_argument("--preload", type=Path, action="append", default=[],
                        help="Private runtime copies to ctypes-load before import, in dependency order")
    parser.add_argument("--preload-expected-sha256", type=Path,
                        help="JSON map of basename to sha256 for each --preload path")
    args = parser.parse_args()
    if bool(args.preload) != bool(args.preload_expected_sha256):
        parser.error("use --preload and --preload-expected-sha256 together")
    installed = args.installed.resolve()
    report = {
        "outcome": Outcome.FAIL,
        "python": sys.version,
        "executable": sys.executable,
        "platform": platform.platform(),
        "machine": platform.machine(),
        "cwd": os.getcwd(),
        "environment_keys": sorted(os.environ),
        "environment": {name: os.environ[name] for name in ("PATH", "HOME", "TMPDIR", "LANG")
                        if name in os.environ},
        "python_flags": {name: getattr(sys.flags, name) for name in (
            "isolated", "no_site", "dont_write_bytecode",
        )},
        "initial_sys_path": sys.path[:],
        "installed": str(installed),
        "forbidden_prefixes": list(map(str, args.forbid)),
        "unreadable_checks": [],
        "absent_checks": [],
        "failure_kind": FailureKind.UNEXPECTED,
    }
    try:
        assert sys.flags.isolated and sys.flags.no_site and sys.flags.dont_write_bytecode
        assert not any(k.startswith(("PIXI", "CONDA", "MODULAR", "MOJO", "DYLD", "LD_", "PYTHON"))
                       for k in os.environ), "Developer/loader overrides must be absent"
        for path in args.unreadable:
            try:
                with path.open("rb") as stream:
                    stream.read(1)
            except PermissionError:
                report["unreadable_checks"].append({"path": str(path), "permission_denied": True})
            else:
                raise AssertionError(f"Isolation did not deny reading {path}")
        for path in args.absent:
            try:
                with path.open("rb") as stream:
                    stream.read(1)
            except FileNotFoundError:
                report["absent_checks"].append({"path": str(path), "not_found": True})
            else:
                raise AssertionError(f"Isolation did not hide {path}")
        assert importlib.util.find_spec("mojj") is None, "Mojj already on the interpreter path"
        assert importlib.util.find_spec("numpy") is None, "This probe needs no site packages"
        sys.path.insert(0, str(installed))

        def audit(event, arguments):
            if event.startswith(("subprocess.", "os.exec", "os.spawn", "os.posix_spawn")) or event in (
                "os.system", "os.fork", "os.forkpty", "socket.connect",
            ):
                raise AssertionError(f"Unexpected process/network operation: {event}")

        sys.addaudithook(audit)
        if args.preload:
            expected = json.loads(args.preload_expected_sha256.read_text())
            report["preloaded_libraries"] = preload_libraries(args.preload, expected_sha256=expected)
        try:
            import mojj as jj
            from mojj import _native, _prepared
        except (ImportError, OSError) as error:
            cause = error.__cause__ or error
            if ("Library not loaded: @rpath/libKGENCompilerRTShared.dylib" in str(cause)
                    or "libKGENCompilerRTShared.so: cannot open shared object file" in str(cause)):
                report["failure_kind"] = FailureKind.MISSING_RUNTIME
            raise

        assert Path(jj.__file__).resolve().is_relative_to(installed)
        assert Path(_prepared.__file__).resolve().is_relative_to(installed)
        assert Path(_native.library._name).resolve().is_relative_to(installed)
        report["modules"] = {"mojj": jj.__file__, "prepared": _prepared.__file__,
                             "native": _native.library._name}
        assert jj.square(-2.5) == 6.25
        assert jj.square([1, -2, 3]) == [1.0, 4.0, 9.0]
        assert jj.mean([1, 2, 3, 4]) == 2.5
        energy = jj.prepare("sum of square")
        assert energy([3, 4]) == 25.0
        assert energy(array("d", [5, 12])) == 169.0
        assert energy([]) == 0.0
        assert jj.prepare("minus of square")([3, 4]) == [-9.0, -16.0]
        assert jj.prepare("square derivative")(3.0) == 6.0
        report["calls"] = {"square_scalar": 6.25, "square_vector": [1.0, 4.0, 9.0],
                           "mean": 2.5, "prepared_energy": 25.0, "prepared_buffer": 169.0,
                           "prepared_empty": 0.0, "prepared_vector": [-9.0, -16.0],
                           "prepared_derivative": 6.0}
        loaded = images()
        report["loaded_images"] = loaded
        for image in loaded:
            assert not any(Path(image).is_relative_to(path) for path in args.forbid), image
        if args.preload:
            requested = {path.resolve() for path in args.preload}
            names = {path.name for path in requested}
            observed = {Path(image).resolve() for image in loaded if Path(image).name in names}
            assert observed == requested, (observed, requested)
        report["outcome"] = Outcome.PASS
        report["failure_kind"] = None
    except Exception:
        report["error"] = traceback.format_exc()
        report["loaded_images"] = images()
    print(json.dumps(report, indent=2))
    return 0 if report["outcome"] == Outcome.PASS else 1


if __name__ == "__main__":
    raise SystemExit(main())
