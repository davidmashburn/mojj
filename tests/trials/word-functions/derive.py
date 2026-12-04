"""Derive an ordinary Mojj verb from word definitions, before compiling any arrays."""
import argparse
from dataclasses import dataclass
from functools import partial
from pathlib import Path
import re
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "bin"))
from mojj_prompt import VERB_WORDS


NAME = re.compile(r"[a-zA-Z][a-zA-Z0-9_]*")


@dataclass(frozen=True)
class Apply:
    function: object
    argument: object


@dataclass(frozen=True)
class Of:
    outer: object
    inner: object


def parse(source, names, modifiers):
    tokens = iter(re.findall(r"[a-zA-Z][a-zA-Z0-9_]*|[^\s]", source))
    token = next(tokens, None)

    def advance():
        nonlocal token
        current, token = token, next(tokens, None)
        return current

    def operand():
        if token == "(":
            advance()
            value = expression()
            if advance() != ")":
                raise ValueError("expected closing parenthesis")
        elif token and NAME.fullmatch(token) and token != "of":
            value = advance()
            if value not in names:
                raise ValueError(f"unknown word: {value}")
        else:
            raise ValueError(f"expected a word, got {token!r}")
        while token in modifiers:
            value = Apply(advance(), value)
        return value

    def expression():
        value = operand()
        while token not in (None, ")", "of"):
            value = Apply(value, operand())
        if token == "of":
            advance()
            return Of(value, expression())
        return value

    value = expression()
    if token is not None:
        raise ValueError(f"unexpected {token!r}")
    return value


@dataclass(frozen=True)
class Definition:
    parameters: tuple
    body: object


def read(source):
    definitions = {}
    modifiers = set()
    for number, line in enumerate(source.splitlines(), 1):
        if not line.strip():
            continue
        try:
            left, separator, right = line.partition(" is ")
            words = left.split()
            postfix = words[:1] == ["modifier"]
            if postfix:
                words = words[1:]
            if not separator or not words or not all(NAME.fullmatch(w) for w in words):
                raise ValueError("expected a named definition")
            name, *parameters = words
            if name in definitions or name in VERB_WORDS or {"of", "modifier", "is"}.intersection(words):
                raise ValueError(f"reserved or duplicate definition: {name}")
            if len(set(parameters)) != len(parameters) or postfix and len(parameters) != 1:
                raise ValueError("invalid parameter list")
            names = VERB_WORDS.union(definitions, parameters)
            body = parse(right, names, modifiers.difference(parameters))
            definitions[name] = Definition(tuple(parameters), body)
            if postfix:
                modifiers.add(name)
        except ValueError as exc:
            raise ValueError(f"line {number}: {exc}") from exc
    return definitions


def derive(definitions, entry, *, lazy=False, limit=2000):
    """Evaluate at word-construction time. Native verbs are opaque phrase strings."""
    def evaluate(node, bindings):
        nonlocal limit
        limit -= 1
        if limit < 0:
            raise ValueError("word derivation exceeded its evaluation budget")
        if isinstance(node, Apply):
            function = evaluate(node.function, bindings)
            if not callable(function):
                raise ValueError("expected a word function")
            argument = partial(evaluate, node.argument, bindings)
            if not lazy:
                value = argument()
                argument = lambda: value
            return function(argument)
        if isinstance(node, Of):
            outer = evaluate(node.outer, bindings)
            inner = evaluate(node.inner, bindings)
            if not isinstance(outer, str) or not isinstance(inner, str):
                raise ValueError("of expects two derived verbs")
            if len(outer) + len(inner) > 16000:
                raise ValueError("derived verb exceeds the trial size limit")
            if " " in outer:
                outer = f"({outer})"
            if " " in inner:
                inner = f"({inner})"
            return f"{outer} of {inner}"
        if node in bindings:
            return bindings[node]()
        if node in VERB_WORDS:
            return node
        if node not in definitions:
            raise ValueError(f"unknown word: {node}")
        definition = definitions[node]

        def bind(remaining, local):
            if not remaining:
                return evaluate(definition.body, local)
            name, *rest = remaining
            return lambda argument: bind(rest, {**local, name: argument})

        return bind(definition.parameters, {})

    try:
        result = evaluate(entry, {})
    except RecursionError:
        raise ValueError("word derivation exceeded its call depth") from None
    if not isinstance(result, str):
        raise ValueError("entry still needs a word argument")
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("file", type=Path)
    parser.add_argument("entry")
    parser.add_argument("--apply", metavar="NOUN", help="emit a complete Mojj sentence")
    parser.add_argument("--lazy", action="store_true", help="defer word arguments until used")
    args = parser.parse_args()
    try:
        phrase = derive(read(args.file.read_text()), args.entry, lazy=args.lazy)
        print(phrase if args.apply is None else f"({phrase}) {args.apply}")
    except ValueError as error:
        parser.exit(1, f"{error}\n")
