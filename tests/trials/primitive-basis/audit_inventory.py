"""Parse inventory.md and report primitive-basis census counts."""
from __future__ import annotations

import argparse
import re
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
HERE = Path(__file__).resolve().parent
DEFAULT_INVENTORY = HERE / "inventory.md"

STATUSES = frozenset({"derived", "native-only", "trial-linked", "open"})
SHORT = {
    "derived": "derived",
    "native-only": "native",
    "trial-linked": "trial",
    "open": "open",
}
_STATUS_ALT = "|".join(re.escape(s) for s in sorted(STATUSES))
ROW_RE = re.compile(
    rf"^\|\s*(?:`([^`]+)`|([^|]+?))\s*\|\s*([^|]+?)\s*\|\s*({_STATUS_ALT})\s*\|"
)
SRC_WORD_RE = re.compile(r"_\w*Word\[\s*\"([^\"]+)\"")


def parse_inventory(path: Path) -> list[tuple[str, str, str, str]]:
    """Return (name, valence, status, section) for each inventory row."""
    text = path.read_text(encoding="utf-8")
    section = ""
    rows: list[tuple[str, str, str, str]] = []
    for line in text.splitlines():
        if line.startswith("## "):
            section = line.removeprefix("## ").strip()
            continue
        match = ROW_RE.match(line)
        if not match:
            continue
        name = (match.group(1) or match.group(2)).strip()
        valence, status = match.group(3).strip(), match.group(4)
        rows.append((name, valence, status, section))
    return rows


def grep_src_word_names(src_root: Path) -> set[str]:
    names: set[str] = set()
    for path in src_root.rglob("*.mojo"):
        for match in SRC_WORD_RE.finditer(path.read_text(encoding="utf-8")):
            names.add(match.group(1))
    return names


def counts_by_short_status(rows: list[tuple[str, str, str, str]]) -> Counter[str]:
    counter: Counter[str] = Counter()
    for _, _, status, _ in rows:
        counter[SHORT[status]] += 1
    return counter


def markdown_readme_snippet(
    rows: list[tuple[str, str, str, str]],
    *,
    inventory_name: str,
) -> str:
    total = len(rows)
    by_status = counts_by_short_status(rows)
    order = ("derived", "native", "trial", "open")
    lines = [
        "## Inventory census",
        "",
        f"Parsed from [{inventory_name}](inventory.md) "
        f"(`python3 tests/trials/primitive-basis/audit_inventory.py`).",
        "",
        f"**{total}** rows — "
        + ", ".join(f"{by_status[k]} {k}" for k in order if by_status[k])
        + ".",
        "",
        "| Status | Count |",
        "| --- | ---: |",
    ]
    for key in order:
        lines.append(f"| `{key}` | {by_status[key]} |")
    lines.append("")
    return "\n".join(lines)


def format_report(
    rows: list[tuple[str, str, str, str]],
    *,
    inventory_path: Path,
    src_names: set[str] | None,
) -> str:
    parts: list[str] = []
    total = len(rows)
    by_status = counts_by_short_status(rows)
    parts.append(f"Inventory: {inventory_path.relative_to(ROOT)}")
    parts.append(f"Total rows: {total}")
    parts.append("")
    parts.append("By status (derived / native / trial / open):")
    for key in ("derived", "native", "trial", "open"):
        parts.append(f"  {key}: {by_status[key]}")
    parts.append("")
    by_section: Counter[str] = Counter()
    for _, _, status, section in rows:
        by_section[section or "(no section)"] += 1
    parts.append("Rows per section:")
    for section, count in sorted(by_section.items(), key=lambda item: (-item[1], item[0])):
        parts.append(f"  {count:3d}  {section}")

    if src_names is not None:
        inv_names = {name for name, _, _, _ in rows}
        only_inventory = sorted(inv_names - src_names)
        only_src = sorted(src_names - inv_names)
        overlap = len(inv_names & src_names)
        parts.append("")
        parts.append(
            f"Src _*Word[\"…\"] registrations under src/mojj: {len(src_names)} "
            f"({overlap} names also listed in inventory)"
        )
        parts.append(
            "Note: inventory lists public phrase/API names; src registry is partial "
            "(kernels + NumPy/SciPy words), not Expr[source] literals."
        )
        if only_inventory:
            preview = ", ".join(only_inventory[:12])
            suffix = f" … +{len(only_inventory) - 12} more" if len(only_inventory) > 12 else ""
            parts.append(f"  In inventory, not in _Word scan: {preview}{suffix}")
        if only_src:
            preview = ", ".join(only_src[:12])
            suffix = f" … +{len(only_src) - 12} more" if len(only_src) > 12 else ""
            parts.append(f"  In _Word scan, not in inventory: {preview}{suffix}")

    parts.append("")
    parts.append("--- README markdown snippet ---")
    parts.append(markdown_readme_snippet(rows, inventory_name=inventory_path.name))
    return "\n".join(parts)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--inventory",
        type=Path,
        default=DEFAULT_INVENTORY,
        help="path to inventory.md",
    )
    parser.add_argument(
        "--src",
        action="store_true",
        help="grep src/mojj for _UnaryWord/_DyadWord-style registrations",
    )
    parser.add_argument(
        "--readme",
        action="store_true",
        help="print only the README markdown snippet",
    )
    args = parser.parse_args(argv)
    inventory_path = args.inventory.resolve()
    rows = parse_inventory(inventory_path)
    if not rows:
        print(f"No inventory rows parsed from {inventory_path}", file=sys.stderr)
        return 1
    src_names = grep_src_word_names(ROOT / "src" / "mojj") if args.src else None
    if args.readme:
        print(markdown_readme_snippet(rows, inventory_name=inventory_path.name))
    else:
        print(format_report(rows, inventory_path=inventory_path, src_names=src_names))
    return 0


if __name__ == "__main__":
    sys.exit(main())