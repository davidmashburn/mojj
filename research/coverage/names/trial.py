"""Keep direct definition-time links while drawing a named-call diagram."""
from dataclasses import dataclass, replace
from pathlib import Path
import runpy
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import show


@dataclass(frozen=True)
class Definition:
    body: str
    links: tuple[tuple[int, int, str, int], ...]  # start, end, name, history index

    def references(self):
        return {key: target for _, _, key, target in self.links}


def bind(lines, expand):
    history, scope = [], {}
    for line in lines:
        name, rhs = show.trial.ASSIGN.fullmatch(line).groups()
        assert "\0" not in rhs
        # Let the prompt select and parenthesize references, including bare aliases.
        parts = expand(rhs, {key: f"\0{key}\0" for key in scope}).split("\0")
        body, links = parts[0], []
        for key, rest in zip(parts[1::2], parts[2::2]):
            target = scope[key]
            start = len(body)
            body += history[target].body
            links.append((start, len(body), key, target))
            body += rest
        assert body == expand(rhs, {k: history[i].body for k, i in scope.items()})
        scope[name] = len(history)
        history.append(Definition(body, tuple(links)))
    return history, scope


def view(definition, tree, trees):
    # Only the display copy gets name tokens. Keep the original parse for inspection.
    groups = {(start, end): node for start, end, node in tree.groups}
    nodes, tokens, text = tree.nodes.copy(), tree.tokens.copy(), tree.source
    for start, end, key, target in definition.links:
        if (start, end) == (0, len(definition.body)):
            node = tree.root
        else:
            node = groups[start - 1, end + 1]  # enclosing prompt-inserted parentheses
        saved = trees[target]
        assert definition.body[start:end] == saved.source.removeprefix("wire:")
        assert node in tree.reachable(tree.root)
        assert tree.shape(node) == saved.shape(saved.root)
        assert tree.nodes[node].pos == start + saved.nodes[saved.root].pos
        offset = len(text.removeprefix("wire:"))
        nodes[node] = replace(nodes[node], pos=offset)
        text += key
        tokens[node] = offset + len(key)
    return show.diagram(replace(tree, source=text, nodes=nodes, tokens=tokens), combined=True)


def check(work, mojj, paths):
    adam = show.definitions(work, mojj, "adam")
    expand = runpy.run_path(str(work / "mojj_prompt.py"))["expand_verbs"]
    history, scope = bind([line for line, _ in adam.values()] + [
        "rate is square", "twin is square", "pair is rate minus twin",
        "alias is rate", "rate is double", "fresh is rate minus twin",
    ], expand)
    assert [d.body for d in history[:16]] == [body for _, body in adam.values()]
    probe, kinds = show.prepare(work, mojj, combined=True)
    phrases = ["wire:" + d.body for d in history]
    baseline = probe.read(work / "probe", kinds, phrases)

    # Observe the exact node the native parser returns when removing parentheses.
    syntax = work / "src/mojj/_syntax.mojo"
    source = syntax.read_text()
    before = "            self.replace(0, 3, q)"
    assert source.count(before) == 1
    syntax.write_text(source.replace(before, '''            if self.trace:
                print("group", p.start, r.end, q.node)
''' + before))
    probe.compile_probe(work, mojj, "show.mojo")
    trees = probe.read(work / "probe", kinds, phrases)
    for old, new in zip(baseline, trees):
        assert not new.error and replace(new, groups=[]) == old
    views = [view(d, t, trees) for d, t in zip(history, trees)]

    def follow(path):
        root, *steps = path.split(".")
        index = scope[root]
        for key in steps:
            index = history[index].references()[key]
        return index

    def describe(path):
        index = follow(path)
        status, display = views[index]
        if status == "declined":
            return "declined at " + display
        earlier = [k for k, i in history[index].references().items() if scope[k] != i]
        return display + ("  [earlier binding of " + ", ".join(earlier) + "]" if earlier else "")

    assert [k for k in adam if views[scope[k]][0] == "declined"] == ["constantRows"]
    assert describe("adam") == "«move»(«remember»(X))"
    assert describe("adam.remember") == "«plus»(«retained»(X), «incoming»(X))"
    assert views[follow("pair")] == views[follow("fresh")]
    assert describe("fresh") == "«minus»(«rate»(X), «twin»(X))"
    assert describe("pair") == describe("fresh") + "  [earlier binding of rate]"
    assert describe("alias") == "«rate»(X)  [earlier binding of rate]"
    assert follow("alias.rate") == follow("pair.rate") != follow("pair.twin")
    assert describe("alias.rate") == describe("pair.twin") == "«square»(X)"
    assert describe("fresh.rate") == describe("rate") == "«double»(X)"
    full = show.diagram(trees[scope["adam"]], combined=True)[1]
    calls = full.count("«"), describe("adam").count("«")
    assert calls == (84, 2)
    assert full.count(show.diagram(trees[scope["remember"]], combined=True)[1]) == 6
    for definition, (_, diagram) in zip(history, views):
        assert all(f"«{key}»(" in diagram for key in definition.references())
    assert sum(len(d.links) for d in history[:16]) == 15
    print("adam calls, fully expanded / direct", *calls)
    for path in paths or [*adam, "alias", "alias.rate", "pair", "pair.rate", "fresh", "fresh.rate"]:
        try:
            print(path, describe(path))
        except KeyError as error:
            raise SystemExit(f"Unknown reference {error.args[0]!r} in {path!r}") from None


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable Python assertions")
    with tempfile.TemporaryDirectory() as folder:
        check(Path(folder), Path(sys.argv[1]).resolve(), sys.argv[2:])
