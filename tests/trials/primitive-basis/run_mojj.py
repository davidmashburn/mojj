"""Run primitive-basis `.mojj` trials through `bin/mojj`.

With no arguments, run every trial here and then `boolean.py`. With
`DERIVED_CHECK=1`, compare derived phrases to native references in each
`source is …` block (all display lines in a block must print the same
result). Trials without `source is` blocks fall back to matching the
last two printed results.
"""
from __future__ import annotations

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


def main(argv: list[str]) -> int:
    paths = [Path(arg).resolve() for arg in argv] or sorted(HERE.glob("*.mojj"))
    failed = False
    for path in paths:
        if run_mojj(path):
            failed = True
    if not argv:
        checker = HERE / "boolean.py"
        print(checker.relative_to(ROOT), flush=True)
        if subprocess.run([sys.executable, str(checker)], cwd=ROOT).returncode:
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))