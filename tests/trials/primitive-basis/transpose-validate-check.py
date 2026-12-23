"""Compare the parser bill for the packed transpose and its storage guard."""

import argparse
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE / "phrase-ledger"))
from ledger import Leaves, Valence, decode_probe, discover, run_probe, staged_leaves, trial_steps


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--requests", action="store_true", help="emit probe input TSV")
    mode.add_argument("--ast", type=Path, help="reuse actual parser probe output TSV")
    options = parser.parse_args()

    arguments = ["source"]
    guard = "(numpy.take bind (shape 0)) right shape"
    cases = [
        {"id": filename, "arguments": arguments, "steps": trial_steps(
            {"file": filename + ".mojj", "block": 0}, arguments,
        )}
        for filename in ("transpose-basis-packed", "transpose-validate")
    ]
    original, checked = cases
    real_guard = "shape of numpy.real"
    real = {"id": "real_shape", "arguments": arguments, "steps": trial_steps(
        {"file": "transpose-validate.mojj", "block": 2}, arguments,
    )}
    cases.append(real)
    assert real["steps"][0] == ["sourceShape", f"({real_guard}) source"]
    assert original["steps"][1:] == real["steps"][1:]
    for block in (3, 4):
        assert trial_steps({"file": "transpose-validate.mojj", "block": block}, arguments) == real["steps"]
    assert original["steps"][0] == ["sourceShape", "shape source"]
    assert checked["steps"][0] == ["sourceShape", f"({guard}) source"]
    assert original["steps"][1:] == checked["steps"][1:]
    second_fixture = trial_steps({"file": "transpose-validate.mojj", "block": 1}, arguments)
    assert second_fixture == checked["steps"]
    requests = {
        f"recipe:{item['id']}:{name}": ("parse", phrase)
        for item in cases for name, phrase in item["steps"]
    }
    requests["guard"] = ("parse", guard)
    requests["real_guard"] = ("parse", real_guard)
    if options.requests:
        for key, (kind, phrase) in requests.items():
            print(key, kind, phrase, sep="\t")
        return

    asts = decode_probe(options.ast.read_text()) if options.ast else run_probe(requests)[0]
    assert set(asts) == set(requests)
    kinds, scientific, _, _ = discover()
    billing = Leaves(kinds, scientific)
    before = staged_leaves(original, asts, billing)
    after = staged_leaves(checked, asts, billing)
    local = billing.expression(asts["guard"], valence=Valence.MONAD)
    identity = billing.expression(asts["real_guard"], valence=Valence.MONAD)
    copied = staged_leaves(real, asts, billing)
    assert len(before) == 16 and len(after) == 17
    assert after - before == {"NUMPY_TAKE/D"} and before <= after
    assert local == {"NUMPY_TAKE/D", "SHAPE_RESHAPE/M", "literal/Bool/scalar/0"}
    assert identity == {"numpy_real/M", "SHAPE_RESHAPE/M"}
    assert copied == before | {"numpy_real/M"} and len(copied) == 17
    print("Packed", len(before), "guarded", len(after), "added NUMPY_TAKE/D")
    print("Guard", ", ".join(sorted(local)))
    print("Copying guard", len(copied), "added numpy_real/M")
    print(*sorted(after), sep="\n")


if __name__ == "__main__":
    main()
