"""Check a few exact real antiderivative displays against the native parser."""
from dataclasses import replace
from pathlib import Path
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "notation"))
import trial

trial.MOJJ = "a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e"

# Parser shapes include roles (0 shared, 1 unary). Each line below
# records (captured F, generated F') -> exact F(0), without evaluating floats.
SQUARE = ("SQUARE", 1)
SIN = ("BIND_LEFT", 0, ("LITERAL", 1), ("CIRCLE", 0))
COS = ("BIND_LEFT", 0, ("LITERAL", 2), ("CIRCLE", 0))
TWICE = ("BIND_LEFT", 0, ("LITERAL", 2), ("TIMES", 0))
ONE = ("CONSTANT", 0, ("LITERAL", 1))
SIN_SQUARED = ("COMPOSE", 0, SQUARE, SIN)
CHAIN = ("FORK", 0, ("COMPOSE", 0, TWICE, SIN), ("TIMES", 0), COS)
AT_ZERO = {
    (SIN, COS): 0,
    (SQUARE, TWICE): 0,
    (SIN_SQUARED, CHAIN): 0,
    (("GREATER_EQUAL", 1), ONE): 1,
    (("LESS_EQUAL", 1), ONE): -1,
    (("DERIVATIVE", 0, TWICE), ("CONSTANT", 0, ("LITERAL", 2))): 0,
}


def recover(tree, root):
    """Only for valid native records. Check every nested capture too."""
    if tree.error or root not in tree.operands:
        return None
    wrapper = tree.nodes[root]
    if (wrapper.kind, wrapper.role, wrapper.b, wrapper.c) != ("DERIVATIVE", 0, 0, 0):
        return None
    operand = tree.operands[root]
    if not 0 < operand < root:
        return None
    key = tree.shape(operand), tree.shape(wrapper.a)
    if key not in AT_ZERO:
        return None
    if tree.nodes[operand].kind == "DERIVATIVE" and recover(tree, operand) is None:
        return None
    body = trial.render(replace(tree, root=operand), preserve=False).ascii
    return f"{body} + C", f"{body} + {2 - AT_ZERO[key]}"


# Expected displays for one integration through (0, 2). Non-root derivatives
# still render normally. Unsupported operands can fail before a tree exists.
CASES = {
    "(square of sin) derivative": ("sin(x)^2 + C", "sin(x)^2 + 2"),
    "square derivative of sin": None,
    "square of sin derivative": None,
    "sin derivative": ("sin(x) + C", "sin(x) + 2"),
    "(1 bind circle) derivative": ("sin(x) + C", "sin(x) + 2"),
    "square derivative": ("x^2 + C", "x^2 + 2"),
    "square derivative derivative": ("(2 * x) + C", "(2 * x) + 2"),
    "increment derivative": ("(x + 1) + C", "(x + 1) + 1"),
    "decrement derivative": ("(x - 1) + C", "(x - 1) + 3"),
    "double derivative": None,
    "(7 bind circle) derivative": None,
    "(square divide sin) derivative": None,
    "(3 bind circle) derivative": None,
}


def compare(probe, kinds):
    trees = trial.read(probe, kinds, list(CASES))
    print("Real scalar interpretation | generated | family | through (0, 2)")
    for tree in trees:
        result = recover(tree, tree.root)
        assert result == CASES[tree.source], tree.source
        if tree.error:
            assert tree.source in {"(square divide sin) derivative", "(3 bind circle) derivative"}
            assert "derivative does not support" in tree.error
            print(tree.source, "|", tree.error)
            continue
        try:
            generated = trial.render(tree, preserve=False).ascii
        except KeyError:
            assert tree.source == "(7 bind circle) derivative"
            generated = "selector 7 outside notation"
        print(tree.source, generated, *(result or ("declined",)), sep=" | ")
    for tree in trees[:3]:
        assert trial.render(tree, False).ascii == trial.CASES[tree.source][1]
    nested = next(t for t in trees if t.source == "square derivative derivative")
    assert recover(replace(nested, operands={nested.root: nested.operands[nested.root]}),
                   nested.root) is None
    chain = trees[0]
    assert recover(replace(chain, operands={chain.root: chain.nodes[chain.operands[chain.root]].b}),
                   chain.root) is None
    print("Native Float64 witness:", subprocess.check_output([probe], text=True).splitlines()[0])


if __name__ == "__main__":
    if not __debug__ or len(sys.argv) != 2:
        sys.exit("usage: python3 -B trial_ftc.py PATH_TO_MOJJ")
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        compare(work / "probe", trial.prepare(work, Path(sys.argv[1]), None))
