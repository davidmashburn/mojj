"""Audit the authored aliases against the compiled trial and count their leaves.

The .mojj fixture is run separately through the actual CLI. The .mojo replay
always invokes one compiled Expr with just the caller's count and source.
"""
import re
import sys
from pathlib import Path


STEM = Path(__file__).resolve().with_suffix("")
sys.path.insert(0, str(STEM.parents[3] / "bin"))
from mojj_prompt import expand_verbs


def main() -> None:
    aliases = {}
    for line in STEM.with_suffix(".mojj").read_text().splitlines():
        if not line:
            break
        name, body = line.split(" is ", 1)
        aliases[name] = expand_verbs(body, aliases)
    constants = dict(re.findall(
        r'^comptime (\w+) = "([^"\n]+)"$',
        STEM.with_suffix(".mojo").read_text(), re.M,
    ))
    for constant, alias in [("SIGNS", "signs"), ("INDEX_GRID", "indexGrid"),
                            ("ROT90_COUNT", "rot90Count")]:
        assert constants[constant] == aliases[alias], (constant, alias)
    phrase = aliases["rot90Count"]
    words = set(re.findall(r"[A-Za-z][A-Za-z_]*", phrase))
    meanings = words - {"bind", "of", "left", "right"}
    assert meanings == {"gather", "rotate", "transpose", "iota", "times", "shape", "ravel"}
    literals = set(re.findall(r"(?<![\w])_?\d+(?![\w])", phrase))
    assert literals == {"2", "1", "_1"}
    print("Exact CLI / compiled parity: signs, indexGrid, rot90Count")
    print("10 billed leaves: 7 meanings + Int64 literals 2, 1, _1; no billed modifiers")
    print("Expanded body:", phrase)


if __name__ == "__main__":
    main()
