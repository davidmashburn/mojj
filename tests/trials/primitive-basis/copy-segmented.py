"""Bill the authored stages and emit their typed Session replay."""

import argparse
import json
from pathlib import Path
import runpy
import sys


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path[:0] = [str(ROOT / "bin"), str(HERE / "phrase-ledger")]

from ledger import Leaves, discover, run_probe
from mojj_prompt import expand_verbs


WIDE_WIDTH = 2**59
WIDE_BANDS = 16


def assignments(block):
    return [tuple(line.split(" is ", 1)) for line in block.splitlines()]


def staged_recipe():
    declarations, _, setup, *bands, finish, _ = (
        (HERE / "copy-segmented.mojj").read_text().strip().split("\n\n")
    )
    aliases = {}
    for name, phrase in assignments(declarations):
        aliases[name] = expand_verbs(phrase, aliases)

    def expand(block):
        return [(name, expand_verbs(phrase, aliases)) for name, phrase in assignments(block)]

    assert bands and len(set(bands)) == 1, "each output band must use the same stages"
    return expand(setup), expand(bands[0]), len(bands), expand(finish)


def source_stages(setup, band, finish):
    setup = [(name, phrase) for name, phrase in setup if name not in {"ends", "demand", "offset"}]
    setup.extend([("rowOffset", "0"), ("vectorControls", "complement scalarControl")])
    begin = assignments("""rowWidth is bandWidth min (scanLength minus rowOffset)
rows is rowOffset plus iota rowWidth
countIndices is rows times vectorControls
localCounts is countIndices gather counts
ends is numpy.cumsum localCounts
demand is plus insert localCounts
offset is 0""")
    local_band = [(name, "(rowOffset plus (ends numpy.searchsorted sites)) gather source"
                   if name == "block" else phrase) for name, phrase in band]
    end = assignments("""coverage is (offset unequal demand) gather 0
rowOffset is (rowOffset plus rowWidth) plus coverage""")
    finish = [(name, "(rowOffset unequal scanLength) gather 0" if name == "coverage" else phrase)
              for name, phrase in finish]
    return setup, begin, local_band, end, finish


def scaled_width(setup):
    return [(name, str(WIDE_WIDTH) if name == "bandWidth" else phrase) for name, phrase in setup]


def render_both(setup, band, bands, finish, wide=False):
    setup, begin, band, end, finish = source_stages(setup, band, finish)
    if wide:
        setup, bands = scaled_width(setup), WIDE_BANDS
    display = (HERE / "copy-segmented.mojj").read_text().strip().split("\n\n")
    print(display[1], end="\n\n")
    for name, phrase in setup + (begin + band * bands + end) * bands + finish:
        print(f"{name} is {phrase}")
    print("\n" + display[-1])


def emit(setup, band, bands, finish):
    def emit_assignments(stages, indent="    "):
        for name, phrase in stages:
            sentence = f"evaluate[{json.dumps(phrase)}](env)"
            print(indent + (f"return {sentence}" if name == "result"
                            else f"env.assign({json.dumps(name)}, {sentence})"))

    print('''from mojj import Noun
from mojj._session import Session, evaluate


def append_band(mut env: Session) raises:''')
    emit_assignments(band)
    both_setup, begin, local_band, end, both_finish = source_stages(setup, band, finish)
    print("\n\ndef append_local_band(mut env: Session) raises:")
    emit_assignments(local_band)

    for name, initial in [("replay_copy_cell", setup), ("replay_both_cell", both_setup)]:
        print(f'''

def {name}(controls: Noun, source: Noun, wide: Bool = False) raises -> Noun:
    var env = Session()
    env.assign("controls", controls.copy())
    env.assign("source", source.copy())''')
        emit_assignments(initial)
        print(f'''    var bands = {bands}
    if wide:
        env.assign("bandWidth", evaluate["{WIDE_WIDTH}"](env))
        bands = {WIDE_BANDS}
    for _ in range(bands):''')
        if name == "replay_copy_cell":
            print("        append_band(env)")
            emit_assignments(finish)
        else:
            emit_assignments(begin, "        ")
            print("        for _ in range(bands):\n            append_local_band(env)")
            emit_assignments(end, "        ")
            emit_assignments(both_finish)


def audit(setup, band, bands, finish):
    checked = (HERE / "copy-checked.mojj").read_text()
    literal = runpy.run_path(str(HERE / "copy-literal.py"))
    both, begin, local_band, end, both_finish = source_stages(setup, band, finish)
    examples = {
        "checked": literal["stages"](checked, "copy-checked"),
        "constructed": literal["stages"](literal["transformed"](checked), "copy-checked"),
        "segmented": setup + band * bands + finish,
        "scaled": scaled_width(setup) + band * WIDE_BANDS + finish,
        "both": both + (begin + local_band * bands + end) * bands + both_finish,
        "both-scaled": (scaled_width(both) + (begin + local_band * WIDE_BANDS + end) * WIDE_BANDS
                        + both_finish),
    }
    phrases = sorted({phrase for steps in examples.values() for _, phrase in steps})
    probe_keys = {phrase: str(index) for index, phrase in enumerate(phrases)}
    asts, _, _ = run_probe({key: ("parse", phrase) for phrase, key in probe_keys.items()})
    kinds, scientific, _, _ = discover()
    leaves = Leaves(kinds, scientific)
    bills = {}
    for example, steps in examples.items():
        env = {"controls": set(), "source": set()}
        for name, phrase in steps:
            env[name] = leaves.expression(asts[probe_keys[phrase]], environment=env)
        bills[example] = env["result"]
    assert {name: len(bill) for name, bill in bills.items()} == {
        "checked": 25, "constructed": 24, "segmented": 26, "scaled": 26,
        "both": 26, "both-scaled": 26,
    }, bills
    for example, width in [("segmented", 3), ("scaled", WIDE_WIDTH), ("both", 3), ("both-scaled", WIDE_WIDTH)]:
        additions = {"MINUS/D", f"literal/Int64/scalar/{width}"}
        assert bills[example] == bills["constructed"] | additions, bills[example]
        assert not {"TALLY/M", "TALLY/D"} & bills[example]
        print(example, len(bills[example]), "additions", *sorted(additions))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("audit", "emit", "render-both", "render-both-wide"))
    args = parser.parse_args()
    if args.mode in {"render-both", "render-both-wide"}:
        render_both(*staged_recipe(), wide=args.mode.endswith("-wide"))
    else:
        (audit if args.mode == "audit" else emit)(*staged_recipe())


if __name__ == "__main__":
    main()
