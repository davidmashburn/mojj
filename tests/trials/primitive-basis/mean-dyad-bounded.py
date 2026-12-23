"""Audit actual parser leaves, then replay the staged mean denominator at copy's ranks."""

from argparse import ArgumentParser
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path[:0] = [str(ROOT / "bin"), str(HERE / "phrase-ledger")]

from ledger import Leaves, discover, run_probe
from mojj_prompt import expand_verbs


def assignments(block):
    return [line.split(" is ", 1) for line in block.splitlines()]


def steps(filename, body_index):
    blocks = (HERE / filename).read_text().strip().split("\n\n")
    aliases = {}
    for name, phrase in assignments(blocks[0]):
        aliases[name] = expand_verbs(phrase, aliases)
    return [(name, expand_verbs(phrase, aliases))
            for name, phrase in assignments(blocks[body_index])]


def audit(bounded, filename, size):
    trial = (HERE / filename).read_text().strip().split("\n\n")
    requests = dict(bounded)
    requests.update(assignments(trial[2]))
    requests.update(
        quotient=trial[4].splitlines()[0],
        native="mean",
        rank_adapter="right rank _ 1 _",
    )
    asts, _, _ = run_probe({name: ("parse", phrase) for name, phrase in requests.items()})
    kinds, scientific, _, _ = discover()
    leaves = Leaves(kinds, scientific)
    env = {"controls": set(), "source": set()}
    for name in [*(name for name, _ in bounded), "numerator", "quotient"]:
        env[name] = leaves.expression(asts[name], environment=env)
    native = leaves.expression(asts["native"], "D")
    rank = leaves.expression(asts["rank_adapter"], "D")
    assert native == {"modifier/INSERT/D", "PLUS/D", "DIVIDE/D", "TALLY/D"}
    assert len(env["denominator"]) == size, sorted(env["denominator"])
    assert env["quotient"] - env["denominator"] == {"modifier/INSERT/D", "DIVIDE/D"}
    assert rank == {
        "modifier/RANK/D",
        "literal/Float64/vector[3]/0x7ff0000000000000,0x3ff0000000000000,0x7ff0000000000000",
    }
    assert not any(leaf.startswith("TALLY/") for leaf in env["quotient"] | rank)
    print("Native mean/D:", ", ".join(sorted(native)))
    print("Staged mean/D:", len(env["quotient"]), ", ".join(sorted(env["quotient"])))
    print("Rank adapter:", ", ".join(sorted(rank)))


def generate(name, body):
    lines = [
        f"def {name}(controls: Noun, source: Noun) raises -> Noun:",
        "    var env = Session()",
        '    env.assign("controls", controls.copy())',
        '    env.assign("source", source.copy())',
    ]
    for variable, phrase in body[:-1]:
        lines.append(f"    env.assign({json.dumps(variable)}, evaluate[{json.dumps(phrase)}](env))")
    lines.append(f"    return evaluate[{json.dumps(body[-1][1])}](env)")
    return "\n".join(lines)


def replay(bounded):
    legacy = steps("copy-checked.mojj", 2)
    with TemporaryDirectory(prefix="mojj-mean-dyad-") as scratch:
        module = Path(scratch) / "mean_dyad_recipe.mojo"
        module.write_text("\n\n".join([
            "from mojj import Noun\nfrom mojj._session import Session, evaluate",
            generate("bounded_denominator", bounded),
            generate("legacy_denominator", legacy),
        ]) + "\n")
        subprocess.run(
            ["mojo", "run", "--fp-mode", "contract=off", "-I", "src", "-I", scratch,
             str(HERE / "mean-dyad-bounded.mojo")],
            cwd=ROOT, check=True,
        )


if __name__ == "__main__":
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--split", action="store_true", help="Exercise the split conversion and direct copy")
    parser.add_argument("--audit", action="store_true", help="Check parser leaf costs only")
    args = parser.parse_args()
    filename = "mean-dyad-split.mojj" if args.split else "mean-dyad-bounded.mojj"
    bounded = steps(filename, 3)
    audit(bounded, filename, 27 if args.split else 23)
    if not args.audit:
        replay(bounded)
