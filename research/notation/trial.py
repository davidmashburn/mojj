"""Run the instrumented native parser entirely outside the source checkouts."""
from dataclasses import dataclass, field
from pathlib import Path
import argparse
import re
import shutil
import subprocess
import tempfile

MOJJ = "48e4c5bee74653c93ee7fb8b40507f317782d127"
MOXI = "f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f"


def stage(work, mojj, moxi):
    with tempfile.TemporaryFile() as archive:
        subprocess.run(["git", "archive", MOJJ, "src/mojj"], cwd=mojj,
                       stdout=archive, check=True)
        archive.seek(0)
        subprocess.run(["tar", "-xf", "-"], cwd=work, stdin=archive, check=True)
    syntax = work / "src/mojj/_syntax.mojo"
    body = syntax.read_text()
    # Observe the edge the parser is about to discard, including substitutions.
    old = "        return self.add(Kind.DERIVATIVE, position, result)"
    assert body.count(old) == 1
    syntax.write_text(body.replace(old, """        var wrapper = self.add(Kind.DERIVATIVE, position, result)
        if self.trace:
            print("edge", wrapper, operand)
        return wrapper"""))
    probe = Path(__file__).with_name("probe.mojo")
    if moxi is None:
        source = probe.read_text().replace("from model import MathKind, parse_math\n", "")
        start = source.index('        if args[i].startswith("moxi:"):')
        stop = source.index('        print("case", i)', start)
        (work / "probe.mojo").write_text(source[:start] + source[stop:])
    else:
        (work / "model.mojo").write_bytes(subprocess.check_output(
            ["git", "show", f"{MOXI}:src/moxi_math/model.mojo"], cwd=moxi))
        shutil.copyfile(probe, work / "probe.mojo")
    block = body.split("struct Kind(", 1)[1].split("    def is_statistic", 1)[0]
    return {int(code): name for name, code in re.findall(
        r"comptime (\w+) = Self\((\d+)\)", block)}


def compile_probe(work, mojj, entry):
    subprocess.run(["pixi", "run", "--frozen", "--no-install", "mojo", "build",
                    "-I", work / "src", work / entry, "-o", work / "probe"],
                   cwd=mojj, check=True)


def prepare(work, mojj, moxi, entry="probe.mojo"):
    kinds = stage(work, mojj, moxi)
    compile_probe(work, mojj, entry)
    return kinds


@dataclass(frozen=True)
class Node:
    kind: str
    pos: int
    role: int
    a: int
    b: int
    c: int
    value: int


@dataclass
class Tree:
    source: str
    root: int = 0
    error: str = ""
    nodes: dict = field(default_factory=dict)
    operands: dict = field(default_factory=dict)
    groups: list = field(default_factory=list)
    tokens: dict = field(default_factory=dict)

    def written(self, wrapper):
        """Recover a direct adverb's operand using only the standard trace."""
        pos = self.nodes[wrapper].pos
        if pos not in self.tokens:
            return None
        starts = [start for start, end in self.groups
                  if end == self.tokens[pos] and start < pos]
        return self.source[max(starts):pos].rstrip()

    def reachable(self, root):
        seen = {}

        def visit(index):
            if index and index not in seen:
                node = seen[index] = self.nodes[index]
                if node.kind != "LITERAL":
                    for child in (node.a, node.b, node.c):
                        visit(child)
        visit(root)
        return seen

    def shape(self, index):
        n = self.nodes[index]
        if n.kind == "LITERAL":
            return (n.kind, n.value)
        return (n.kind, n.role, *(self.shape(i) for i in (n.a, n.b, n.c) if i))


def read(probe, kinds, phrases):
    records = []
    for line in subprocess.check_output([probe, *phrases], text=True).splitlines():
        tag, data = line.split(" ", 1)
        if tag == "case":
            tree = Tree(phrases[int(data) - 1])
            records.append(tree)
        elif tag == "error":
            tree.error = data
        else:
            values = tuple(map(int, data.split()))
            if tag == "root":
                tree.root, = values
            elif tag == "node":
                index, kind, *fields = values
                tree.nodes[index] = Node(kinds[kind], *fields)
            elif tag == "edge":
                tree.operands[values[0]] = values[1]
            elif tag == "token":
                tree.tokens[values[0]] = values[1]
            else:
                assert tag == "group"
                tree.groups.append(values)
    assert len(records) == len(phrases)
    return records


@dataclass(frozen=True)
class Expr:
    ascii: str
    moxi: str
    power: bool = False
    bare_input: bool = False


def atom(text, *, bare_input=False):
    return Expr(text, text, bare_input=bare_input)


def group(text):
    return 'group("(", ")", ' + text + ')'


def binary(op, left, right):
    if op in ("+", "-", "*"):
        return Expr(f"({left.ascii} {op} {right.ascii})",
                    group(f"row({left.moxi}, {op}, {right.moxi})"))
    return Expr(f"{op}({left.ascii}, {right.ascii})",
                f'fn("{op}", row({left.moxi}, ",", {right.moxi}))')


OPS = {"PLUS": "+", "MINUS": "-", "TIMES": "*", "STITCH": "stitch",
       "LAMINATE": "laminate", "RAVEL_APPEND": "append"}


def render(tree, preserve, budget=256, byte_limit=4096):
    """Paired outputs. Group nested power bases and every arithmetic operation."""
    def visit(i, x, depth=0):
        result = emit(i, x, depth)
        if max(len(result.ascii), len(result.moxi.encode())) > byte_limit:
            raise OverflowError("display byte limit")
        return result

    def emit(i, x, depth):
        nonlocal budget
        budget -= 1
        if budget < 0:
            raise OverflowError("display visit limit")
        n = tree.nodes[i]
        if n.kind == "DERIVATIVE":
            if not preserve:
                return visit(n.a, x, depth)
            var = atom("t" + str(depth + 1), bare_input=True)
            body = visit(tree.operands[i], var, depth + 1)
            return Expr(f"D[{var.ascii} -> {body.ascii}]({x.ascii})",
                        f'row(D, group("[", "]", row({var.moxi}, →, {body.moxi})), {group(x.moxi)})')
        if n.kind == "RIGHT":
            return x
        if n.kind == "SQUARE":
            base = Expr(f"({x.ascii})", group(x.moxi)) if x.power else x
            return Expr(f"{base.ascii}^2", f"scripts({base.moxi}, ?, 2, ?, ?)", True)
        if n.kind == "DOUBLE":
            return binary("*", atom("2"), x)
        if n.kind in ("GREATER_EQUAL", "LESS_EQUAL"):
            return binary("+" if n.kind == "GREATER_EQUAL" else "-", x, atom("1"))
        if n.kind == "LITERAL":
            if n.value < 0:
                return Expr(f"({n.value})", group(str(n.value)))
            return atom(str(n.value))
        if n.kind == "CONSTANT":
            value = visit(n.a, x, depth)
            # Composition evaluates its argument even when the outer verb
            # ignores it. Only a bare input can disappear without hiding work.
            return value if x.bare_input else binary("constant", value, x)
        if n.kind == "COMPOSE":
            return visit(n.a, visit(n.b, x, depth), depth)
        if n.kind == "FORK":
            return binary(OPS[tree.nodes[n.b].kind], visit(n.a, x, depth), visit(n.c, x, depth))
        if n.kind == "BIND_LEFT":
            if tree.nodes[n.b].kind == "CIRCLE":
                selector = tree.nodes[n.a]
                if selector.kind != "LITERAL":
                    raise ValueError(f"circle display requires a literal selector at byte {selector.pos}")
                name = {1: "sin", 2: "cos"}[selector.value]
                return Expr(f"{name}({x.ascii})", f'fn("{name}", {x.moxi})')
            return binary(OPS[tree.nodes[n.b].kind], visit(n.a, x, depth), x)
        if n.kind == "BIND_RIGHT":
            return binary(OPS[tree.nodes[n.a].kind], x, visit(n.b, x, depth))
        raise ValueError(f"unsupported {n.kind} at byte {n.pos}")

    return visit(tree.root, atom("x", bare_input=True))


SLOPE = "modifier slope u is u derivative\n(square slope) minus (sin slope)"
CASES = {
    "(square of sin) derivative": ("D[t1 -> sin(t1)^2](x)", "((2 * sin(x)) * cos(x))"),
    "square derivative of sin": ("D[t1 -> t1^2](sin(x))", "(2 * sin(x))"),
    "square of sin derivative": ("D[t1 -> sin(t1)](x)^2", "cos(x)^2"),
    "sin derivative": ("D[t1 -> sin(t1)](x)", "cos(x)"),
    "(1 bind circle) derivative": ("D[t1 -> sin(t1)](x)", "cos(x)"),
    "square derivative derivative": ("D[t1 -> D[t2 -> t2^2](t1)](x)", "2"),
    "increment derivative": ("D[t1 -> (t1 + 1)](x)", "1"),
    "decrement derivative": ("D[t1 -> (t1 - 1)](x)", "1"),
    "2:": ("2",) * 2,
    "2: of identity": ("2",) * 2,
    "2: derivative": ("D[t1 -> 2](x)", "0"),
    "2: of square derivative": ("constant(2, D[t1 -> t1^2](x))", "constant(2, (2 * x))"),
    "2: of (square of 3037000500:)": ("constant(2, 3037000500^2)",) * 2,
    "2: of (sin of 600000000:)": ("constant(2, sin(600000000))",) * 2,
    SLOPE: ("(D[t1 -> t1^2](x) - D[t1 -> sin(t1)](x))", "((2 * x) - cos(x))"),
    "(square of (plus bind 1)) minus square": ("((x + 1)^2 - x^2)",) * 2,
    "square of square": ("(x^2)^2",) * 2,
    "(5 bind minus) minus (minus bind 5)": ("((5 - x) - (x - 5))",) * 2,
    "identity minus (square minus double)": ("(x - (x^2 - (2 * x)))",) * 2,
    "(identity minus square) minus double": ("((x - x^2) - (2 * x))",) * 2,
    "identity append square": ("append(x, x^2)",) * 2,
    "identity stitch square": ("stitch(x, x^2)",) * 2,
    "identity laminate square": ("laminate(x, x^2)",) * 2,
    "(identity append square) laminate (sin stitch double)":
        ("laminate(append(x, x^2), stitch(sin(x), (2 * x)))",) * 2,
}


def check(probe, kinds):
    repeated = "modifier twice u is u plus u\nsquare" + " twice" * 12
    composition = " of ".join(["(identity plus identity)"] * 10)
    *trees, shared, composed, bad, computed = read(
        probe, kinds, [*CASES, repeated, composition, "tyop", "(1 plus 0) bind circle"])
    docs = set()
    reparses = []
    for tree in trees:
        assert not tree.error, tree.error
        views = [render(tree, mode) for mode in (True, False)]
        pair = tuple(v.ascii for v in views)
        assert pair == CASES[tree.source], (tree.source, pair)
        print(tree.source.splitlines()[-1], "=>", *dict.fromkeys(pair), sep="  ")
        docs.update(v.moxi for v in views)
        for wrapper, operand in tree.operands.items():
            text = tree.written(wrapper)
            if tree.source == SLOPE:
                assert text is None
            else:
                reparses.append((text, tree.shape(operand)))
    for tree, (_, expected) in zip(read(probe, kinds, [p for p, _ in reparses]), reparses):
        assert not tree.error and tree.shape(tree.root) == expected, tree.source
    lookup = {t.source: t for t in trees}
    inc, dec, slope = (lookup[k] for k in ("increment derivative", "decrement derivative", SLOPE))
    assert inc.root == dec.root and inc.reachable(inc.root) == dec.reachable(dec.root)
    assert inc.nodes != dec.nodes
    inner = lookup["square of sin derivative"]
    assert sum(end == len(inner.source) for _, end in inner.groups) == 2
    assert len({slope.nodes[i].pos for i in slope.operands}) == 1
    assert len(set(slope.operands.values())) == 2
    assert "byte 0" in bad.error, bad.error
    assert not computed.error, computed.error
    try:
        render(computed, True)
    except ValueError as error:
        assert "requires a literal selector" in str(error)
    else:
        raise AssertionError("displayed a computed selector as a literal")
    assert not shared.error, shared.error
    try:
        render(shared, True, byte_limit=1_000_000)
    except OverflowError as error:
        assert "visit" in str(error)
        print("visit limit reached for", len(shared.nodes), "nodes")
    else:
        raise AssertionError("missed shared expansion")
    assert not composed.error, composed.error
    huge = render(composed, True, byte_limit=1_000_000)
    assert huge.ascii.count("x") == 1024
    try:
        render(composed, True)
    except OverflowError as error:
        assert "byte" in str(error)
        print(len(composed.nodes), "nodes expand to", len(huge.ascii), "ASCII bytes")
    else:
        raise AssertionError("missed composition expansion")
    subprocess.run([probe], check=True)
    lines = subprocess.check_output([probe, *("moxi:" + doc for doc in sorted(docs))], text=True)
    assert lines.splitlines() == ["ok"] * len(docs)
    assert (len(trees), len(reparses), len(docs)) == (24, 11, 30)
    print(len(trees), "pairs,", len(reparses), "direct operand reparses,", len(docs), "Moxi round trips")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path)
    parser.add_argument("moxi", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        kinds = prepare(work, args.mojj.resolve(), args.moxi.resolve())
        check(work / "probe", kinds)


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("enable Python assertions")
    main()
