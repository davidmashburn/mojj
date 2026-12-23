"""Exercise S6 provenance checks without compiling a wheel or requiring macOS."""

from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

import reproduce as trial


MODERN = """Load command 9
      cmd LC_BUILD_VERSION
  cmdsize 32
 platform 1
    minos 11.0
      sdk 27.3
   ntools 1
     tool 3
  version 27200.0
"""
LEGACY = """Load command 4
      cmd LC_VERSION_MIN_MACOSX
  cmdsize 16
  version 12.1.2
      sdk 13.0
"""


class Provenance(unittest.TestCase):
    def setUp(self):
        directory = TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.before = {"python/src/mojj/__init__.py": {"sha256": "source"}}
        self.source = {"mojj/__init__.py": "source"}

    def verify(self, payload, generated=False):
        def commands(command):
            self.assertEqual(command[:2], ["otool", "-l"])
            return {"_prepared.abi3.so": MODERN, "libmojj_python.dylib": LEGACY}[command[2].name]

        return trial.verify_python(payload, self.before, generated, self.root, self.root, commands)

    def test_versions(self):
        self.assertEqual(trial.linked_minimum(MODERN), (11, 0, 0))
        self.assertEqual(trial.linked_minimum(LEGACY + MODERN), (12, 1, 2))
        for bad in ("", MODERN.replace("minos", "missing"), LEGACY.replace("12.1.2", "unknown")):
            with self.assertRaises(ValueError):
                trial.linked_minimum(bad)

    def test_historical_sources(self):
        self.assertEqual(self.verify(self.source), {})
        for bad in ({}, {"mojj/__init__.py": "other"}, {**self.source, "mojj/extra.py": "extra"},
                    {**self.source, trial.DEPLOYMENT: "unexpected"}):
            with self.assertRaises(AssertionError):
                self.verify(bad)

    def test_generated_manifest(self):
        hashes = {}
        for name in trial.MACOS_RUNTIME:
            (self.root / name).write_bytes(name.encode())
            hashes[name] = trial.sha256(name.encode())
        manifest = f"MINIMUM_MACOS = (12, 1, 2)\nRUNTIME_SHA256 = {hashes!r}\n"
        payload = {**self.source, trial.DEPLOYMENT: trial.sha256(manifest.encode())}
        self.assertEqual(self.verify(payload, True)["runtime_sha256"], hashes)
        for bad in (self.source, {**payload, trial.DEPLOYMENT: "wrong"}):
            with self.assertRaises(AssertionError):
                self.verify(bad, True)
        (self.root / trial.MACOS_RUNTIME[0]).write_bytes(b"changed")
        with self.assertRaises(AssertionError):
            self.verify(payload, True)
