"""Check fixed, byte-for-byte inline replacements of the word mean.

Use the same scanner census as ledger.py. Generate typed Mojo calls only
for the requested valences. No changes to the parser or stored ledger.
"""
from __future__ import annotations

from collections import Counter
from itertools import product
import json
from pathlib import Path
import subprocess
import tempfile

import ledger


def candidates():
    kinds, scientific, ordinary, symbols = ledger.discover()
    saved = ledger.decode_probe((ledger.HERE / "outputs/parser-output.tsv").read_text())
    leaves = ledger.Leaves(kinds, scientific)
    verbs, modifiers, sugar, _, _ = ledger.census(saved, kinds, scientific, ordinary, symbols, leaves)
    words = set(sugar).union(*verbs.values())
    glyphs = {word for word in words if len(word) == 1}
    postfix = {s for aliases in modifiers.values() for s in aliases if len(s) == 1
               and saved["lex:" + s].tokens[0][0] == 3}
    # A two-byte grouped body can hold a hook or one postfix application.
    # A grouped single token has the same behavior as its bare spelling.
    groups = {"(" + left + right + ")" for left, right in product(glyphs, glyphs | postfix)}
    menu = sorted(groups | {word for word in words if len(word) <= len("mean")})
    prefix = "plus of "
    room = 512 - len(prefix + "mean")
    requests = {"short": ("parse", prefix + " " * room + "mean"),
                "long": ("parse", prefix + " " * (room + 1) + "mean"),
                "constant": ("parse", prefix + "4.:"),
                "ungrouped": ("parse", prefix + "+/"),
                "train": ("parse", prefix + "+-"),
                "bond": ("parse", prefix + "+&2")}
    for i, word in enumerate(menu):
        requests[str(i)] = ("parse", word)
        requests["context" + str(i)] = ("parse", prefix + word)
    asts, _, _ = ledger.run_probe(requests)
    assert not asts["short"].error and "512 ASCII bytes" in asts["long"].error
    constant = asts["constant"]
    assert not constant.error and kinds[constant.nodes[constant.root][0]] == "COMPOSE"
    assert kinds[constant.nodes[constant.nodes[constant.root][2]][0]] == "CONSTANT"
    for key in ("ungrouped", "train", "bond"):
        tree = asts[key]
        assert tree.error or kinds[tree.nodes[tree.root][0]] != "COMPOSE", key
    result = {}
    for i, word in enumerate(menu):
        tree = asts[str(i)]
        outer = asts["context" + str(i)]
        assert not tree.error and tree.part == 1, (word, tree.error)
        assert not outer.error and kinds[outer.nodes[outer.root][0]] == "COMPOSE", word
        arms = []
        for arm in ledger.Valence:
            try:
                leaves.expression(tree, arm)
            except ValueError as exc:
                if not str(exc).startswith(("Unsupported valence ", "Dot monad", "Noun-bound dyad")):
                    raise
            else:
                arms.append(arm)
        result[word] = arms
    return result


def main():
    if not __debug__:
        raise SystemExit("Run without -O so the parser checks execute")
    menu = candidates()
    assert menu["mean"] == list(ledger.Valence)
    counts = Counter(arm.value for arms in menu.values() for arm in arms)
    assert len(menu) == 342 and counts == {"M": 254, "D": 264}, counts
    print(len(menu), "nonconstant spellings including mean,", dict(counts), flush=True)
    source = (ledger.HERE / "mean_inline.mojo.in").read_text()
    for phrase, arms in menu.items():
        for arm in arms:
            source += f"    check_{arm.value}[{json.dumps(phrase)}](x, y, expected_{arm.value})\n"
    with tempfile.TemporaryDirectory() as directory:
        trial = Path(directory) / "mean_inline.mojo"
        trial.write_text(source)
        subprocess.run(["pixi", "run", "--locked", "mojo", "run", "--fp-mode", "contract=off",
                        "-I", "src", str(trial)], cwd=ledger.ROOT, check=True)
    print("Only mean survived in each arm. Scalar constant controls passed.")


if __name__ == "__main__":
    main()
