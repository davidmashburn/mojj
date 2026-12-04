"""Read a single recursive word with unary/binary calls and lazy choose."""
import re


def read(source, words):
    tokens = iter(re.findall(r"[A-Za-z]+|[^\s]", source))
    name, parameter, keyword = (next(tokens) for _ in range(3))
    if keyword != "is" or name == parameter or {name, parameter} & (words.keys() | {"choose"}):
        raise ValueError("expected a fresh word and parameter")
    arity = {**dict.fromkeys(words, 1), name: 1, "plus": 2, "minus": 2, "choose": 3}

    def parse():
        word = next(tokens, "")
        if word == "(":
            child = parse()
            if next(tokens, "") != ")":
                raise ValueError("missing close parenthesis")
            return child
        if word == parameter:
            return word, ()
        if word not in arity:
            raise ValueError(f"unknown word {word!r}")
        return word, tuple(parse() for _ in range(arity[word]))

    body = parse()
    if next(tokens, None) is not None:
        raise ValueError("unexpected trailing word")

    def evaluate(node, argument):
        op, children = node
        if op == parameter:
            return argument
        if op == "choose":
            predicate, yes, no = children
            return evaluate(yes if evaluate(predicate, argument) else no, argument)
        if op == name:
            return evaluate(body, evaluate(children[0], argument))
        return words[op](*(evaluate(child, argument) for child in children))

    return lambda value: evaluate(body, value)
