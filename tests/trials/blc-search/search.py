"""Enumerate BLC bodies under a fixed reverse/square/input interface."""
from dataclasses import dataclass
from enum import Enum
from functools import cache
from itertools import product


class Sort(Enum):
    VECTOR = "vector"


# A function type is its argument and result. Bound parameters in this
# experiment can be vectors or unary verbs; functions may return functions.
VECTOR = Sort.VECTOR
UNARY = (VECTOR, VECTOR)
PARAMETERS = (VECTOR, UNARY)


@cache
def bodies(size, depth):
    """All scope-correct BLC bodies of exactly size bits."""
    result = []
    if 2 <= size <= depth + 1:
        index = size - 1
        result.append(("1" * index + "0", index))
    if size >= 4:
        result.extend(("00" + bits, (body,)) for bits, body in bodies(size - 2, depth + 1))
    for left_size in range(2, size - 3):
        for a, left in bodies(left_size, depth):
            for b, right in bodies(size - 2 - left_size, depth):
                result.append(("01" + a + b, (left, right)))
    return result


def types(term, env):
    if isinstance(term, int):
        return {env[term - 1]}
    if len(term) == 1:
        return {(param, result) for param in PARAMETERS
                for result in types(term[0], (param,) + env)}
    left, right = term
    arguments = types(right, env)
    return {t[1] for t in types(left, env) if isinstance(t, tuple) and t[0] in arguments}


def evaluate(term, env):
    if isinstance(term, int):
        return env[term - 1]
    if len(term) == 1:
        return lambda argument: evaluate(term[0], (argument,) + env)
    left, right = term
    return evaluate(left, env)(evaluate(right, env))


@dataclass(frozen=True)
class Effect:
    squares: int = 0
    reversed: bool = False


def square(state):
    return Effect(state.squares + 1, state.reversed)


def reverse(state):
    return Effect(state.squares, not state.reversed)


def render(term, names):
    if isinstance(term, int):
        return names[term - 1]
    if len(term) == 1:
        name = "p" + str(len(names))
        return f"(λ{name}. {render(term[0], (name,) + names)})"
    return f"({render(term[0], names)} {render(term[1], names)})"


LIMIT = 14  # Includes the larger original body, reverse (reverse x).
NAMES = ("x", "square", "reverse")
ENV = (Effect(), square, reverse)


def search():
    winners = {}
    scoped = admitted = 0
    for size in range(2, LIMIT + 1):
        for bits, body in sorted(bodies(size, len(ENV))):
            scoped += 1
            if VECTOR not in types(body, (VECTOR, UNARY, UNARY)):
                continue
            admitted += 1
            effect = evaluate(body, ENV)
            winners.setdefault(effect, (bits, render(body, NAMES)))
    return scoped, admitted, winners


def shortest_chain(target):
    for length in range(3):  # Both original chains have two applications.
        for chain in product((square, reverse), repeat=length):
            effect = Effect()
            for word in chain:
                effect = word(effect)
            if effect == target:
                return " ".join(word.__name__ for word in chain) or "identity"
    raise AssertionError("original chain missing")


def encode(term):
    if isinstance(term, int):
        return "1" * term + "0"
    if len(term) == 1:
        return "00" + encode(term[0])
    return "01" + encode(term[0]) + encode(term[1])


def chain(count, verb, argument):
    for _ in range(count):
        argument = (verb, argument)
    return argument


def factoring_trial(count):
    # Each local lambda adds a binding at index 1, shifting outer indices.
    direct = chain(count, 2, 1)
    candidates = [("direct", direct)]
    for width in range(2, count):
        if count % width == 0:
            block = (chain(width, 3, 1),)  # λy. square^width y
            use = (chain(count // width, 1, 2),)  # λf. f^(count/width) x
            candidates.append((f"block of {width}", (use, block)))
    for _, term in candidates:
        assert VECTOR in types(term, (VECTOR, UNARY, UNARY))
        assert evaluate(term, ENV) == Effect(count)
        # Interpret again with constructors as primitives. Equality here
        # requires the same ordered primitive calls, before array lowering.
        assert evaluate(term, (1, lambda y: (2, y), lambda y: (3, y))) == direct
    name, best = min(candidates, key=lambda pair: len(encode(pair[1])))
    print(f"{count} squares: {6 + len(encode(direct))} -> {6 + len(encode(best))}"
          f" bits, {name}, identical expanded call tree")


if __name__ == "__main__":
    scoped, admitted, winners = search()
    print(f"{scoped} scoped bodies, {admitted} admitted vector bodies")
    for name, primitive_index, target in (("reverse twice", 3, Effect()),
                                          ("square twice", 2, Effect(2))):
        primitive = "1" * primitive_index + "0"
        original = "01" + primitive + "01" + primitive + "10"
        # Fix the same three outer binders for every candidate.
        prefix = "000000"
        bits, term = winners[target]
        assert len(bits) <= len(original) <= LIMIT
        print(f"{name}: {prefix + original} -> {prefix + bits}, "
              f"{6 + len(original)} -> {6 + len(bits)} bits, {term}, "
              f"word search: {shortest_chain(target)}")

    for count in (4, 8, 16):
        factoring_trial(count)
