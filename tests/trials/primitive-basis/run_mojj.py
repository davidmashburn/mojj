"""Run primitive-basis `.mojj` trials through `bin/mojj`.

With no arguments, run every trial here and then `boolean.py`. With
`DERIVED_CHECK=1`, compare derived phrases to native references in each
`source is …` block (all display lines in a block must print the same
result). For unpaired displays in this directory, check the entire
file against its witness. External scripts without blocks retain the
last-two-results fallback. Pass --grouped first to combine one-line trial
sentences into bounded cells in the same REPL.
"""
from __future__ import annotations

import argparse
import os
import selectors
import signal
import subprocess
import sys
from pathlib import Path
from time import monotonic

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
MOJJ = ROOT / "bin" / "mojj"
IDLE_SETTING = "MOJJ_TRIAL_IDLE_SECONDS"
DERIVED_CHECK = os.environ.get("DERIVED_CHECK") == "1"


def _is_definition(line: str) -> bool:
    stripped = line.strip()
    if not stripped or stripped.startswith("#"):
        return True
    if stripped.split(maxsplit=1)[:1] == ["modifier"]:
        return True
    if " is " not in stripped:
        return False
    left = stripped.split(" is ", 1)[0].strip()
    return left.isidentifier()


def _displays(content: str) -> tuple[list[str], list[list[str]]]:
    """Collect display sentences before and within source blocks, in order."""
    preamble: list[str] = []
    groups: list[list[str]] = []
    current = preamble
    for line in content.splitlines():
        if line.strip().startswith("source is "):
            current = []
            groups.append(current)
        elif not _is_definition(line):
            current.append(line.strip())
    return preamble, [group for group in groups if group]


def check_derived_file(path: Path, stdout: str) -> int:
    def fail(reason: str) -> int:
        print(f"derived check failed: {reason}", file=sys.stderr, flush=True)
        return 1

    preamble, groups = _displays(path.read_text())
    statements = preamble + [stmt for group in groups for stmt in group]
    results = [line for line in stdout.splitlines() if line.strip()]
    local = path.resolve().parent == HERE
    if not groups and not local:
        if len(results) < 2:
            print("derived check: skipped (no source blocks)", flush=True)
        elif results[-2] != results[-1]:
            return fail(f"last two results differ: {results[-2:]!r}")
        else:
            print("derived check: last two results match", flush=True)
        return 0

    if len(results) != len(statements):
        return fail(f"expected {len(statements)} results, got {len(results)}")

    unpaired = (local and bool(preamble)) or not groups or any(len(group) == 1 for group in groups)
    if unpaired:
        witness = HERE / "witnesses" / (path.stem + ".txt")
        if not local or not witness.is_file() or not statements:
            return fail("unpaired displays require a checked-in witness")
        expected = witness.read_text().splitlines()
        if len(expected) != len(statements):
            return fail(f"{witness.name} has {len(expected)} lines for {len(statements)} displays")
        for stmt, want, got in zip(statements, expected, results):
            if got != want:
                return fail(f"{stmt!r} expected {want!r}, got {got!r}")

    pos = len(preamble)
    for index, group in enumerate(groups, 1):
        first = results[pos]
        for stmt in group:
            got = results[pos]
            if got != first:
                return fail(f"block {index}, {stmt!r} expected {first!r}, got {got!r}")
            pos += 1
    print(
        f"derived check: {len(groups)} block(s), {len(results)} compared result(s) match",
        flush=True,
    )
    return 0


def idle_limit() -> int | None:
    value = os.environ.get(IDLE_SETTING)
    if value is None:
        return None
    if not value.isascii() or not value.isdecimal() or not 1 <= int(value) <= 86400:
        raise ValueError(f"{IDLE_SETTING} must be a whole number of seconds from 1 to 86400")
    return int(value)


def run_bounded(command: list[str], seconds: float) -> subprocess.CompletedProcess:
    """Bound silence between displays, including startup and REPL shutdown."""
    output = bytearray()
    with selectors.DefaultSelector() as ready, subprocess.Popen(
        command, cwd=ROOT, start_new_session=True, stdout=subprocess.PIPE,
    ) as proc:
        try:
            ready.register(proc.stdout, selectors.EVENT_READ)
            while True:
                deadline = monotonic() + seconds
                if not ready.select(seconds):
                    raise subprocess.TimeoutExpired(command, seconds)
                block = os.read(proc.stdout.fileno(), 65536)
                if not block:
                    break
                output.extend(block)
            # EOF consumes the current allowance. It isn't another display.
            code = proc.wait(timeout=max(0.0, deadline - monotonic()))
        except BaseException as error:
            # The CLI owns Pixi, Mojo and the debugger. Killing just the CLI
            # can leave a descendant holding stdout and the CI job open.
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            if isinstance(error, subprocess.TimeoutExpired):
                error.output = bytes(output)
            raise
    return subprocess.CompletedProcess(command, code, stdout=output.decode())


def run_mojj(path: Path, seconds: int | None, classifier: Path | None = None) -> int:
    label = os.path.relpath(path, ROOT)
    print(label, flush=True)
    if classifier is None:
        command = [sys.executable, str(MOJJ), "run", str(path)]
    else:
        command = [sys.executable, str(HERE / "grouped.py"), str(path), str(classifier)]
    if seconds is None:
        result = subprocess.run(
            command, cwd=ROOT, stdout=subprocess.PIPE if DERIVED_CHECK else None, text=True,
        )
    else:
        try:
            result = run_bounded(command, seconds)
        except subprocess.TimeoutExpired as error:
            print(error.output.decode(errors="replace"), end="", flush=True)
            print(f"{label}: no CLI output for {seconds}s", file=sys.stderr, flush=True)
            return 1
    if result.stdout is not None:
        print(result.stdout, end="", flush=True)
    if result.returncode or not DERIVED_CHECK:
        return result.returncode
    return check_derived_file(path, result.stdout)


def partition(paths: list[Path], count: int) -> list[list[Path]]:
    """Balance by submitted lines, keeping every file in its own REPL."""
    def weight(path):
        return sum(1 for line in path.read_text().splitlines()
                   if line.strip() and not line.lstrip().startswith("#"))

    groups = [[] for _ in range(count)]
    loads = [0] * count
    for size, path in sorted(((weight(p), p) for p in paths), reverse=True):
        index = min(range(count), key=lambda i: (loads[i], len(groups[i])))
        groups[index].append(path)
        loads[index] += size
    return [sorted(group) for group in groups]


def select(argv: list[str], *, description=__doc__) -> tuple[list[Path], bool]:
    parser = argparse.ArgumentParser(description=description)
    parser.add_argument("--shard", metavar="I/N", help="Run part I of N, numbered from one")
    parser.add_argument("paths", nargs="*", type=Path)
    args = parser.parse_args(argv)
    if args.paths:
        if args.shard is not None:
            parser.error("--shard cannot be combined with explicit paths")
        return [path.resolve() for path in args.paths], False
    paths = sorted(HERE.glob("*.mojj"))
    if args.shard is None:
        return paths, True
    try:
        index, count = map(int, args.shard.split("/"))
    except ValueError:
        parser.error("expected --shard I/N")
    if not 1 <= index <= count <= len(paths):
        parser.error(f"expected 1 <= I <= N <= {len(paths)}")
    return partition(paths, count)[index - 1], index == 1


def main(argv: list[str]) -> int:
    grouped = argv[:1] == ["--grouped"]
    paths, check_boolean = select(argv[1:] if grouped else argv)
    try:
        seconds = idle_limit()
    except ValueError as error:
        print(error, file=sys.stderr)
        return 2
    if not grouped:
        return run_all(paths, check_boolean, seconds)
    return run_all(paths, check_boolean, seconds, trial_classifier())


def trial_classifier() -> Path:
    sys.path.insert(0, str(MOJJ.parent))
    try:
        from mojj_build import cached_parser
    finally:
        sys.path.pop(0)
    return cached_parser(ROOT, HERE / "classify.mojo", "trial-classifier")


def run_all(paths, check_boolean, seconds, classifier=None):
    failed = False
    for path in paths:
        if run_mojj(path, seconds, classifier):
            failed = True
    if check_boolean:
        checker = HERE / "boolean.py"
        print(checker.relative_to(ROOT), flush=True)
        if subprocess.run([sys.executable, str(checker)], cwd=ROOT).returncode:
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
