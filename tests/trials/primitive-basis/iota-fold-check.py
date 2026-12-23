"""Bill the signed grid stages and require the typed replay to use them verbatim."""

from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE / "phrase-ledger"))
from ledger import (
    Leaves, Valence, discover, run_probe, staged_leaves, trial_source,
    trial_steps, verify_typed_replay,
)


def main():
    if not __debug__:
        raise RuntimeError("the trial requires assertions")
    filename = "iota-fold.mojj"
    _, blocks, _ = trial_source(filename)
    assert len(blocks) == 4
    arguments = ["source"]
    steps = trial_steps({"file": filename, "block": 0}, arguments)
    for i, block in enumerate(blocks):
        assert block.strip().endswith("derived\niota source")
        assert trial_steps({"file": filename, "block": i}, arguments) == steps
    recipe = {
        "id": "grid", "arguments": arguments, "steps": steps,
        "typed_replay": {"entry": "def monad(source: Noun) raises -> Noun:"},
    }
    typed = (HERE / "iota-fold.mojo").read_text()
    verify_typed_replay(recipe, typed)
    assert "comptime Grid = Rank[GridCell, VECTOR_RANK]" in typed
    requests = {f"recipe:grid:{name}": ("parse", phrase) for name, phrase in steps}
    requests["adapter"] = ("parse", "right rank 1")
    asts = run_probe(requests)[0]
    kinds, scientific, _, _ = discover()
    billing = Leaves(kinds, scientific)
    body = staged_leaves(recipe, asts, billing)
    adapter = billing.expression(asts["adapter"], Valence.MONAD)
    expected = {
        "FLOOR_MIN/D", "GREATER_EQUAL/M", "LESS/D", "MAGNITUDE_RESIDUE/M",
        "MINUS/D", "NUMPY_CUMSUM/M", "PLUS/D", "RAVEL_APPEND/D",
        "RAVEL_APPEND/M", "SHAPE_RESHAPE/D", "SHAPE_RESHAPE/M", "TIMES/D",
        "literal/Bool/scalar/0", "literal/Bool/scalar/1", "literal/Int64/scalar/-1",
        "modifier/INSERT/D", "modifier/INSERT/M",
    }
    assert body == expected, body ^ expected
    assert adapter == {"literal/Bool/scalar/1", "modifier/RANK/M"}
    assert len(body) == 17 and len(body | adapter) == 18
    print(len(blocks), "fixtures,", len(body), "cell leaves,", len(body | adapter), "with rank")
    print("Cell:", ", ".join(sorted(body)))
    print("Adapter:", ", ".join(sorted(adapter)))


if __name__ == "__main__":
    main()
