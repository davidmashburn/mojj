"""Audit exact CLI / compiled expansion and the nine distinct leaf meanings."""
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
    compiled = dict(re.findall(
        r'^comptime (\w+) = "([^"]+)"$',
        STEM.with_suffix(".mojo").read_text(), re.M,
    ))
    assert compiled["COPY_ITEMS"] == aliases["copyItems"], "CLI / compiled drift"
    assert compiled["NORMAL_COUNTS"] == aliases["normalCounts"]
    assert compiled["COPY_ITEMS"] == compiled["COPY_INDICES"] + " gather right"
    leaves = set(re.findall(r"[A-Za-z_]+", compiled["COPY_ITEMS"])) - {
        "of", "left", "right",
    }
    assert leaves == {
        "tally", "reshape", "plus", "insert", "prefix", "iota",
        "less_equal", "table", "gather",
    }
    assert not re.search(r"\d", compiled["COPY_ITEMS"])
    # Inspect valences in the authored body: tally is monadic, never copy.
    assert aliases["normalCounts"] == "(tally of right) reshape left"
    print("Exact CLI / compiled alias parity; 9 billed meanings; no candidate literals")


if __name__ == "__main__":
    main()
