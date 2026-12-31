"""Measure a frozen notation subset on every direct primitive-basis trial file."""
from collections import Counter
from pathlib import Path
import argparse
import importlib.util
import re
import runpy
import subprocess
import sys
import tempfile

REV = "a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e"
BASIS = "tests/trials/primitive-basis"
NOTATION = Path(__file__).resolve().parents[1] / "notation"
ASSIGN = re.compile(r"([A-Za-z][A-Za-z0-9_]*)\s+is\s+(.+)")
MODIFIER = re.compile(r"modifier\s+(\w+)\s+\w+\s+is\s+.+")
BATCH = 32
# Additional entry point. Keep the original closed-phrase probe unchanged.
CLASSIFY = """        if args[i].startswith("wire:"):
            print("case", i)
            var ast = parse(String(args[i][byte=5:]), trace=True)
            assert_equal(ast.error, "")
            assert_true(ast.part == Part.VERB and ast.nodes[ast.root].bad_monad == 0)
            print("root", ast.root)
            for j in range(1, len(ast.nodes)):
                var node = ast.nodes[j]
                print("node", j, node.kind.code, node.position, node.role.code, node.a, node.b, node.c, 0)
            for term in ast.tokens:
                if term.node and term.position == ast.nodes[term.node].position:
                    print("token", term.node, term.end)
            continue
        if args[i].startswith("class:"):
            var parsed = parse(String(args[i][byte=6:]), session=True)
            if parsed.error != "":
                print("error", parsed.error)
                continue
            var root = parsed.nodes[parsed.root]
            var result = String("noun")
            if parsed.part == Part.VERB:
                result = "no-monad" if root.bad_monad else "candidate"
                if root.bad_dyad:
                    result += "-no-dyad"
            for n in parsed.nodes:
                if n.kind == Kind.NAME:
                    result += " " + String(n.position)
            print(result)
            continue
"""


WITNESSES = """        var x = jj.Noun(3)
        var one = jj.Expr["1:"].monad(x)
        var slope = jj.Expr["increment derivative"].monad(x)
        assert_true(one.is_bool() and slope.is_float64())
        assert_equal(slope.as_float(), 1.0)
        assert_equal(jj.Expr["sign"].monad(x).as_int(), 1)
        assert_equal(jj.Expr["times"].monad(x).as_int(), 3)
        var big = jj.Noun(9223372036854775807)
        var failed = False
        try:
            _ = jj.Expr["plus bind 1"].monad(big)
        except e:
            failed = String(e) == "Int overflow in addition"
        assert_true(failed)
        print("Bool and Float64, checked Int overflow at INT_MAX")
"""


def load(work, mojj, moxi):
    spec = importlib.util.spec_from_file_location("notation_probe", NOTATION / "trial.py")
    probe = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = probe
    spec.loader.exec_module(probe)
    probe.MOJJ = REV
    source = (NOTATION / "probe.mojo").read_text()
    anchor = '        if args[i].startswith("moxi:"):'
    assert source.count(anchor) == source.count("        witnesses()\n") == 1
    source = source.replace("        witnesses()\n", WITNESSES).replace(anchor, CLASSIFY + anchor)
    source = source.replace('print("error display requires scalar integer literals at byte", n.position)',
                            'print("error", "vector" if n.b != 1 else "real")')
    (work / "coverage.mojo").write_text(source)
    kinds = probe.prepare(work, mojj, moxi, "coverage.mojo")
    with tempfile.TemporaryFile() as archive:
        subprocess.run(["git", "archive", REV, "bin/mojj_prompt.py", BASIS],
                       cwd=mojj, stdout=archive, check=True)
        archive.seek(0)
        subprocess.run(["tar", "-xf", "-"], cwd=work, stdin=archive, check=True)
    return probe, kinds, runpy.run_path(str(work / "bin/mojj_prompt.py"))


def batches(items):
    items = list(items)
    for i in range(0, len(items), BATCH):
        yield items[i:i+BATCH]


def process(binary, prefix, items):
    for batch in batches(items):
        lines = subprocess.check_output([binary, *(prefix + x for x in batch)], text=True).splitlines()
        assert len(lines) == len(batch)
        yield from zip(batch, lines)


def census(work, prompt):
    files = sorted((work / BASIS).glob("*.mojj"))
    programs = []
    for path in files:
        assignments = []
        for i, line in enumerate(path.read_text().splitlines(), 1):
            text = line.strip()
            if (ASSIGN.fullmatch(text) or MODIFIER.fullmatch(text)
                    or (" derivative " in text and text.endswith(" source") and not text.startswith("#"))):
                assignments.append((f"{path.name}:{i}", text))
        programs.append((assignments, {}, {}, set()))
    cache, rows, declarations, calls = {}, [], [], []
    # One assignment per file per round. No scope is shared between files.
    for step in range(max(len(lines) for lines, *_ in programs)):
        pending = []
        for lines, verbs, mods, nouns in programs:
            if step >= len(lines):
                continue
            loc, text = lines[step]
            if match := MODIFIER.fullmatch(text):
                mods[match[1]] = text
                declarations.append(loc)
                continue
            if not ASSIGN.fullmatch(text):
                assert "source" in nouns
                prefix = prompt["expand_verbs"](text.removesuffix(" source"), verbs)
                calls.append(prompt["with_modifiers"](prefix, mods))
                continue
            name, rhs = ASSIGN.fullmatch(text).groups()
            body = prompt["expand_verbs"](rhs, verbs)
            source = prompt["with_modifiers"](body, mods)
            pending.append((loc, name, rhs, source, body, verbs, nouns))
        missing = dict.fromkeys(s for _, _, _, s, *_ in pending if s not in cache)
        cache.update(process(work / "probe", "class:", missing))
        for loc, name, rhs, source, body, verbs, nouns in pending:
            part, *meta = cache[source].split()
            assert part != "error", (loc, cache[source])
            names = {re.match(r"\w+", source[int(i):])[0] for i in meta}
            assert names <= nouns, (loc, names - nouns)
            nouns.discard(name)
            verbs.pop(name, None)
            if part == "noun":
                nouns.add(name)
            else:
                verbs[name] = body
            rows.append((loc, name, rhs, source, part))
    inventory = len(files), len(declarations), len(rows), len({r[2] for r in rows}), len(cache)
    assert inventory == (105, 3, 2959, 1346, 1349)
    print("files, modifiers, assignments, distinct RHS, distinct expanded", inventory)
    print("classes", Counter(r[-1] for r in rows), Counter(s.split()[0] for s in cache.values()))
    print("changed, modifiers", sum(r[2] != r[3] for r in rows), sum("\n" in r[3] for r in rows))
    return [r for r in rows if r[-1].startswith("candidate")], calls


def inspect(probe, tree):
    if tree.error:
        return tree.error if tree.error in {"vector", "real"} else "closed parse"
    try:
        return probe.render(tree, True), probe.render(tree, False)
    except (ValueError, KeyError) as error:
        kind = str(error).replace("unsupported ", "").split(" at byte")[0].strip("'")
        return "operator " + ("circle selector" if kind.lstrip("-").isdigit() else kind)
    except OverflowError:
        return "limit"


def named(tree, insert=False):
    """Only expose wiring. Every named call uses a complete original token."""
    source = tree.source.removeprefix("wire:")
    budget = 256

    def visit(i, *args):
        nonlocal budget
        budget -= 1
        if budget < 0:
            raise ValueError("limit")
        n = tree.nodes[i]
        token = ""
        if i in tree.tokens:
            token = source[n.pos:tree.tokens[i]]
            assert token
        elif insert and n.kind == "INSERT" and len(args) == 1 and n.a in tree.tokens:
            token = "insert[" + source[tree.nodes[n.a].pos:tree.tokens[n.a]] + "]"
        if token:
            if not args and n.kind == "LITERAL":
                return "{" + token + "}"
            if args and n.kind != "LITERAL":
                call = "«" + token + "»(" + ", ".join(args) + ")"
                if len(call.encode()) > 4096:
                    raise ValueError("limit")
                return call
        if len(args) == 1:
            x, = args
            if n.kind == "FORK":
                return visit(n.b, visit(n.a, x), visit(n.c, x))
            if n.kind == "COMPOSE":
                return visit(n.a, visit(n.b, x))
            if n.kind == "HOOK":
                return visit(n.a, x, visit(n.b, x))
            if n.kind == "REFLEX":
                return visit(n.a, x, x)
            if n.kind == "BIND_LEFT":
                return visit(n.b, visit(n.a), x)
            if n.kind == "BIND_RIGHT":
                return visit(n.a, x, visit(n.b))
        raise ValueError(n.kind)

    try:
        display = visit(tree.root, "X")
    except ValueError as exc:
        return "declined", str(exc)
    if display.count("«") >= 2:
        return "nested", display
    return ("opaque" if display.endswith("»(X)") else "wiring"), display


def measure(work, probe, kinds, rows, calls):
    results, docs, fallback, extended = {}, set(), {}, {}
    binary = work / "probe"
    subprocess.run([binary], check=True)
    controls = ["1:", "increment derivative", "nand", "nor", "greater_equal", "_0.0:",
                "_9223372036854775808:", "identity nand identity", "identity nor identity"]
    a, b, nand, nor, ge, zero, low, fork1, fork2 = probe.read(binary, kinds, controls)
    assert inspect(probe, a)[1] == inspect(probe, b)[1] == probe.atom("1")
    assert all("one argument" in t.error for t in (nand, nor, ge))
    assert [inspect(probe, t) for t in (fork1, fork2)] == ["operator SQUARE", "operator DOUBLE"]
    assert zero.error == "real" and inspect(probe, low)[0].ascii == "(-9223372036854775808)"
    for t in probe.read(binary, kinds, ["wire:times", "wire:sign", "wire:identity nand identity"]):
        print("control", t.source, named(t))
    for batch in batches(dict.fromkeys(r[3] for r in rows)):
        for tree in probe.read(work / "probe", kinds, batch):
            result = inspect(probe, tree)
            if isinstance(result, tuple):
                print("PRINT", tree.source, "=>", *(x.ascii for x in result))
                docs.update(x.moxi for x in result)
                result = "printed"
            results[tree.source] = result
        for tree in probe.read(binary, kinds, ["wire:" + s for s in batch]):
            source = tree.source.removeprefix("wire:")
            fallback[source] = named(tree)
            extended[source] = named(tree, insert=True)
            if fallback[source][0] != "declined":
                assert extended[source] == fallback[source]
    assert (len(rows), len(results), len(docs)) == (480, 439, 4)
    assert Counter(r.split()[0] for r in results.values()) == dict(
        real=155, vector=34, operator=246, printed=4)
    for counts in (Counter(results[r[3]] for r in rows), Counter(results.values())):
        print("classes", Counter(k.split()[0] for k in counts.elements()), counts.most_common(8))
    for keep_literals in (False, True):
        def category(source):
            if not keep_literals and results[source] in {"real", "vector"}:
                return "declined"
            return fallback[source][0]
        print("wire, source literals", keep_literals, Counter(category(r[3]) for r in rows),
              Counter(category(s) for s in fallback))
    gained = [s for s in extended if extended[s][0] != fallback[s][0]]
    assert Counter(v[0] for v in fallback.values()) == dict(nested=241, wiring=44, opaque=12, declined=142)
    assert Counter(extended[s][0] for s in gained) == {"nested": 30}
    print("with insert", Counter(extended[r[3]][0] for r in rows), len(gained), extended[gained[0]])
    for example in ("times reflex", "numpy.minimum bind _0.0", "(0 bind gather) of (1 bind take)",
                    "numpy.flip axis 0", "numpy.transpose right numpy.mean"):
        print(example, "=>", *fallback[example])
    print("printed rows", [r[0] for r in rows if results[r[3]] == "printed"])
    print("derivative RHS", sum("derivative" in r[3] for r in rows))
    print("declines", Counter(doc for mode, doc in fallback.values() if mode == "declined"))
    d = {t.source: inspect(probe, t) for batch in batches(dict.fromkeys(calls))
         for t in probe.read(binary, kinds, batch)}
    printed = {s: pair for s, pair in d.items() if isinstance(pair, tuple)}
    audit = len(calls), len(d), sum(c in printed for c in calls), len(printed)
    assert audit == (24, 16, 14, 9)
    print("derivative calls, total, unique, printed, unique printed", audit)
    print("call failures", [(c, v) for c, v in d.items() if isinstance(v, str)])
    print("assignment Moxi documents", len(docs))
    docs.update(view.moxi for pair in printed.values() for view in pair)
    print("including derivative calls", len(docs))
    for _, reply in process(work / "probe", "moxi:", sorted(docs)):
        assert reply == "ok"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path)
    parser.add_argument("moxi", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        probe, kinds, prompt = load(work, args.mojj.resolve(), args.moxi.resolve())
        measure(work, probe, kinds, *census(work, prompt))


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable Python assertions")
    sys.dont_write_bytecode = True
    main()
