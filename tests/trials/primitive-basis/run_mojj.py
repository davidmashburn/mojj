"""Run primitive-basis `.mojj` trials through `bin/mojj`.

With no arguments, run every trial here and then `boolean.py`. With
`DERIVED_CHECK=1`, compare derived phrases to native references in each
`source is …` block (all display lines in a block must print the same
result). Trials without `source is` blocks fall back to matching the
last two printed results.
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


def _source_blocks(content: str) -> list[list[str]]:
    blocks: list[list[str]] = []
    current: list[str] = []
    for line in content.splitlines():
        if line.strip().startswith("source is ") and current:
            blocks.append(current)
            current = []
        current.append(line)
    if current:
        blocks.append(current)
    return blocks


def _display_statements(block: list[str]) -> list[str]:
    if not any(l.strip().startswith("source is ") for l in block):
        return []
    stmts: list[str] = []
    for line in block:
        if _is_definition(line):
            continue
        stmts.append(line.strip())
    return stmts


def _result_lines(stdout: str) -> list[str]:
    # Mojj prints one line per evaluated sentence (shape prefix, vectors, scalars).
    skip_prefixes = ("mojj>", "Error", "error:")
    out: list[str] = []
    for ln in stdout.splitlines():
        if not ln.strip():
            continue
        if any(ln.startswith(p) for p in skip_prefixes):
            continue
        out.append(ln)
    return out


def check_derived_file(path: Path, stdout: str) -> int:
    content = path.read_text()
    blocks = _source_blocks(content)
    groups = [_display_statements(b) for b in blocks if _display_statements(b)]
    results = _result_lines(stdout)

    if not groups:
        # Witness-only trials (arithmetic, tally, boolean tables) skip block checks.
        if len(results) < 2:
            print("derived check: skipped (no source blocks)", flush=True)
            return 0
        if len(results) >= 2 and results[-2] == results[-1]:
            print("derived check: last two results match", flush=True)
            return 0
        print(
            "derived check failed; last two results:",
            *results[-2:],
            sep="\n  ",
            file=sys.stderr,
            flush=True,
        )
        return 1

    expected = sum(len(g) for g in groups)
    if len(results) < expected:
        print(
            f"derived check failed: expected {expected} results, got {len(results)}",
            file=sys.stderr,
            flush=True,
        )
        return 1

    offset = len(results) - expected
    if offset < 0:
        offset = 0
    # Allow preamble displays before first `source is` block.
    slice_start = len(results) - expected
    chunk = results[slice_start:]
    pos = 0
    for block_idx, group in enumerate(groups):
        block_results = chunk[pos : pos + len(group)]
        pos += len(group)
        if len(block_results) != len(group):
            print(f"derived check failed: block {block_idx + 1} size mismatch", file=sys.stderr)
            return 1
        first = block_results[0]
        for stmt, got in zip(group, block_results):
            if got != first:
                print(
                    f"derived check failed in block {block_idx + 1}",
                    f"  sentence: {stmt!r}",
                    f"  expected: {first!r}",
                    f"  got:      {got!r}",
                    sep="\n",
                    file=sys.stderr,
                    flush=True,
                )
                return 1
    print(
        f"derived check: {len(groups)} block(s), {expected} compared result(s) match",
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


def select(argv: list[str]) -> tuple[list[Path], bool]:
    parser = argparse.ArgumentParser(description=__doc__)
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
