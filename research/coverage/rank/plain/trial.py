"""Try a short, reversible display for monadic rank zero directly on X."""
from pathlib import Path
import re
import runpy
import subprocess
import sys
import tempfile

replay = runpy.run_path(str(Path(__file__).resolve().parents[1] / "replay.py"))
decode, render = replay["decode"], replay["render"]
import show  # replay loads the coverage directory on sys.path

HEADER = "each atom t in X → "
SCOPE = re.compile(r"rank\{0\}\[M=0\]\(X\)\{(y\d+) → ([^{}]+)\}")
NAME = r"right|square|laminate|double"


def plain(trace):
    """Only shorten complete traces. Brackets delimit an embedded scope."""
    def scope(match):
        body = re.sub(r"\b" + match[1] + r"\b", "t", match[2])
        return "[" + HEADER + body + "]"

    text, count = SCOPE.subn(scope, trace)
    text = re.sub(rf"«({NAME})»", r"\1", text)
    if not count or re.search(r"[{}«»]|\b[xy]\d+\b", text):
        return None
    return text[1:-1] if SCOPE.fullmatch(trace) else text


def recover(text):
    """Only the displayed text is available. Delegate scope checks to replay."""
    if text.startswith(HEADER):
        text = "[" + text + "]"
    text = re.sub(rf"\b({NAME})(?=\()", r"«\1»", text)
    text = re.sub(r"\[" + HEADER + r"([^\[\]]+)\]", r"rank{0}[M=0](X){y1 → \1}", text)
    return decode(re.sub(r"\bt\b", "y1", text))


CASES = {
    "(square laminate right) rank 0": "each atom t in X → laminate(square(t), right(t))",
    "(right laminate square) rank 0": "each atom t in X → laminate(right(t), square(t))",
    "right laminate square rank 0": "laminate(right(X), [each atom t in X → square(t)])",
    "(right rank 0) laminate (square rank 0)":
        "laminate([each atom t in X → right(t)], [each atom t in X → square(t)])",
}
KEEP_TRACE = [
    "(right rank 0) rank 0", "right rank 1", "right rank _1",
    "right (laminate rank 0) square", "right rank 0 0 0", "(square rank 0) of double",
    "reverse rank 0",
]


def compare_results(probe, work, mojj, verbs):
    code = """import mojj as jj
from std.testing import assert_equal

def main() raises:
    var x = jj.jj([2.0, 3.0, 5.0])
"""
    for i, (source, verb) in enumerate(zip(CASES, verbs, strict=True)):
        code += f'''    var original{i} = jj.Expr["{source}"].monad(x)
    var decoded{i} = jj.Expr["{verb}"].monad(x)
    assert_equal(decoded{i}.dims(), original{i}.dims())
    assert_equal(decoded{i}.as_floats(), original{i}.as_floats())
    print("{source}", decoded{i}.dims(), decoded{i}.as_floats())
'''
    (work / "values.mojo").write_text(code)
    probe.compile_probe(work, mojj, "values.mojo")
    subprocess.run([work / "probe"], check=True)


def main(work, mojj):
    probe, kinds = show.prepare(work, mojj)

    def traces(sources):
        trees = probe.read(work / "probe", kinds, ["wire:" + s for s in sources])
        for tree in trees:
            assert not tree.error, tree.source
            trace = render(tree)
            assert trace, tree.source
            yield trace

    verbs = []
    for (source, expected), trace in zip(CASES.items(), traces(CASES), strict=True):
        view = plain(trace)
        assert view == expected, (source, trace, view)
        verb = recover(view)
        assert verb == decode(trace)
        verbs.append(verb)
        print(source, trace, view, verb, sep="\n  ")
    assert len(set(verbs)) == len(CASES)
    for view, trace in zip(CASES.values(), traces(verbs), strict=True):
        assert plain(trace) == view
    for source, trace in zip(KEEP_TRACE, traces(KEEP_TRACE), strict=True):
        assert plain(trace) is None, source
        print("keep trace", source, trace)
    for bad in ("each atom t in X → square(X)", "laminate(right(t), [each atom t in X → square(t)])"):
        try:
            recover(bad)
        except (AssertionError, StopIteration):
            continue
        raise AssertionError(bad)
    compare_results(probe, work, mojj, verbs)


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable Python assertions")
    with tempfile.TemporaryDirectory() as folder:
        main(Path(folder), Path(sys.argv[1]).resolve())
