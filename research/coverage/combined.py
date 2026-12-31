"""Compare both viewer modes on the reviewed definitions and trial controls."""
from collections import Counter
from pathlib import Path
import sys
import tempfile

import show
from rank import trial as rank
from spans import trial as spans

COMBINED = "modifier offset f is (_0.0 f identity) rank 0\nplus offset"


def check(work, mojj):
    examples = {name: body for example in show.EXAMPLES
                for name, (_, body) in show.definitions(work, mojj, example).items()}
    assert len(examples) == 31
    phrases = {**examples, **spans.CONTROLS, **{s: s for s in rank.CONTROLS}, "combined": COMBINED}
    assert len(phrases) == 49
    assert not show.valid_input(COMBINED) and show.valid_input(COMBINED, combined=True)
    for invalid in (" ", "x\ny", COMBINED + "\nextra", "x" * 513, "π", "x\ty"):
        assert not show.valid_input(invalid, combined=True)

    def read(combined):
        folder = work / ("combined" if combined else "baseline")
        folder.mkdir()
        probe, kinds = show.prepare(folder, mojj, combined=combined)
        return [tree for batch in show.trial.batches(phrases.values())
                for tree in probe.read(folder / "probe", kinds, ["wire:" + s for s in batch])]

    before, after = read(False), read(True)
    assert len(after) == len(before) == len(phrases)
    original, final = {}, {}
    for name, old, new in zip(phrases, before, after):
        # Independent probe imports create distinct Node classes. Compare their fields.
        assert (old.root, old.error) == (new.root, new.error), name
        assert old.nodes.keys() == new.nodes.keys()
        assert all(vars(old.nodes[i]) == vars(new.nodes[i]) for i in old.nodes), name
        assert old.tokens.items() <= new.tokens.items()
        original[name] = show.diagram(old)
        assert original[name] == (("error", old.error) if old.error else show.trial.named(old, insert=True))
        final[name] = show.diagram(new, combined=True)
        if original[name][0] != "declined":
            assert final[name] == original[name], name
        if name in rank.CONTROLS:
            assert final[name][1] == rank.ranked(old)
        if name in spans.CONTROLS or name in examples and name not in {"affine", "dense"}:
            assert final[name] == show.diagram(spans.constants(new)), name
    for data in (original, final):
        print(Counter(data[name][0] for name in examples))
    changed = {name for name in examples if original[name] != final[name]}
    print("recovered", sorted(changed))
    print("declined", [n for n in examples if final[n][0] == "declined"])
    assert changed == set("scale direction step move adam steps journey area affine dense".split())
    assert final["constantRows"] == ("declined", "INSERT")
    assert final["combined"] == ("ranked", "rank{0}[M=0](X){y7 → «plus»({_0.0}, «identity»(y7))}")
    assert final["computed"] == ("declined", "CONSTANT") and final["bad"][0] == "error"
    print(*final["combined"])


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable Python assertions")
    with tempfile.TemporaryDirectory() as folder:
        check(Path(folder), Path(sys.argv[1]).resolve())
