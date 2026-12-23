"""Bill the callable phrases and verify expansion with Mojj's parser."""
import argparse
import re
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE / "phrase-ledger"))
from ledger import (
    Leaves, Valence, discover, run_probe, staged_leaves, trial_source, trial_steps,
    verify_typed_replay,
)


def transpose_replay():
    args = ["source", "axes"]

    def stages(file):
        return trial_steps({"file": file, "block": 0}, args)

    steps = stages("transpose-positions.mojj")
    old = stages("transpose-axis-order.mojj")
    assert steps[:4] == old[:4]
    assert steps[9:] == old[8:]
    assert steps[4][0] == "boundaries" and steps[8][0] == "checkedUnit"
    recipe = {
        "id": "positions", "arguments": args, "steps": steps,
        "typed_replay": {"entry": "def dyad(axes: Noun, source: Noun) raises -> Noun:"},
    }
    # Reuse the exact frame, error and payload probes from the previous trial.
    template = (HERE / "transpose-axis-order.mojo").read_text()
    template = template.replace(
        '        env.assign("axes", axes.copy())\n        env.assign("source", source.copy())',
        '        env.assign("source", source.copy())\n        env.assign("axes", axes.copy())',
    )
    start = template.index('        env.assign("sortedAxes"')
    end = template.index('        env.assign("remaining"', start)
    assignments = "".join(
        f'        env.assign("{name}", evaluate["{body}"](env))\n'
        for name, body in steps[4:9]
    )
    typed = template[:start] + assignments + template[end:]
    verify_typed_replay(recipe, typed)
    return recipe, typed


def main():
    if not __debug__:
        raise RuntimeError("the trial requires assertions")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--transpose", action="store_true", help="run the fully composed replay")
    options = parser.parse_args()
    recipe, transpose_source = transpose_replay()
    aliases, blocks, expand = trial_source("search-positions.mojj")
    assert len(blocks) == 4
    for block in blocks:
        assert block.strip().endswith("source lowerBounds queries\nsource numpy.searchsorted queries")
    typed = (HERE / "search-positions.mojo").read_text()
    bodies = dict(re.findall(r'^comptime (LOWER|UPPER) = "([^"]+)"$', typed, re.M))
    assert bodies["LOWER"] == aliases["lowerBounds"]
    aliases["upperPositions"] = expand("(shape of left) drop (positions of (left append keys))", aliases)
    assert bodies["UPPER"] == expand(
        "(shape of right) reshape (upperPositions minus (positions of keys))", aliases
    )
    requests = {key: ("parse", body) for key, body in bodies.items()}
    requests.update({f"recipe:positions:{name}": ("parse", body) for name, body in recipe["steps"]})
    requests["adapter"] = ("parse", "right rank _ 1 _")
    asts = run_probe(requests)[0]
    kinds, scientific, _, _ = discover()
    billing = Leaves(kinds, scientific)
    for key in bodies:
        cell = billing.expression(asts[key], valence=Valence.DYAD)
        end = "HEAD/D" if key == "LOWER" else "DROP/D"
        assert cell == {
            "MINUS/D", "NUMPY_ARGSORT/M", "RAVEL_APPEND/D", "RAVEL_APPEND/M",
            "SHAPE_RESHAPE/D", "SHAPE_RESHAPE/M", end,
        }
        print(key, len(cell), sorted(cell))
    cell = staged_leaves(recipe, asts, billing)
    rank = billing.expression(asts["adapter"], valence=Valence.DYAD)
    assert len(cell) == 21 and len(cell | rank) == 23
    assert not any("TRANSPOSE" in x or "SEARCHSORTED" in x for x in cell)
    print("Transpose", len(cell), "cell leaves,", len(cell | rank), "with rank", sorted(cell))
    if options.transpose:
        with TemporaryDirectory() as tmp:
            trial = Path(tmp) / "positions.mojo"
            trial.write_text(transpose_source)
            for flags in ([], ["--fp-mode", "contract=off"]):
                result = subprocess.run(
                    ["mojo", "run", *flags, "-I", "src", str(trial)],
                    cwd=HERE.parents[2], check=True, stdout=subprocess.PIPE, text=True,
                )
                print(result.stdout, end="")
                assert result.stdout.splitlines() == [
                    "689 signed control vectors; 185 bit-exact accepted results",
                    "5 accepted and 11 rejected scalar, range and normalization probes",
                    "2 huge-empty comparisons, including every axis at rank 65",
                    "8 rank-frame comparisons, including 2 matching rejections",
                ]


if __name__ == "__main__":
    main()
