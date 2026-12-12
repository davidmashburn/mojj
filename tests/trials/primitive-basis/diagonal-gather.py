"""Check authored aliases, compiled phrase and the billed leaf set agree."""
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
    compiled = re.search(
        r'^comptime DIAGONAL = "([^"]+)"$',
        STEM.with_suffix(".mojo").read_text(), re.M,
    ).group(1)
    assert compiled == aliases["diagonalGather"], "CLI / compiled phrase drift"
    leaves = set(re.findall(r"[A-Za-z_]+", compiled)) - {"of"}
    assert leaves == {
        "iota", "minimum", "insert", "shape", "plus", "times", "tail",
        "gather", "ravel",
    }
    assert not re.search(r"\d", compiled)
    print("Exact CLI / compiled alias parity; 9 billed meanings; no candidate literals")


if __name__ == "__main__":
    main()
