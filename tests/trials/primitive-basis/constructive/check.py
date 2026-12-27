"""Check closed SK programs against native Mojj results."""

import json
import subprocess
from pathlib import Path

from sk import apply, compile_words, observe

HERE = Path(__file__).resolve().parent
WORDS = compile_words(HERE / "arrays.sk")
TAGS = ("Int", "Float64", "Bool")
OPERATIONS = ("shape", "tally", "ravel", "transpose")


def encode_list(items):
    result = WORDS["nil"]
    for item in reversed(list(items)):
        result = apply(WORDS["cons"], item, result)
    return result


def encode_nat(n):
    return encode_list([WORDS["true"]] * n)


def encode_bit(value):
    return WORDS["true" if value else "false"]


def encode_noun(source):
    tag, dims, atoms = source
    width = 1 if tag == "Bool" else 64
    term = apply(
        WORDS["noun"],
        encode_nat(TAGS.index(tag)),
        encode_list(map(encode_nat, dims)),
        encode_list(
            encode_list(encode_bit((atom >> i) & 1) for i in range(width))
            for atom in atoms
        ),
    )
    if decode_noun(term) != source:
        raise AssertionError(("noun round trip", source))
    return term


def decode_bit(term):
    yes, no = object(), object()
    choice, args = observe(term, yes, no)
    if args:
        raise ValueError("malformed bit")
    return choice is yes


def items(term):
    empty, step = object(), object()
    while True:
        choice, args = observe(term, empty, step)
        if choice is empty:
            if args:
                raise ValueError("malformed empty list")
            return
        head, term = args
        yield head


def decode_nat(term):
    n = 0
    for bit in items(term):
        if not decode_bit(bit):
            raise ValueError("malformed unary natural")
        n += 1
    return n


def decode_noun(term):
    _, (tag, dims, atoms) = observe(term, object())
    dtype = TAGS[decode_nat(tag)]
    result = []
    for atom in items(atoms):
        bits = list(map(decode_bit, items(atom)))
        if len(bits) != (1 if dtype == "Bool" else 64):
            raise ValueError("wrong atom width")
        result.append(sum(bit << i for i, bit in enumerate(bits)))
    return dtype, list(map(decode_nat, items(dims))), result


def read_noun(line):
    tag, dims, bits = line.split("|")
    return tag, json.loads(dims), json.loads(bits)


def main():
    for a in (False, True):
        for b in (False, True):
            term = apply(WORDS["nand"], encode_bit(a), encode_bit(b))
            if decode_bit(term) != (not (a and b)):
                raise AssertionError((a, b))

    output = subprocess.check_output(
        ["mojo", "run", "--fp-mode", "contract=off", "-I", "src", HERE / "oracle.mojo"],
        text=True,
    )
    structural, rest = output.split("increment\n")
    increments, reshapes = rest.split("reshape\n")
    rows = iter(structural.splitlines())
    shapes = {tag: set() for tag in TAGS}
    for row in rows:
        source = read_noun(row)
        tag, dims, _ = source
        if tuple(dims) in shapes[tag]:
            raise AssertionError(("duplicate source", tag, dims))
        shapes[tag].add(tuple(dims))
        term = encode_noun(source)
        for name in OPERATIONS:
            actual = decode_noun(apply(WORDS[name], term))
            expected = read_noun(next(rows))
            if actual != expected:
                raise AssertionError((name, source, actual, expected))
    if any(len(group) != 43 or group != shapes[TAGS[0]] for group in shapes.values()):
        raise AssertionError("expected the same 43 distinct shapes for each dtype")
    count = sum(map(len, shapes.values()))

    rows = iter(increments.splitlines())
    checks = rejected = 0
    for row in rows:
        source = read_noun(row)
        term = apply(WORDS["increment"], encode_noun(source))
        actual = list(map(decode_noun, items(term)))
        result = next(rows)
        expected = [] if result == "overflow" else [read_noun(result)]
        if actual != expected:
            raise AssertionError(("increment", source, actual, expected))
        checks += 1
        rejected += not actual
    if (checks, rejected) != (67, 2):
        raise AssertionError((checks, rejected))
    rows = iter(reshapes.splitlines())
    reshape_checks = reshape_rejected = 0
    for row in rows:
        target = read_noun(row)
        source = read_noun(next(rows))
        result = next(rows)
        expected = [] if result == "domain" else [read_noun(result)]
        actual = list(map(decode_noun, items(apply(
            WORDS["reshape"], encode_noun(target), encode_noun(source)
        ))))
        if actual != expected:
            raise AssertionError(("reshape", target, source, actual, expected))
        reshape_checks += 1
        reshape_rejected += not actual
    if (reshape_checks, reshape_rejected) != (75, 29):
        raise AssertionError((reshape_checks, reshape_rejected))
    # These left arguments lie outside this trial's deliberately narrow domain.
    for target in (("Bool", [1], [1]), ("Float64", [1], [0]),
                   ("Int", [], [1]), ("Int", [1, 1], [1])):
        if list(items(apply(WORDS["reshape"], encode_noun(target),
                            encode_noun(("Int", [1], [7]))))):
            raise AssertionError(("reshape domain", target))
    print(
        f"SK: 4 NAND cases, {count * len(OPERATIONS)} structural comparisons,"
        f" {checks} increments ({rejected} rejected),"
        f" {reshape_checks} reshapes ({reshape_rejected} rejected),"
        " 4 reshape domain exclusions passed"
    )


if __name__ == "__main__":
    main()
