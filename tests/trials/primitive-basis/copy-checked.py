"""Replay the exact Mojj recipe against native copy; optionally count its leaves."""
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT / "bin"))
from mojj_prompt import expand_verbs


def recipe():
    declarations, _, steps, _ = (HERE / "copy-checked.mojj").read_text().strip().split("\n\n")
    aliases = {}
    for line in declarations.splitlines():
        name, source = line.split(" is ", 1)
        aliases[name] = expand_verbs(source, aliases)
    for line in steps.strip().splitlines():
        name, source = line.split(" is ", 1)
        yield name, expand_verbs(source, aliases)


def audit(steps):
    sys.path.insert(0, str(HERE / "phrase-ledger"))
    from ledger import Leaves, discover, run_probe

    kinds, scientific, _, _ = discover()
    expressions, _, _ = run_probe({name: ("parse", source) for name, source in steps})
    leaves = Leaves(kinds, scientific)
    environment = {"controls": set(), "source": set()}
    for name, _ in steps:
        environment[name] = leaves.expression(expressions[name], environment=environment)
    billed = environment["result"]
    assert not billed.intersection({"TALLY/M", "TALLY/D"})
    print(f"{len(billed)} billed leaves")
    print(*sorted(billed), sep="\n")


def replay(steps):
    module = [
        "from mojj import Noun",
        "from mojj._session import Session, evaluate",
        "",
        "",
        "def replay_copy_cell(controls: Noun, source: Noun) raises -> Noun:",
        "    var env = Session()",
        '    env.assign("controls", controls.copy())',
        '    env.assign("source", source.copy())',
    ]
    for name, source in steps:
        evaluate = f"evaluate[{json.dumps(source)}](env)"
        if name == "result":
            module.append(f"    return {evaluate}")
        else:
            module.append(f"    env.assign({json.dumps(name)}, {evaluate})")
    with TemporaryDirectory(prefix="mojj-copy-checked-") as directory:
        (Path(directory) / "copy_checked_recipe.mojo").write_text("\n".join(module) + "\n")
        subprocess.run(
            ["mojo", "run", "--fp-mode", "contract=off", "-I", "src", "-I", directory,
             str(HERE / "copy-checked.mojo")],
            check=True,
            cwd=ROOT,
        )


if __name__ == "__main__":
    steps = list(recipe())
    if sys.argv[1:] == ["--audit"]:
        audit(steps)
    else:
        replay(steps)
