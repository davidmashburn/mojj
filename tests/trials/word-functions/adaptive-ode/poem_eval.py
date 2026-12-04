"""Evaluate unary recursive definitions and lazy choose; tail calls use no Python stack."""
import re


class EvaluationLimit(RuntimeError):
    pass


def read(source, words, evaluation_limit=1_000_000):
    header = re.compile(r"^([A-Za-z][A-Za-z0-9_]*)\s+([A-Za-z][A-Za-z0-9_]*)\s+is\b", re.M)
    matches = list(header.finditer(source))
    if not matches or source[:matches[0].start()].strip():
        raise ValueError("expected unary definitions")
    definitions = {}
    names = [match[1] for match in matches]
    if len(names) != len(set(names)) or set(names) & (words.keys() | {"choose"}):
        raise ValueError("definitions must have fresh names")
    arity = {**dict.fromkeys(words, 1), **dict.fromkeys(names, 1), "choose": 3}
    for index, match in enumerate(matches):
        name, parameter = match[1], match[2]
        if parameter in arity:
            raise ValueError("parameter must have a fresh name")
        end = matches[index+1].start() if index+1 < len(matches) else len(source)
        tokens = iter(re.findall(r"[A-Za-z][A-Za-z0-9_]*|[^\s]", source[match.end():end]))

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
        definitions[name] = parameter, body
    if "solution" not in definitions:
        raise ValueError("expected a solution definition")

    def run(value):
        remaining = evaluation_limit

        def evaluate(node, parameter, argument):
            nonlocal remaining
            while True:
                remaining -= 1
                if remaining < 0:
                    raise EvaluationLimit("poem evaluation budget exhausted")
                op, children = node
                if op == parameter:
                    return argument
                if op == "choose":
                    predicate, yes, no = children
                    node = yes if evaluate(predicate, parameter, argument) else no
                elif op in definitions:
                    argument = evaluate(children[0], parameter, argument)
                    parameter, node = definitions[op]
                else:
                    return words[op](*(evaluate(child, parameter, argument) for child in children))

        parameter, body = definitions["solution"]
        return evaluate(body, parameter, value)

    return run
