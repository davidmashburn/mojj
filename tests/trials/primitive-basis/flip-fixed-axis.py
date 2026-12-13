"""Check fixed-axis recipes with the phrase ledger's actual parser and walker."""

import json
from pathlib import Path
import sys


HERE = Path(__file__).resolve().parent / "phrase-ledger"
sys.path.insert(0, str(HERE))
from ledger import Leaves, discover, run_probe


def main():
    pairs = (("flipud", 0), ("fliplr", 1))
    requests = {}
    for name, axis in pairs:
        target, recipe = f"numpy.{name}", f"numpy.flip axis {axis}"
        requests.update({
            f"{name}-target": ("parse", target),
            f"{name}-recipe": ("parse", recipe),
            f"{name}-target-rank": ("parse", f"{target} rank 2"),
            f"{name}-recipe-rank": ("parse", f"{recipe} rank 2"),
            f"{name}-target-axis": ("parse", f"{target} axis {axis}"),
            f"{name}-recipe-axis": ("parse", f"{recipe} axis {axis}"),
            f"{name}-target-derivative": ("parse", f"{target} derivative"),
            f"{name}-recipe-derivative": ("parse", f"({recipe}) derivative"),
        })

    asts, _, _ = run_probe(requests)
    kinds, scientific, _, _ = discover()
    walker = Leaves(kinds, scientific)
    replacements = set()
    target_leaves = set()
    rank_leaves = {"modifier/RANK/M", "literal/Int64/scalar/2"}
    for name, axis in pairs:
        target = {f"NUMPY_{name.upper()}/M"}
        recipe = {"NUMPY_FLIP/M", "modifier/AXIS/M", f"literal/Bool/scalar/{axis}"}
        assert walker.expression(asts[f"{name}-target"], "M") == target
        assert walker.expression(asts[f"{name}-recipe"], "M") == recipe
        assert walker.expression(asts[f"{name}-target-rank"], "M") == target | rank_leaves
        assert walker.expression(asts[f"{name}-recipe-rank"], "M") == recipe | rank_leaves
        for form in ("target", "recipe"):
            assert asts[f"{name}-{form}-axis"].error
            assert "derivative does not support" in asts[f"{name}-{form}-derivative"].error
        target_leaves |= target
        replacements |= recipe
        print(f"{name}: {', '.join(sorted(recipe))}")

    assert target_leaves.isdisjoint(replacements)
    data = json.loads((HERE / "outputs" / "ledger.json").read_text())
    for name in ("baseline", "proposal"):
        before = set(data[f"{name}_leaves"])
        after = before - target_leaves | replacements
        print(f"{name}: {len(before)} -> {len(after)} leaves; added {sorted(after - before)}")


if __name__ == "__main__":
    main()
