"""Reuse standalone syntax tools built against the pinned Mojo environment."""

import errno
import hashlib
import os
import subprocess
import sys
import tempfile
from pathlib import Path


def cached_parser(root: Path, entry: Path, namespace: str) -> Path:
    # Hash the source and pinned environment so a changed grammar or toolchain
    # can never use a binary from an earlier version of this checkout.
    digest = hashlib.sha256(os.uname().machine.encode())
    inputs = [root / "pixi.toml", root / "pixi.lock", entry]
    for source in inputs + sorted((root / "src").rglob("*.mojo")):
        digest.update(str(source.relative_to(root)).encode() + b"\0")
        digest.update(hashlib.sha256(source.read_bytes()).digest())
    cache = root / "build" / namespace
    try:
        cache.mkdir(parents=True, exist_ok=True)
        if not os.access(cache, os.W_OK):
            raise PermissionError(errno.EACCES, "cache is read-only")
    except OSError as exc:
        if exc.errno not in (errno.EROFS, errno.EACCES):
            raise
        cache = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "mojj" / namespace
        cache.mkdir(parents=True, exist_ok=True)
        digest.update(os.fsencode(root))
    binary = cache / digest.hexdigest()
    if not binary.exists():
        # Publish only a complete build, even when two editor windows start together.
        with tempfile.TemporaryDirectory(dir=cache) as staging:
            output = Path(staging) / "parser"
            subprocess.run(["pixi", "run", "mojo", "build", "-I", "src", str(entry.relative_to(root)),
                            "-o", str(output)], cwd=root, check=True, stdout=sys.stderr)
            output.replace(binary)
    return binary
