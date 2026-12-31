"""What changes when the archived named-call probe exposes rank scopes?"""
from collections import Counter
from pathlib import Path
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import trial


# Only the disposable coverage probe changes. Test native results separately
# from displaying calls, without inferring any output shapes in the viewer.
NATIVE = '''        var x = jj.jj([2.0, 3.0, 4.0])
        var whole = jj.Expr["right laminate square"].monad(x)
        var scoped = jj.Expr["(right laminate square) rank 0"].monad(x)
        var pushed = jj.Expr["(right rank 0) laminate (square rank 0)"].monad(x)
        assert_equal(whole.dims(), List[Int]([2, 3]))
        assert_equal(whole.as_floats(), List[Float64]([2.0, 3.0, 4.0, 4.0, 9.0, 16.0]))
        assert_equal(scoped.dims(), List[Int]([3, 2]))
        assert_equal(scoped.as_floats(), List[Float64]([2.0, 4.0, 3.0, 9.0, 4.0, 16.0]))
        assert_equal(pushed.dims(), whole.dims())
        assert_equal(pushed.as_floats(), whole.as_floats())
        var paired = jj.Expr["right (append rank _1) square"].monad(x)
        assert_equal(paired.dims(), scoped.dims())
        assert_equal(paired.as_floats(), scoped.as_floats())
        print("whole / ranked fork / ranked arms", whole.dims(), scoped.dims(), pushed.dims())
        var two = parse("right rank 0 _1")
        var three = parse("right rank 2 0 _1")
        assert_equal(two.error, "")
        assert_equal(three.error, "")
        var b = two.nodes[two.root].b
        var c = three.nodes[three.root].b
        assert_equal(two.rank_value(b, 0), -1)
        assert_equal(three.rank_value(c, 0), 2)
        assert_equal(two.rank_value(b, 1), 0)
        assert_equal(three.rank_value(c, 1), 0)
        assert_equal(two.rank_value(b, 2), -1)
        assert_equal(three.rank_value(c, 2), -1)
'''


def ranked(tree):
    """Mirror trial.named(insert=True), adding one scoped call form."""
    src = tree.source.removeprefix("wire:").encode()
    budget = 256

    def token(i):
        return src[tree.nodes[i].pos:tree.tokens[i]].decode()

    def visit(i, *args):
        nonlocal budget
        budget -= 1
        if budget < 0:
            raise ValueError("limit")
        n = tree.nodes[i]
        actual = ", ".join(args)
        if n.kind == "RANK" and len(args) in (1, 2):
            literal = token(n.b)
            slots = literal.split()
            if len(slots) != tree.nodes[n.b].b or not 1 <= len(slots) <= 3:
                raise ValueError("rank literal")
            # _syntax.mojo rank_value selects the right slot for a pair's monad.
            m = slots[0] if len(slots) == 3 else slots[-1]
            left, right = slots[-2:] if len(slots) > 1 else (m, m)
            if len(args) == 1:
                cells, active = (f"y{i}",), f"M={m}"
            else:
                cells, active = (f"x{i}", f"y{i}"), f"L={left}, R={right}"
            body = visit(n.a, *cells)
            call = f"rank{{{literal}}}[{active}]({actual}){{{', '.join(cells)} → {body}}}"
        elif i in tree.tokens and not args and n.kind == "LITERAL":
            return "{" + token(i) + "}"
        elif i in tree.tokens and args and n.kind != "LITERAL":
            call = f"«{token(i)}»({actual})"
        elif n.kind == "INSERT" and len(args) == 1 and n.a in tree.tokens:
            call = f"«insert[{token(n.a)}]»({actual})"
        elif len(args) == 1 and n.kind == "FORK":
            return visit(n.b, visit(n.a, actual), visit(n.c, actual))
        elif len(args) == 1 and n.kind == "COMPOSE":
            return visit(n.a, visit(n.b, actual))
        elif len(args) == 1 and n.kind == "HOOK":
            return visit(n.a, actual, visit(n.b, actual))
        elif len(args) == 1 and n.kind == "REFLEX":
            return visit(n.a, actual, actual)
        elif len(args) == 1 and n.kind == "BIND_LEFT":
            return visit(n.b, visit(n.a), actual)
        elif len(args) == 1 and n.kind == "BIND_RIGHT":
            return visit(n.a, actual, visit(n.b))
        else:
            raise ValueError(n.kind)
        if len(call.encode()) > 4096:
            raise ValueError("limit")
        return call

    try:
        return visit(tree.root, "X")
    except (KeyError, ValueError):
        return None


CONTROLS = {
    "right laminate square": [],
    'reverse " 0  _1': ["0  _1}[M=_1]"],
    "(right laminate square) rank 0": ["0}[M=0]"],
    "(right rank 0) laminate (square rank 0)": ["0}[M=0]", "0}[M=0]"],
    "right rank 0 _1": ["0 _1}[M=_1]"],
    "right rank 2 0 _1": ["2 0 _1}[M=2]"],
    "right (append rank 0 _1) square": ["0 _1}[L=0, R=_1]"],
    "right (append rank 2 0 _1) square": ["2 0 _1}[L=0, R=_1]"],
    "right (append rank _1) square": ["_1}[L=_1, R=_1]"],
    "(right rank _) rank _1": ["_1}[M=_1]", "_}[M=_]"],
}


def run(work, mojj, moxi):
    trial.WITNESSES = NATIVE
    probe, kinds, prompt = trial.load(work, mojj, moxi)
    binary = work / "probe"
    subprocess.run([binary], check=True)

    def read(batch):
        return probe.read(binary, kinds, ["wire:" + source for source in batch])

    for source, tree in zip(CONTROLS, read(CONTROLS)):
        display = ranked(tree)
        assert display and display.count("rank{") == len(CONTROLS[source])
        for spec in CONTROLS[source]:
            assert "rank{" + spec in display
        if source == "(right laminate square) rank 0":
            y = f"y{tree.root}"
            assert display == ("rank{0}[M=0](X){" + y + " → "
                               + f"«laminate»(«right»({y}), «square»({y}))" + "}")
            del tree.tokens[tree.nodes[tree.root].b]
            assert ranked(tree) is None
        print(source, "=>", display)
    rows, _ = trial.census(work, prompt)
    sources = dict.fromkeys(row[3] for row in rows)
    assert len(sources) == 439
    counts, gains, stopped = Counter(), {}, []
    for batch in trial.batches(sources):
        for source, tree in zip(batch, read(batch)):
            label, before = trial.named(tree, insert=True)
            counts[label] += 1
            if (label, before) == ("declined", "RANK"):
                stopped.append(source)
            after = ranked(tree)
            if label != "declined":
                assert before == after, source
            elif after:
                assert before == "RANK" and "rank{" in after
                gains[source] = after
    assert counts == dict(nested=271, wiring=44, opaque=12, declined=112)
    print("baseline", counts)
    assert len(gains) == 41 and sum(d.count("«") >= 2 for d in gains.values()) == 38
    assert sum(d.count("rank{") for d in gains.values()) == 44
    assert all("[L=" not in d for d in gains.values())
    print("rank first", len(stopped), "new scopes displayed", len(gains), "total", 315 + len(gains))
    print("one named call", [s for s, d in gains.items() if d.count("«") == 1])
    print("multiple named calls", 38, "conservative total", 315 + 38)
    for s in ("(behead unequal curtail) rank 1", "(numpy.sum rank 1) of (0 2 1 bind transpose)"):
        print(s, "=>", gains[s])


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable Python assertions")
    with tempfile.TemporaryDirectory() as folder:
        run(Path(folder), *(Path(p).resolve() for p in sys.argv[1:]))
