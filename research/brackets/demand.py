"""Count direct numeric reshapes and literal Expr arguments. No compiler needed."""
import argparse
from collections import Counter
from dataclasses import dataclass
import io
import json
import math
from pathlib import Path
import re
import subprocess
import tarfile

from check import REV, lower

# A complete numeric RHS matters. In "2 2 reshape 0 1 equal 1", equal
# produces the RHS. Matching the initial 0 1 would misclassify the site.
NUMBER = r"(?:_?\d+(?:\.\d+)?(?:e_?\d+)?|__?)"
SITE = re.compile(
    rf"(?<![^ (])([0-9]+(?: +[0-9]+)*) +reshape +"
    rf"({NUMBER}(?: +{NUMBER})*)(?= *\)| *$)"
)
QUOTED = re.compile(
    r'\b(Expr|check_owned_identity)\[\s*"((?:[^"\\\n]|\\.)*)"(?=\s*[,\]])'
)


@dataclass(frozen=True)
class Site:
    path: str
    line: int
    shape: tuple
    data: tuple

    def category(self):
        size = math.prod(self.shape)
        if not size:
            return "empty"
        if size == len(self.data):
            return "exact"
        if size < len(self.data):
            return "truncate"
        return "fill" if len(self.data) == 1 else "cycle"

    def introduced(self):
        """Try the sibling check.py adapter on an exact matrix."""
        if not all(re.fullmatch(r"_?\d+", n) for n in self.data):
            return None
        values = [int(n.replace("_", "-")) for n in self.data]
        width = self.shape[1]
        rows = [values[i:i + width] for i in range(0, len(values), width)]
        text = ";" + json.dumps(rows, separators=(",", ":"))
        try:
            sentence = lower(text)
        except ValueError:
            return None
        assert sentence.split() == [*map(str, self.shape), "reshape", *self.data]
        return text


def report(label, sites):
    print(label, len(sites), "sites,", len({s.path for s in sites}), "files,",
          len({(s.shape, s.data) for s in sites}), "distinct shape/data pairs")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path)
    parser.add_argument("--list", action="store_true", help="include every direct site")
    args = parser.parse_args()
    data = subprocess.check_output(
        ["git", "archive", REV, "*.mojj", "*.mojo"], cwd=args.mojj
    )
    files = Counter()
    tokens = Counter()
    sites = []
    calls = Counter()
    exposure = []
    with tarfile.open(fileobj=io.BytesIO(data)) as archive:
        for entry in archive:
            if not entry.isfile():
                continue
            path = entry.name
            text = archive.extractfile(entry).read().decode()
            if path.endswith(".mojj"):
                files[path.split("/")[0]] += 1
                tokens.update(re.findall(r"\breshape\b|\$", text))
                for line, source in enumerate(text.splitlines(), 1):
                    for m in SITE.finditer(source):
                        sites.append(Site(path, line, tuple(map(int, m[1].split())),
                                          tuple(m[2].split())))
            elif path.endswith(".mojo"):
                files["mojo"] += 1
                for m in QUOTED.finditer(text):
                    calls[m[1]] += 1
                    if "[" in m[2] or "]" in m[2]:
                        exposure.append((m[1], path, text.count("\n", 0, m.start()) + 1, m[2]))

    print(REV, files, tokens)
    report("Direct", sites)
    for category in ("empty", "fill", "cycle", "truncate", "exact"):
        group = [s for s in sites if s.category() == category]
        print(category, len(group), "by rank", sorted(Counter(len(s.shape) for s in group).items()))
    assert len(sites) == 630 and tokens == {"reshape": 1059}
    assert len({(s.path, s.line) for s in sites}) == len(sites)
    assert all(s.shape == (1,) for s in sites if s.category() == "exact" and len(s.shape) == 1)
    exact = [s for s in sites if s.category() == "exact" and len(s.shape) > 1]
    report("Exact rank 2+", exact)
    print("Primitive basis", sum(s.path.startswith("tests/trials/primitive-basis/") for s in exact))
    print("Hot spots", Counter(s.path for s in exact).most_common(5))
    for root in ("examples/", "tests/"):
        group = [s for s in exact if s.path.startswith(root)]
        report(root + " exact rank 2+", group)
        matrices = [s for s in group if len(s.shape) == 2]
        report("  matrices", matrices)
        report("  both dimensions > 1", [s for s in matrices if min(s.shape) > 1])
        report("  adapter round trips", [s for s in matrices if s.introduced()])
        if root == "examples/":
            for s in matrices:
                print(f"  {s.path}:{s.line}", s.shape, s.introduced() or "outside adapter")
    try:
        lower(";[[0,1,0],[1,1],[0,1,0]]")
    except ValueError as error:
        print("Missing center cell", error)
    else:
        raise AssertionError("accepted a ragged footprint")
    print("Missing last row", lower(";[[0,1,0],[1,0,1]]"))
    print("Quoted first arguments", calls)
    assert not any(re.search(r"\[\s*(?:[0-9_\[\]-])", x) for _, _, _, x in exposure)
    for key in calls:
        hits = [(p, line, phrase) for name, p, line, phrase in exposure if name == key]
        print(key, len(hits), "hits,", len({p for p, _, _ in hits}), "files,",
              len({phrase for _, _, phrase in hits}), "distinct strings")
        for p, line, phrase in hits:
            print(f"  {p}:{line}", phrase)
    if args.list:
        for s in sites:
            print(f"{s.path}:{s.line}", s.category(), s.shape, *s.data)


if __name__ == "__main__":
    main()
