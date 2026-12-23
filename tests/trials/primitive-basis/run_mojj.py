"""Run primitive-basis `.mojj` trials through `bin/mojj`.

With no arguments, run every trial here and then `boolean.py`. With
`DERIVED_CHECK=1`, compare derived phrases to native references in each
`source is …` block (all display lines in a block must print the same
result). For unpaired displays in this directory, check the entire
file against its witness. External scripts without blocks retain the
last-two-results fallback.
"""
from __future__ import annotations

import argparse
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
MOJJ = ROOT / "bin" / "mojj"
DERIVED_CHECK = os.environ.get("DERIVED_CHECK") == "1"


def _is_definition(line: str) -> bool:
    stripped = line.strip()
    if not stripped or stripped.startswith("#"):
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


def run_mojj(path: Path) -> int:
    print(os.path.relpath(path, ROOT), flush=True)
    result = subprocess.run(
        [sys.executable, str(MOJJ), "run", str(path)],
        cwd=ROOT,
        stdout=subprocess.PIPE if DERIVED_CHECK else None,
        text=True,
    )
    if not DERIVED_CHECK:
        return result.returncode
    print(result.stdout, end="", flush=True)
    return result.returncode or check_derived_file(path, result.stdout)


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
    paths, check_boolean = select(argv)
    failed = False
    for path in paths:
        if run_mojj(path):
            failed = True
    if check_boolean:
        checker = HERE / "boolean.py"
        print(checker.relative_to(ROOT), flush=True)
        if subprocess.run([sys.executable, str(checker)], cwd=ROOT).returncode:
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
