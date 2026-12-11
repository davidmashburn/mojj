"""Check the existing integer-table transpose against the Lean coordinate formula."""

import subprocess
import sys

from check_transpose import ROOT, check_displays


def main() -> None:
    phrase = ROOT / "tests/trials/primitive-basis/swapaxes-rank2.mojj"
    definitions, fixtures = phrase.read_text().split("\n\n", 1)
    if not fixtures.startswith("source is "):
        raise ValueError("Expected a verb preamble followed by fixture inputs")
    sentences = [definitions]
    expected = []
    shapes = [(0, 0), (0, 4), (3, 0), (1, 3), (4, 1), (2, 5), (4, 3)]
    for height, width in shapes:
        # Distinct data keep a correct index table distinguishable from a correct gather.
        sentences.append(f"source is {height} {width} reshape 37 plus iota {height * width}")
        sentences.extend(["sourceIndices source", "swapAxes source"])
        offsets = [r * width + c for c in range(width) for r in range(height)]
        expected.extend([([width, height], offsets), ([width, height], [37 + k for k in offsets])])

    # Probe selected cells using the phrase's checked Int dyads. Materializing
    # all axis vectors or a dense source at these extents is impractical.
    layouts = [(2**45, 1), (1, 2**53 + 2), (3, (2**63 - 1) // 3)]
    for height, width in layouts:
        row, column = height - 1, width - 1
        sentences.extend([
            f"selectedRows is ravel {row}",
            f"selectedColumns is ravel {column}",
            f"starts is selectedRows times {width}",
            "starts",
            "selectedColumns (plus table) starts",
        ])
        expected.extend([(None, [row * width]), ([1, 1], [row * width + column])])

    run = subprocess.run(
        [sys.executable, str(ROOT / "bin/mojj"), "run", "-"],
        input="\n".join(sentences) + "\n", text=True, capture_output=True, cwd=ROOT,
    )
    if run.returncode:
        raise RuntimeError(run.stderr or run.stdout)
    check_displays(run.stdout, expected)
    print(f"Passed {len(shapes)} complete layouts and {len(layouts)} selected large coordinates")


if __name__ == "__main__":
    main()
