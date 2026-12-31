"""Decode scoped calls from diagram text alone. Reparse and compare their wiring."""
from pathlib import Path
import re
import runpy
import subprocess
import sys
import tempfile

rank = runpy.run_path(str(Path(__file__).with_name("trial.py")))
base, render = rank["trial"], rank["ranked"]
WORD = re.compile(r"«[^»]+»|rank\{[^}]+\}\[[^]]+\]|\{[0-9_.eE+ \t-]+\}|[xy]\d+|X|, | → |[(){}]")


def decode(text):
    """Recover a closed verb. Every nested body sees only its own cells."""
    words = WORD.findall(text)
    assert "".join(words) == text
    words = iter(words)

    def read(local=("X",), outer=()):
        op = next(words)
        if op in local or op.startswith("{") and op.endswith("}"):
            return op
        assert next(words) == "("
        args = [read(local, outer)]
        delim = next(words)
        if delim == ", ":
            args.append(read(local, outer))
            delim = next(words)
        assert delim == ")"
        if op.startswith("rank{"):
            literal, selected = op[5:-1].split("}[")
            vector = literal.split()
            assert 1 <= len(vector) <= 3
            if len(args) == 1:
                assert selected == "M=" + vector[{1: 0, 2: 1, 3: 0}[len(vector)]]
            else:
                assert selected == f"L={vector[max(0, len(vector)-2)]}, R={vector[-1]}"
            assert next(words) == "{"
            cells = [next(words)]
            if len(args) == 2:
                assert next(words) == ", "
                cells.append(next(words))
            for role, cell in zip("xy"[-len(args):], cells):
                assert re.fullmatch(role + r"\d+", cell) and cell not in local + outer
            assert next(words) == " → "
            body = read(tuple(cells), local + outer)
            assert body.startswith("(") and next(words) == "}"
            verb = f"({body} rank {literal})"
        else:
            assert op.startswith("«")
            verb = "(" + re.sub(r"^insert\[(.+)\]$", r"\1 insert", op[1:-1]) + ")"

        if tuple(args) == local:
            return verb
        assert len(local) == 1
        if len(args) == 1:
            assert args[0].startswith("(")
            return f"({verb} of {args[0]})"
        a, b = args
        if a.startswith("{") or b.startswith("{"):
            fixed, actual = (a, b) if a.startswith("{") else (b, a)
            atom = fixed[1:-1]
            bound = f"({atom} bind {verb})" if a == fixed else f"({verb} bind {atom})"
            assert actual in local or actual.startswith("(")
            return bound if actual in local else f"({bound} of {actual})"
        if a in local:
            return f"({verb} reflex)" if b in local else f"({verb} {b})"
        assert b.startswith("(")
        return f"({a} {verb} {b})"

    result = read()
    assert result.startswith("(") and next(words, None) is None
    return result


def alpha(text):
    # Only after lexical checks. The parser allocates fresh node numbers.
    return re.sub(r"\b([xy])\d+\b", r"\1", text)


def main(work, mojj, moxi):
    # Generate executable examples before any source tree is available.
    fork_text = "rank{0}[M=0](X){y1 → «laminate»(«right»(y1), «square»(y1))}"
    arm_text = "«laminate»(«right»(X), rank{0}[M=0](X){y1 → «square»(y1)})"
    rev_text = "rank{_1}[M=_1](X){y1 → «reverse»(y1)}"
    base.WITNESSES = rank["NATIVE"] + f"""
        var replay_fork = jj.Expr["{decode(fork_text)}"].monad(x)
        var replay_arm = jj.Expr["{decode(arm_text)}"].monad(x)
        var replay_rev = jj.Expr["{decode(rev_text)}"].monad(x)
        assert_equal(replay_fork.dims(), scoped.dims())
        assert_equal(replay_fork.as_floats(), scoped.as_floats())
        assert_equal(replay_arm.dims(), whole.dims())
        assert_equal(replay_arm.as_floats(), whole.as_floats())
        assert_equal(replay_rev.dims(), x.dims())
        assert_equal(replay_rev.as_floats(), x.as_floats())
        print("decoded fork, decoded arm, decoded reverse", replay_fork.dims(), replay_arm.dims(), replay_rev.dims())
"""
    probe, kinds, prompt = base.load(work, mojj, moxi)
    binary = work / "probe"
    subprocess.run([binary], check=True)
    rows, _ = base.census(work, prompt)

    def trees(sources):
        for batch in base.batches(sources):
            yield from probe.read(binary, kinds, ["wire:" + s for s in batch])

    diagrams = [render(t) for t in trees(dict.fromkeys(r[3] for r in rows))
                if base.named(t, insert=True) == ("declined", "RANK") and render(t)]
    assert len(diagrams) == len(set(diagrams)) == 41
    controls = dict(zip(rank["CONTROLS"], map(render, trees(rank["CONTROLS"])), strict=True))
    forms = [decode(d) for d in diagrams + list(controls.values())]
    assert len(set(forms[:41])) == 41
    parsed = list(base.process(binary, "class:", forms))
    assert [form for form, _ in parsed] == forms
    for form, part in parsed:
        assert part.startswith("candidate"), (form, part)
    for old, tree in zip(diagrams + list(controls.values()), trees(forms), strict=True):
        new = render(tree)
        assert decode(new) == decode(old) and alpha(new) == alpha(old), (old, new)
    print("round trips", len(diagrams), "and controls", len(controls))

    nested = controls["(right rank _) rank _1"]
    inner, outer = re.findall(r"\{(y\d+) → ", nested)[::-1]
    pair = controls["right rank 0 _1"]
    dyad = controls["right (append rank 2 0 _1) square"]
    fork = controls["(right laminate square) rank 0"]
    for bad in (pair.replace("M=_1", "M=0"), nested.replace(inner, outer),
                nested.replace(f"({inner})", f"({outer})"), fork.replace(")", "", 1),
                re.sub(r"(«append»\()x(\d+)", r"\1y\2", dyad)):
        try:
            decode(bad)
        except (AssertionError, StopIteration):
            continue
        raise AssertionError(bad)
    scoped = decode(fork)
    ungrouped = "right laminate square rank 0"
    other, = trees([ungrouped])
    assert alpha(fork) == alpha(fork_text) and alpha(render(other)) == alpha(arm_text)
    assert alpha(rev_text) in set(map(alpha, diagrams))
    assert decode(render(other)) != scoped
    assert decode(dyad) != decode(dyad.replace("2 0 _1", "3 0 _1"))
    print("scope", scoped, "vs", decode(render(other)))
    print("rejected wrong slot, shadowing, capture, missing delimiter and repeated right cell")


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable Python assertions")
    with tempfile.TemporaryDirectory() as folder:
        main(Path(folder), *(Path(p).resolve() for p in sys.argv[1:]))
