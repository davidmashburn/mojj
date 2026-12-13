"""Check exact typed-stage parity and bill the linear-storage transpose."""

import argparse
from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryDirectory

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE / "phrase-ledger"))
from ledger import Leaves, Valence, discover, run_probe, staged_leaves, trial_steps


def read_recipe(name, filename):
    recipe = {"id": name, "arguments": ["source", "axes"]}
    recipe["steps"] = trial_steps({"file": filename, "block": 0}, recipe["arguments"])
    return recipe


def offset_stages(recipe):
    steps = recipe["steps"]
    start = next(index for index, (name, _) in enumerate(steps) if name == "outShape")
    return steps[start:]


def replay_axis_boundary(typed, direct):
    first_line = "        var env = Session()" if direct else '        env.assign("outShape"'
    start = typed.index(first_line)
    end_line = '        return env.lookup("derived")'
    end = typed.index(end_line, start) + len(end_line)
    order = "retained_order(axes, source)" if direct else 'env.lookup("axisOrder")'
    boundary = (
        f"        var order = {order}\n"
        '        assert_true(order.is_int() and order.is_vector())\n'
        '        assert_equal(order.length(), source.rank)\n'
        '        return Transpose.dyad(order, source)'
    )
    body = typed[:start] + boundary + typed[end:]
    with TemporaryDirectory(prefix="mojj-transpose-axis-order-") as directory:
        source = Path(directory) / "axis_order_probe.mojo"
        source.write_text(body)
        subprocess.run(
            ["mojo", "run", "--no-optimization", "--fp-mode", "contract=off",
             "-j", "1", "-I", "src", str(source)],
            check=True,
            cwd=ROOT,
        )


def audit(recipe, baseline):
    adapter = "right rank _ 1 _"
    requests = {
        f"recipe:{item['id']}:{name}": ("parse", source)
        for item in (recipe, baseline)
        for name, source in item["steps"]
    }
    requests["adapter"] = ("parse", adapter)
    expressions, _, _ = run_probe(requests)
    kinds, scientific, _, _ = discover()
    billing = Leaves(kinds, scientific)
    cell = staged_leaves(recipe, expressions, billing)
    original = staged_leaves(baseline, expressions, billing)
    rank = billing.expression(expressions["adapter"], valence=Valence.DYAD)
    assert not any("TRANSPOSE" in leaf for leaf in cell)
    print("Exact typed replay of all", len(recipe["steps"]), "stages and unchanged offset suffix")
    print("Cell:", len(cell), "leaves; lifted:", len(cell | rank), "leaves")
    print("Added:", ", ".join(sorted(cell - original)))
    print("Removed:", ", ".join(sorted(original - cell)))
    print(*sorted(cell), sep="\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument(
        "--axis-only", action="store_true",
        help="test the exact axis stages with native transpose at the offset boundary",
    )
    mode.add_argument(
        "--retained-witness", action="store_true",
        help="invoke the retained axis stages directly, then use native transpose",
    )
    options = parser.parse_args()
    recipe = read_recipe("axis-order", "transpose-axis-order.mojj")
    baseline = read_recipe("offset-fold", "transpose-offset-fold.mojj")
    assert offset_stages(recipe) == offset_stages(baseline)

    typed = (HERE / "transpose-axis-order.mojo").read_text()
    replay = re.findall(r'env.assign\("(\w+)", evaluate\["([^"\n]+)"\]\(env\)\)', typed)
    assert replay == [tuple(step) for step in recipe["steps"]]
    if options.axis_only or options.retained_witness:
        replay_axis_boundary(typed, direct=options.retained_witness)
    else:
        audit(recipe, baseline)
