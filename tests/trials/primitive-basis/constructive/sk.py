"""Bracket abstraction and lazy graph reduction for the constructive trial."""

from dataclasses import dataclass
from pathlib import Path

S, K = "S", "K"
IDENTITY = ((S, K), K)
OBSERVATION_LIMIT = 1_000_000


def parse(source):
    """Build a left-associated tree of names and binary applications."""
    stack = []
    term = None
    for token in source.replace("(", " ( ").replace(")", " ) ").split():
        if token == "(":
            stack.append(term)
            term = None
            continue
        if token == ")":
            if term is None or not stack:
                raise ValueError(source)
            term, token = stack.pop(), term
        term = token if term is None else (term, token)
    if stack or term is None:
        raise ValueError(source)
    return term


def occurs(name, tree):
    if isinstance(tree, str):
        return tree == name
    return occurs(name, tree[0]) or occurs(name, tree[1])


def abstract(name, tree):
    """Eliminate one binder, before linking any previously defined names."""
    if tree == name:
        return IDENTITY
    if not occurs(name, tree):
        return (K, tree)
    left, right = tree
    # Eta contraction: f already does exactly what (x -> f x) does.
    if right == name and not occurs(name, left):
        return left
    return ((S, abstract(name, left)), abstract(name, right))


UNREDUCED = object()


@dataclass(slots=True, eq=False)
class App:
    function: object
    argument: object
    reduced: object = UNREDUCED

    def replace(self, value):
        # All future visits follow reduced. Keeping the old application
        # would retain discarded branches and every earlier loop state.
        self.reduced = value
        self.function = self.argument = None
        return value


def apply(term, *args):
    for arg in args:
        term = App(term, arg)
    return term


def definitions(lines):
    """Expose the input and output of abstraction before expanding names."""
    for line in lines:
        line = line.partition("#")[0].strip()
        if not line:
            continue
        signature, body = line.split("=")
        name, *parameters = signature.split()
        if S in parameters or K in parameters or len(set(parameters)) != len(parameters):
            raise ValueError(signature)
        source = tree = parse(body)
        for parameter in reversed(parameters):
            tree = abstract(parameter, tree)
        yield name, parameters, source, tree


def link(tree, words):
    """Build an unreduced graph, sharing references to earlier definitions."""
    if isinstance(tree, str):
        return words[tree]
    return App(link(tree[0], words), link(tree[1], words))


def compile_words(path: Path):
    words = {S: S, K: K}

    for name, _, _, tree in definitions(path.read_text().splitlines()):
        if name in words:
            raise ValueError(name)
        words[name] = link(tree, words)
    return words


def observe(term, *probes, limit=OBSERVATION_LIMIT):
    """Reduce to a probe head, returning its unevaluated arguments.

    Probes are fresh inert symbols introduced only by the output decoder.
    Cache each saturated redex, so both uses of x in S share its work.
    """
    node = apply(term, *probes)
    spine = []
    # A shared call can forward through many earlier calls. Once we
    # reach the end of that chain, redirect its first node there. Never
    # skip an unreduced application or reuse the caller's arguments.
    link = None
    for _ in range(limit):
        if isinstance(node, App) and node.reduced is not UNREDUCED:
            if link is None:
                link = node
            node = node.reduced
            continue
        if link is not None:
            link.reduced = node
            link = None
        if isinstance(node, App):
            spine.append(node)
            node = node.function
        elif node == K and len(spine) >= 2:
            x = spine.pop().argument
            redex = spine.pop()
            node = redex.replace(x)
        elif node == S and len(spine) >= 3:
            f = spine.pop().argument
            g = spine.pop().argument
            redex = spine.pop()
            x = redex.argument
            node = redex.replace(apply(f, x, App(g, x)))
        elif node in probes:
            return node, [app.argument for app in reversed(spine)]
        else:
            raise ValueError("expected an encoded value")
    raise RuntimeError("SK observation exceeded the trial step budget")
