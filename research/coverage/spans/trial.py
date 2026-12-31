"""Compare the current viewer with two edits in disposable parser/display copies."""
from collections import Counter
from dataclasses import replace
from pathlib import Path
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import show


def instrument(path):
    code = path.read_text()
    changes = [
        ("var body = Syntax(self.source)\n", "var body = Syntax(self.source, self.trace)\n"),
        ("struct _AuthoredModifier:\n", "struct _AuthoredModifier:\n    var terms: List[Term]\n"),
        ("var numbers: List[Number], root: Int,", "var numbers: List[Number], root: Int, var terms: List[Term],"),
        ("self.name = name^", "self.terms = terms^\n        self.name = name^"),
        ("body.numbers.copy(), root)", "body.numbers.copy(), root, body.tokens.copy() if self.trace else List[Term]())"),
        ("        return mapped[self.modifiers[modifier].root]", """        if self.trace and self.error == "":
            for term in self.modifiers[modifier].terms:
                if term.node == 0:
                    continue
                var old = self.modifiers[modifier].nodes[term.node]
                if old.kind == Kind.MODIFIER_PARAMETER or old.kind == Kind.DERIVATIVE:
                    continue
                var target = mapped[term.node]
                if (
                    self.nodes[target].position == term.position and
                    self.nodes[target].kind == old.kind and term.end > term.position
                ):
                    print("token", target, term.end)
        return mapped[self.modifiers[modifier].root]"""),
    ]
    for before, after in changes:
        assert code.count(before) == 1, before
        code = code.replace(before, after)
    path.write_text(code)


def constants(tree):
    # Display only. A fork with a literal left arm calls middle(literal, right(X)).
    nodes = tree.nodes.copy()
    for index, fork in tree.nodes.items():
        if fork.kind != "FORK" or fork.a in tree.tokens:
            continue
        left = nodes[fork.a]
        if left.kind != "CONSTANT" or left.a not in tree.tokens:
            continue
        literal = nodes[left.a]
        if literal.kind != "LITERAL" or literal.pos != left.pos:
            continue
        new = -index
        nodes[new] = replace(left, kind="BIND_LEFT", a=left.a, b=fork.b, c=0)
        nodes[index] = replace(fork, kind="COMPOSE", a=new, b=fork.c, c=0)
    return replace(tree, nodes=nodes)


CONTROLS = {
    "reused": "modifier across f is behead f curtail\n(minus across) append (plus across)",
    "shared": "modifier twice f is f plus f\nsquare twice",
    "colon": "1e_8: plus (sqrt of tail)",
    "computed": "(1 plus 2) plus identity",
    "bad": "modifier bad f is f plus lost\nsquare bad",
    "signed": "_0.0 plus identity",
    "both": "modifier offset f is _0.0 f identity   \nplus offset",
}


def main(mojj, work):
    probe, kinds = show.prepare(work, mojj)
    inputs = {name: body for ex in show.EXAMPLES
              for name, (_, body) in show.definitions(work, mojj, ex).items()}
    assert len(inputs) == 31
    inputs.update(CONTROLS)
    def read():
        return probe.read(work / "probe", kinds, ["wire:" + s for s in inputs.values()])
    before = read()
    instrument(work / "src/mojj/_syntax.mojo")
    probe.compile_probe(work, mojj, "show.mojo")
    after = read()
    counts = [Counter() for _ in range(4)]
    gained = {}
    final = {}
    for name, old, new in zip(inputs, before, after):
        assert (old.root, old.nodes, old.error) == (new.root, new.nodes, new.error), name
        assert old.tokens.items() <= new.tokens.items()
        results = [("error", t.error) if t.error else show.trial.named(t, insert=True)
                   for t in (old, new, constants(old), constants(new))]
        final[name] = results[-1][1]
        if name in CONTROLS:
            print(name, *results[-1])
            continue
        for count, (label, _) in zip(counts, results):
            count[label] += 1
        if results[0] != results[-1]:
            assert results[0][0] == "declined" and results[-1][0] == "nested"
            gained[name] = results[0][1]
            display = final[name]
            print(name, gained[name], len(display.encode()), display.count("«"), display[:90])
        if name in {"scale", "steps"}:
            token = next(i for i in new.tokens if new.nodes[i].kind in {"DROP", "LITERAL"})
            incomplete = replace(new, tokens={k:v for k,v in new.tokens.items() if k != token})
            assert show.trial.named(constants(incomplete), insert=True) == results[0]
    for variant, count, n in zip(("before", "spans", "constants", "both"), counts, (11, 14, 16, 19)):
        print(variant, count)
        assert count == {"nested": n, "wiring": 5, "opaque": 4, "declined": 22-n}
    assert gained == {**dict.fromkeys("scale direction step move adam".split(), "CONSTANT"),
                      **dict.fromkeys("steps journey area".split(), "DROP")}
    assert final["steps"] == "«minus»(«behead»(X), «curtail»(X))"
    assert final["reused"] == "«append»(" + final["steps"] + ", «plus»(«behead»(X), «curtail»(X)))"
    assert final["shared"] == "«plus»(«square»(X), «square»(X))"
    assert final["colon"] == "«plus»(«1e_8:»(X), «sqrt»(«tail»(X)))"
    assert final["scale"] == "«plus»({1e_8}, «sqrt»(«tail»(X)))"
    assert final["computed"] == "CONSTANT" and "unknown or captured name" in final["bad"]
    assert final["signed"] == final["both"] == "«plus»({_0.0}, «identity»(X))"
    adam = final["adam"]
    assert (adam.count("«"), len(adam.encode()), adam.count(final["remember"])) == (84, 1364, 6)


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable Python assertions")
    with tempfile.TemporaryDirectory() as folder:
        main(Path(sys.argv[1]).resolve(), Path(folder))
