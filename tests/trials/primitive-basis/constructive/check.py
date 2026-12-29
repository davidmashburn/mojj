"""Check closed SK programs against native Mojj results."""

import json
import subprocess
from itertools import product, zip_longest
from pathlib import Path

from sk import OBSERVATION_LIMIT, apply, compile_words, observe

HERE = Path(__file__).resolve().parent
WORDS = compile_words(HERE / "arrays.sk")
TAGS = ("Int", "Float64", "Bool")
OPERATIONS = ("shape", "tally", "ravel", "transpose", "itemize", "table")
ITEM_OPERATIONS = ("reverseItems", "headItem", "tailItem", "beheadItems", "curtailItems")
STRUCTURAL_SHAPES = (
    (), *(dims for rank in range(1, 4) for dims in product(range(3), repeat=rank)),
    (2, 3), (2, 1, 3, 2), (1, 2, 0, 3, 1),
)
# Raw atom patterns: signed zero, both NaN classes/signs, infinities,
# subnormal/normal boundaries, and mixed bit patterns.
STRUCTURAL_BITS = (
    0x8000000000000000, 0x7FF0000000000001, 0x7FF8000000000042,
    0xFFF8000000000042, 0xFFFFFFFFFFFFFFFF, 0x0000000000000001,
    0x7FEFFFFFFFFFFFFF, 0x0010000000000000, 0x0123456789ABCDEF,
    0xFEDCBA9876543210, 0x7FF0000000000000, 0xFFF0000000000000,
)
INT_MIN, INT_MAX = -(1 << 63), (1 << 63) - 1
INT_MASK = (1 << 64) - 1
BOUNDARY = (INT_MIN, INT_MIN + 1, -2, -1, 0, 1, 2, INT_MAX - 1, INT_MAX)
SCALAR_EXCLUDED = (("Bool", [], [1]), ("Float64", [], [0]),
                   ("Int", [1], [1]), ("Int", [1, 1], [1]),
                   ("Int", [0], []))


def subtraction_pairs():
    for left in BOUNDARY:
        for right in BOUNDARY:
            yield left, right
    for k in range(2, 63):
        power = 1 << k
        yield from ((power, 1), (0, power), (-power, 1), (-1, power - 1))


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


def items(term, *, first_limit=OBSERVATION_LIMIT):
    empty, step = object(), object()
    while True:
        choice, args = observe(term, empty, step, limit=first_limit)
        first_limit = OBSERVATION_LIMIT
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


def structural_sources():
    for dims in STRUCTURAL_SHAPES:
        size = 1
        for dim in dims:
            size *= dim
        for tag in TAGS:
            atoms = ([int(i % 3 == 0) for i in range(size)] if tag == "Bool"
                     else [STRUCTURAL_BITS[i % len(STRUCTURAL_BITS)] for i in range(size)])
            yield tag, list(dims), atoms


def check_structural(output):
    rows = iter(output.splitlines())
    sources = {(tag, tuple(dims)): atoms for tag, dims, atoms in structural_sources()}
    count = 0
    for row in rows:
        source = read_noun(row)
        tag, dims, atoms = source
        expected_atoms = sources.pop((tag, tuple(dims)), None)
        if atoms != expected_atoms:
            raise AssertionError(("structural fixture or duplicate", source, expected_atoms))
        term = encode_noun(source)
        for name in OPERATIONS:
            actual = decode_noun(apply(WORDS[name], term))
            expected = read_noun(next(rows))
            if actual != expected:
                raise AssertionError((name, source, actual, expected))
            if name == "ravel":
                raveled = actual
        actual = decode_noun(apply(WORDS["ravel"], apply(WORDS["itemize"], term)))
        expected = read_noun(next(rows))
        if actual != expected or actual != raveled:
            raise AssertionError(("ravel itemize", source, actual, expected, raveled))
        for name in ITEM_OPERATIONS:
            actual = list(map(decode_noun, items(apply(WORDS[name], term))))
            expected = [read_noun(next(rows))]
            if actual != expected:
                raise AssertionError((name, source, actual, expected))
        count += 1
    if sources:
        raise AssertionError(("missing structural fixtures", tuple(sources)))
    return count


def check_arithmetic(additions, sums):
    # Assert fixture identities as well as totals: duplicates cannot stand in
    # for a missed carry position, boundary operand, or fold-order witness.
    expected_additions = {(a & INT_MASK, b & INT_MASK)
                          for a in BOUNDARY for b in BOUNDARY}
    for k in range(2, 63):
        for a, b in (((1 << k) - 1, 1), (1, (1 << k) - 1),
                     (-(1 << k), -1), (-1, -(1 << k))):
            expected_additions.add((a & INT_MASK, b & INT_MASK))
    seen_additions = set()
    rows = iter(additions.splitlines())
    add_rejected = 0
    for row in rows:
        left, right = read_noun(row), read_noun(next(rows))
        if any(tag != "Int" or dims or len(atoms) != 1
               for tag, dims, atoms in (left, right)):
            raise AssertionError(("add fixture domain", left, right))
        pair = (left[2][0], right[2][0])
        if pair in seen_additions:
            raise AssertionError(("duplicate addition", pair))
        seen_additions.add(pair)
        result = next(rows)
        expected = [] if result == "overflow" else [read_noun(result)]
        actual = list(map(decode_noun, items(apply(
            WORDS["add"], encode_noun(left), encode_noun(right)
        ))))
        if actual != expected:
            raise AssertionError(("add", left, right, actual, expected))
        add_rejected += not actual
    if (seen_additions != expected_additions
            or (len(seen_additions), add_rejected) != (325, 20)):
        raise AssertionError(("addition coverage", len(seen_additions), add_rejected))

    expected_sums = {(), *((a,) for a in BOUNDARY),
                     *((a, b) for a in BOUNDARY for b in BOUNDARY)}
    expected_sums.update(((2, -3, 4, 1), (5, -2, -3), (0, 0, 0),
                          (INT_MAX, 1, -1), (-1, INT_MAX, 1),
                          (INT_MIN, -1, 1), (1, INT_MIN, -1),
                          (INT_MAX, INT_MAX, -INT_MAX),
                          (-INT_MAX, INT_MAX, INT_MAX),
                          (1, -1, 1, 0, 2, -2, INT_MAX - 1, 0),
                          (1, -1, 1, 0, 2, -2, INT_MAX, 0)))
    expected_sums = {tuple(atom & INT_MASK for atom in case)
                     for case in expected_sums}
    seen_sums = set()
    rows = iter(sums.splitlines())
    sum_rejected = 0
    for row in rows:
        source = read_noun(row)
        tag, dims, atoms = source
        if tag != "Int" or dims != [len(atoms)] or tuple(atoms) in seen_sums:
            raise AssertionError(("sum fixture domain or duplicate", source))
        seen_sums.add(tuple(atoms))
        result = next(rows)
        expected = [] if result == "overflow" else [read_noun(result)]
        actual = list(map(decode_noun, items(apply(WORDS["sum"], encode_noun(source)))))
        if actual != expected:
            raise AssertionError(("sum", source, actual, expected))
        sum_rejected += not actual
    if seen_sums != expected_sums or (len(seen_sums), sum_rejected) != (102, 24):
        raise AssertionError(("sum coverage", len(seen_sums), sum_rejected))

    scalar = encode_noun(("Int", [], [7]))
    for source in SCALAR_EXCLUDED:
        other = encode_noun(source)
        for left, right in ((scalar, other), (other, scalar)):
            if list(items(apply(WORDS["add"], left, right))):
                raise AssertionError(("add domain", source))
    sum_excluded = (("Bool", [1], [1]), ("Float64", [1], [0]),
                    ("Bool", [0], []), ("Float64", [0], []),
                    ("Int", [], [1]), ("Int", [1, 1], [1]),
                    ("Int", [0, 2], []))
    for source in sum_excluded:
        if list(items(apply(WORDS["sum"], encode_noun(source)))):
            raise AssertionError(("sum domain", source))
    return len(seen_additions), add_rejected, len(seen_sums), sum_rejected


# Checked multiplication must inspect the high half of a 128-bit result
# before it can emit even the first constructor of its optional result.
PRODUCT_LIMIT = 24 * OBSERVATION_LIMIT


def multiply_pairs():
    yield from product(BOUNDARY, repeat=2)
    for n in (3037000499, 3037000500):
        yield n, n
        yield -n, n
    for n in (1 << 31, -(1 << 31)):
        yield n, 1 << 32
        yield 1 << 32, n
    # The final multiplier makes a transition at every bit.
    yield 1, 0x5555555555555555
    yield 3, 0x5555555555555555


def check_multiplication(output):
    rows = iter(output.splitlines())
    rejected = count = 0
    for x, y in multiply_pairs():
        left, right = read_noun(next(rows)), read_noun(next(rows))
        if (left, right) != (("Int", [], [x & INT_MASK]), ("Int", [], [y & INT_MASK])):
            raise AssertionError(("multiply fixture", x, y, left, right))
        result = next(rows)
        expected = [] if result == "overflow" else [read_noun(result)]
        term = apply(WORDS["multiply"], encode_noun(left), encode_noun(right))
        actual = list(map(decode_noun, items(term, first_limit=PRODUCT_LIMIT)))
        if actual != expected:
            raise AssertionError(("multiply", x, y, actual, expected))
        rejected += not actual
        count += 1
    if next(rows, None) is not None:
        raise AssertionError("extra multiplication fixtures")

    scalar = encode_noun(("Int", [], [7]))
    for source in SCALAR_EXCLUDED:
        other = encode_noun(source)
        for left, right in ((scalar, other), (other, scalar)):
            if list(items(apply(WORDS["multiply"], left, right))):
                raise AssertionError(("multiply domain", source))
    if (count, rejected) != (91, 39):
        raise AssertionError(("multiply coverage", count, rejected))
    return count, rejected


def check_subtraction(subtractions, negations, decrements):
    expected_pairs = {(a & INT_MASK, b & INT_MASK)
                      for a, b in subtraction_pairs()}
    expected_unary = {value & INT_MASK for value in BOUNDARY}
    expected_unary.update(value & INT_MASK for k in range(2, 63)
                          for value in (1 << k, -(1 << k)))
    results = []
    for name, output, expected_cases, arity in (
        ("subtract", subtractions, expected_pairs, 2),
        ("negate", negations, expected_unary, 1),
        ("decrement", decrements, expected_unary, 1),
    ):
        seen = set()
        rejected = 0
        rows = iter(output.splitlines())
        for row in rows:
            sources = [read_noun(row)]
            if arity == 2:
                sources.append(read_noun(next(rows)))
            if any(tag != "Int" or dims or len(atoms) != 1
                   for tag, dims, atoms in sources):
                raise AssertionError((name, "fixture domain", sources))
            case = tuple(source[2][0] for source in sources)
            if arity == 1:
                case = case[0]
            if case in seen:
                raise AssertionError((name, "duplicate fixture", case))
            seen.add(case)
            result = next(rows)
            expected = [] if result == "overflow" else [read_noun(result)]
            actual = list(map(decode_noun, items(apply(
                WORDS[name], *map(encode_noun, sources)
            ))))
            if actual != expected:
                raise AssertionError((name, sources, actual, expected))
            rejected += not actual
        counts = (325, 20) if arity == 2 else (131, 1)
        if seen != expected_cases or (len(seen), rejected) != counts:
            raise AssertionError((name, "coverage", len(seen), rejected))
        results.extend((len(seen), rejected))

    scalar = encode_noun(("Int", [], [7]))
    for source in SCALAR_EXCLUDED:
        other = encode_noun(source)
        for left, right in ((scalar, other), (other, scalar)):
            if list(items(apply(WORDS["subtract"], left, right))):
                raise AssertionError(("subtract domain", source))
        for name in ("negate", "decrement"):
            if list(items(apply(WORDS[name], other))):
                raise AssertionError((name, "domain", source))
    return results


ORDER_WORDS = ("less", "greater", "lessEqual", "greaterEqual", "unequal", "equal",
               "minimum", "maximum")
NUMPY_INT_WORDS = ("numpyCumsum", "numpySum", "numpyDiff")
NUMPY_BOOL_WORDS = ("numpyDiff", "numpyAny", "numpyAll", "numpyCountNonzero")
NUMPY_PRODUCT_WORDS = ("numpyCumprod", "numpyProd")
# Products cost more reductions than sums. Keep an independent, bounded set
# instead of multiplying every case in the larger Int64 carry-chain sweep.
NUMPY_PRODUCT_CASES = (
    (), (0,), (1,), (-1,), (INT_MIN,), (INT_MAX,),
    (2, -3, 4, 1), (-2, -3, -4), (3, -5, 0, -7), (0, INT_MIN, INT_MAX),
    (-1, -1), (-1, INT_MIN), (INT_MIN, -1), (INT_MIN, 2),
    (2, INT_MAX), (INT_MAX, 2), (1 << 32, 1 << 32),
    ((1 << 32) - 1, (1 << 32) + 1), (3, 1 << 62), (1 << 62, 3),
    (INT_MIN, -1, -1), (INT_MAX, INT_MAX),
    (INT_MAX, INT_MAX, 2),
)
FLOAT64_CLASSIFIERS = ("numpyIsinf", "numpyIsnan", "numpySignbit", "numpyIsfinite",
                       "numpyIsposinf", "numpyIsneginf", "numpyLogicalNot")
FLOAT64_TRANSFORMS = ("numpyAbsolute", "numpyNegative", "numpySign", "numpyImag", "numpyNanToNum")
FLOAT64_WORDS = FLOAT64_CLASSIFIERS + FLOAT64_TRANSFORMS
NEXTAFTER = "numpyNextafter"
FLOAT64_DYAD_WORDS = ("numpyMinimum", "numpyMaximum", "numpyCopysign", "numpyHeaviside", NEXTAFTER)
# These are unsigned UInt64 serializations of raw IEEE binary64 patterns.
# Bit 63 retains the Float64 sign; atoms are never converted numerically to Int.
FLOAT64_SIGN = 1 << 63
FLOAT64_EXPONENT = 0x7ff0000000000000
FLOAT64_MAGNITUDES = (
    0, 0x000fffffffffffff, 0x0010000000000001,
    0x3fefffffffffffff, 0x3ff8000000000000, 0x3ff0000000000001,
    0x7fefffffffffffff, FLOAT64_EXPONENT, 0x7ff8000000000001,
    0x7ff923456789abcd, 0x7ff123456789abcd, 0x7fffffffffffffff,
) + tuple(1 << bit for bit in range(52)) + tuple(
    1 << (52 + bit) for bit in range(11)
) + tuple(FLOAT64_EXPONENT ^ (1 << (52 + bit)) for bit in range(11)) + tuple(
    FLOAT64_EXPONENT | (1 << bit) for bit in range(52)
)
FLOAT64_SHAPED_BITS = (
    0, FLOAT64_SIGN, 1, FLOAT64_SIGN | 1,
    0x000fffffffffffff, 0x8010000000000000,
    0x3ff0000000000000, 0xbff0000000000000,
    0x7fefffffffffffff, 0xffefffffffffffff,
    FLOAT64_EXPONENT, FLOAT64_SIGN | FLOAT64_EXPONENT,
    0x7ff0000000000001, 0xfff8000000000000,
    0x7ff8000000000001, 0xfff123456789abcd,
)
FLOAT64_SHAPES = ((0,), (0, 2), (2, 0, 3), (2, 3, 0), (1,), (1, 1),
                  (16,), (2, 3), (2, 1, 3), (2, 2, 2), (2, 3, 2, 1), (2, 2, 2, 2))
FLOAT64_DYAD_MAGNITUDES = (
    0, 1, 0x000fffffffffffff, 0x0010000000000000,
    0x3ff0000000000000, 0x3ff0000000000001, 0x7fefffffffffffff,
    FLOAT64_EXPONENT, 0x7ff8000000000001, 0x7ff923456789abcd,
    0x7ff123456789abcd,
)


def check_order(output):
    expected_pairs = {(a & INT_MASK, b & INT_MASK)
                      for a, b in subtraction_pairs()}
    seen = set()
    rows = iter(output.splitlines())
    for row in rows:
        left, right = read_noun(row), read_noun(next(rows))
        if any(tag != "Int" or dims or len(atoms) != 1
               for tag, dims, atoms in (left, right)):
            raise AssertionError(("order fixture domain", left, right))
        pair = (left[2][0], right[2][0])
        if pair in seen:
            raise AssertionError(("duplicate order fixture", pair))
        seen.add(pair)
        x, y = encode_noun(left), encode_noun(right)
        for name in ORDER_WORDS:
            expected = [read_noun(next(rows))]
            actual = list(map(decode_noun, items(apply(WORDS[name], x, y))))
            if actual != expected:
                raise AssertionError((name, left, right, actual, expected))
    if seen != expected_pairs or len(seen) != 325:
        raise AssertionError(("order coverage", len(seen)))
    scalar = encode_noun(("Int", [], [7]))
    for source in SCALAR_EXCLUDED:
        other = encode_noun(source)
        for left, right in ((scalar, other), (other, scalar)):
            for name in ORDER_WORDS:
                if list(items(apply(WORDS[name], left, right))):
                    raise AssertionError((name, "domain", source))
    return len(seen)


def numpy_int_cases():
    yield ()
    for left in BOUNDARY:
        yield (left,)
        for right in BOUNDARY:
            yield left, right
    yield from ((2, -3, 4, 1), (5, -2, -3), (0, 0, 0),
                (INT_MAX, 1, -1), (-1, INT_MAX, 1),
                (INT_MIN, -1, 1), (1, INT_MIN, -1),
                (INT_MAX, INT_MAX, -INT_MAX),
                (-INT_MAX, INT_MAX, INT_MAX),
                (1, -1, 1, 0, 2, -2, INT_MAX - 1, 0),
                (1, -1, 1, 0, 2, -2, INT_MAX, 0), (1, 4, -2, 5))
    for k in range(2, 63):
        power = 1 << k
        yield power - 1, 1, -power
        yield -power, -1, power


def check_numpy_cases(output, names, dtype, cases):
    expected_cases = {tuple(atom & INT_MASK for atom in case) for case in cases}
    seen = set()
    rows = iter(output.splitlines())
    for row in rows:
        source = read_noun(row)
        tag, dims, atoms = source
        case = tuple(atoms)
        if tag != dtype or dims != [len(atoms)] or case in seen:
            raise AssertionError(("NumPy fixture domain or duplicate", source))
        seen.add(case)
        encoded = encode_noun(source)
        for name in names:
            expected = [read_noun(next(rows))]
            actual = list(map(decode_noun, items(apply(WORDS[name], encoded))))
            if actual != expected:
                raise AssertionError((name, source, actual, expected))
    if seen != expected_cases:
        raise AssertionError(("NumPy coverage", dtype, len(seen), len(expected_cases)))
    return len(seen)


def check_numpy_vectors(int_output, bool_output, product_output):
    int_count = check_numpy_cases(int_output, NUMPY_INT_WORDS, "Int", numpy_int_cases())
    bool_cases = [case for length in range(6) for case in product((0, 1), repeat=length)]
    bool_cases.extend(((0,) * 16, (1,) * 15, (1,) * 16, (1, 0, 1, 0, 1, 0, 1, 0, 1)))
    bool_count = check_numpy_cases(bool_output, NUMPY_BOOL_WORDS, "Bool", bool_cases)
    product_count = check_numpy_cases(
        product_output, NUMPY_PRODUCT_WORDS, "Int", NUMPY_PRODUCT_CASES
    )

    # Rank and dtype exclusions are deliberate trial boundaries, rather than
    # errors asserted against the broader public native operations.
    float_excluded = (("Float64", [], [0]), ("Float64", [0], []),
                      ("Float64", [1], [0]), ("Float64", [1, 1], [0]))
    int_rank_excluded = (("Int", [], [7]), ("Int", [1, 1], [7]),
                         ("Int", [0, 2], []))
    bool_rank_excluded = (("Bool", [], [1]), ("Bool", [1, 1], [1]),
                          ("Bool", [0, 2], []))
    int_excluded = int_rank_excluded + float_excluded + bool_rank_excluded + (
        ("Bool", [0], []), ("Bool", [1], [1]),
    )
    bool_excluded = bool_rank_excluded + float_excluded + int_rank_excluded + (
        ("Int", [0], []), ("Int", [1], [7]),
    )
    groups = ((NUMPY_INT_WORDS[:2] + NUMPY_PRODUCT_WORDS, int_excluded),
              (NUMPY_BOOL_WORDS[1:], bool_excluded),
              (("numpyDiff",), int_rank_excluded + bool_rank_excluded + float_excluded))
    exclusions = 0
    for names, sources in groups:
        for source in sources:
            encoded = encode_noun(source)
            for name in names:
                if list(items(apply(WORDS[name], encoded))):
                    raise AssertionError((name, "domain", source))
                exclusions += 1
    return int_count, bool_count, product_count, exclusions


def float64_cases():
    for magnitude in FLOAT64_MAGNITUDES:
        for sign in (0, FLOAT64_SIGN):
            yield "Float64", [], [magnitude | sign]
    for dims in FLOAT64_SHAPES:
        size = 1
        for extent in dims:
            size *= extent
        yield "Float64", list(dims), list(FLOAT64_SHAPED_BITS[:size])


def check_float64(output):
    expected_cases = {(tuple(dims), tuple(atoms))
                      for _, dims, atoms in float64_cases()}
    if len(FLOAT64_MAGNITUDES) != 138 or len(expected_cases) != 288:
        raise AssertionError("binary64 fixture count or uniqueness")
    seen = set()
    rows = iter(output.splitlines())
    for row in rows:
        source = read_noun(row)
        tag, dims, atoms = source
        case = tuple(dims), tuple(atoms)
        if tag != "Float64" or case not in expected_cases or case in seen:
            raise AssertionError(("binary64 fixture domain or duplicate", source))
        seen.add(case)
        encoded = encode_noun(source)
        for name in FLOAT64_WORDS:
            expected = [read_noun(next(rows))]
            actual = list(map(decode_noun, items(apply(WORDS[name], encoded))))
            if actual != expected:
                raise AssertionError((name, source, actual, expected))
    if seen != expected_cases:
        raise AssertionError(("binary64 coverage", len(seen), len(expected_cases)))

    # Native words accept other dtypes too. Only Float64 is claimed here.
    excluded = (("Int", [], [INT_MIN & INT_MASK]), ("Int", [1], [INT_MAX]),
                ("Int", [1, 1], [INT_MASK]), ("Int", [0], []),
                ("Int", [2, 0, 3], []), ("Bool", [], [1]),
                ("Bool", [1], [0]), ("Bool", [1, 1], [1]),
                ("Bool", [0], []), ("Bool", [2, 0, 3], []))
    for source in excluded:
        encoded = encode_noun(source)
        for name in FLOAT64_WORDS:
            if list(items(apply(WORDS[name], encoded))):
                raise AssertionError((name, "domain", source))
    return len(seen), len(excluded) * len(FLOAT64_WORDS)


ROUNDING_WORDS = ("numpyTrunc", "numpyFloor", "numpyCeil", "numpyRint")


def rounding_cases():
    magnitudes = (
        0, 1, 0x000fffffffffffff, 0x0010000000000000,
        0x3fdfffffffffffff, 0x3fe0000000000000, 0x3fe0000000000001,
        0x3fefffffffffffff, 0x3ff0000000000000, 0x3ff0000000000001,
        0x3ff7ffffffffffff, 0x3ff8000000000001, 0x3fffffffffffffff,
        0x400bffffffffffff, 0x400c000000000000, 0x432fffffffffffff,
        0x4330000000000000, 0x4330000000000001, 0x7fefffffffffffff,
    ) + tuple(((1074 - bit) << 52) | (1 << bit) for bit in range(52))
    for magnitude in magnitudes:
        for sign in (0, FLOAT64_SIGN):
            yield "Float64", [], [magnitude | sign]
    mixed = [0xbfe0000000000000, 0x3ff8000000000000, 0xc004000000000000,
             0x400a000000000000, 0xc00e000000000000, 0]
    yield "Float64", [6], mixed
    yield "Float64", [2, 1, 3], mixed
    yield "Float64", [2, 0, 3], []


def check_rounding(output):
    rows = iter(output.splitlines())
    seen = set()
    for source in rounding_cases():
        key = tuple(source[1]), tuple(source[2])
        if key in seen or read_noun(next(rows)) != source:
            raise AssertionError(("rounding fixture or duplicate", source))
        seen.add(key)
        encoded = encode_noun(source)
        for name in ROUNDING_WORDS:
            expected = [read_noun(next(rows))]
            actual = list(map(decode_noun, items(apply(WORDS[name], encoded))))
            if actual != expected:
                raise AssertionError((name, source, actual, expected))
    if len(seen) != 145 or next(rows, None) is not None:
        raise AssertionError("rounding fixture coverage")
    excluded = (("Int", [], [1]), ("Bool", [0], []),
                ("Float64", [], [FLOAT64_EXPONENT]),
                ("Float64", [], [FLOAT64_SIGN | FLOAT64_EXPONENT]),
                ("Float64", [2], [0, FLOAT64_EXPONENT | 1]),
                ("Float64", [1, 2], [FLOAT64_EXPONENT | (1 << 51), 0]))
    for source in excluded:
        encoded = encode_noun(source)
        for name in ROUNDING_WORDS:
            if list(items(apply(WORDS[name], encoded))):
                raise AssertionError((name, "domain", source))
    return len(seen), len(excluded) * len(ROUNDING_WORDS)


def float64_dyad_cases():
    boundary = tuple(magnitude | sign for magnitude in FLOAT64_DYAD_MAGNITUDES
                     for sign in (0, FLOAT64_SIGN))
    for left in boundary:
        for right in boundary:
            yield ("Float64", [], [left]), ("Float64", [], [right])
    # Adjacent raw magnitudes exercise every ordering bit, in both directions
    # and signs. Bit 52's subnormal/normal boundary is already in the cross product.
    for bit in range(1, 63):
        if bit == 52:
            continue
        for sign in (0, FLOAT64_SIGN):
            left, right = ((1 << bit) - 1) | sign, (1 << bit) | sign
            yield ("Float64", [], [left]), ("Float64", [], [right])
            yield ("Float64", [], [right]), ("Float64", [], [left])
    for dims in FLOAT64_SHAPES:
        size = 1
        for extent in dims:
            size *= extent
        left = "Float64", list(dims), list(FLOAT64_SHAPED_BITS[:size])
        right = "Float64", list(dims), list(reversed(FLOAT64_SHAPED_BITS))[:size]
        yield left, right
        if size:
            yield right, left


def nextafter_results(noun):
    # The C function may select either NaN payload. Preserve every non-NaN bit
    # (including the sign of zero) and distinguish quiet from signaling NaNs.
    tag, dims, bits = noun
    quiet = FLOAT64_EXPONENT | (1 << 51)
    return tag, dims, [quiet if x & quiet == quiet else x for x in bits]


def check_float64_dyads(output):
    def identity(source):
        tag, dims, atoms = source
        return tag, tuple(dims), tuple(atoms)

    expected_cases = {tuple(map(identity, pair)) for pair in float64_dyad_cases()}
    if len(expected_cases) != 748:
        raise AssertionError(("binary64 dyad fixture count or uniqueness", len(expected_cases)))
    seen = set()
    rows = iter(output.splitlines())
    for row in rows:
        left, right = read_noun(row), read_noun(next(rows))
        case = tuple(map(identity, (left, right)))
        if case not in expected_cases or case in seen:
            raise AssertionError(("binary64 dyad fixture domain or duplicate", left, right))
        seen.add(case)
        x, y = encode_noun(left), encode_noun(right)
        for name in FLOAT64_DYAD_WORDS:
            expected = [read_noun(next(rows))]
            actual = list(map(decode_noun, items(apply(WORDS[name], x, y))))
            if name == NEXTAFTER:
                expected = list(map(nextafter_results, expected))
                actual = list(map(nextafter_results, actual))
            if actual != expected:
                raise AssertionError((name, left, right, actual, expected))
    if seen != expected_cases:
        raise AssertionError(("binary64 dyad coverage", len(seen), len(expected_cases)))

    # Restrict both arguments to Float64 and exactly equal dimensions. Native
    # broadcasting and mixed-dtype behavior are deliberately not compared here.
    excluded = (("Int", [], [INT_MIN & INT_MASK]), ("Int", [1], [INT_MAX]),
                ("Int", [1, 1], [INT_MASK]), ("Int", [0], []),
                ("Int", [2, 0, 3], []), ("Bool", [], [1]),
                ("Bool", [1], [0]), ("Bool", [1, 1], [1]),
                ("Bool", [0], []), ("Bool", [2, 0, 3], []))
    excluded_pairs = []
    for source in excluded:
        other = "Float64", source[1], [0] * len(source[2])
        excluded_pairs.extend(((source, other), (other, source)))
    for left, right in (
        (([], [0]), ([1], [0])),
        (([1], [0]), ([1, 1], [0])),
        (([0], []), ([0, 2], [])),
        (([2], [0, 0]), ([1], [0])),
        (([2, 0, 3], []), ([2, 0, 4], [])),
        (([2, 3], [0] * 6), ([3, 2], [0] * 6)),
    ):
        x, y = ("Float64", *left), ("Float64", *right)
        excluded_pairs.extend(((x, y), (y, x)))
    for left, right in excluded_pairs:
        x, y = encode_noun(left), encode_noun(right)
        for name in FLOAT64_DYAD_WORDS:
            if list(items(apply(WORDS[name], x, y))):
                raise AssertionError((name, "domain", left, right))
    return len(seen), len(excluded_pairs) * len(FLOAT64_DYAD_WORDS)


BROADCAST_SHAPES = ((), (0,), (1,), (2,), (3,), (0, 1), (1, 3), (2, 1),
                    (2, 3), (2, 0, 3), (2, 1, 3), (1, 2, 1))
BROADCAST_WORDS = tuple(word.replace("numpy", "numpyBroadcast", 1) for word in FLOAT64_DYAD_WORDS)


def broadcast_shape(left, right):
    result = []
    for x, y in zip_longest(reversed(left), reversed(right), fillvalue=1):
        if x != y and x != 1 and y != 1:
            return None
        result.append(y if x == 1 else x)
    return result[::-1]


def check_broadcast(output):
    shapes = [xs for rank in range(4) for xs in product(range(3), repeat=rank)]
    for left, right in product(shapes, repeat=2):
        args = [encode_list(map(encode_nat, dims)) for dims in (left, right)]
        result = apply(WORDS["broadcastShape"], *args)
        actual = [list(map(decode_nat, items(dims))) for dims in items(result)]
        shape = broadcast_shape(left, right)
        if actual != ([] if shape is None else [shape]):
            raise AssertionError(("broadcast shape", left, right, actual, shape))

    rows = iter(output.splitlines())
    valid = rejected = 0
    for xd, yd in product(BROADCAST_SHAPES, repeat=2):
        left, right = read_noun(next(rows)), read_noun(next(rows))
        if left[:2] != ("Float64", list(xd)) or right[:2] != ("Float64", list(yd)):
            raise AssertionError(("broadcast fixtures", xd, yd, left, right))
        x, y = encode_noun(left), encode_noun(right)
        shape = broadcast_shape(xd, yd)
        if shape is None:
            if next(rows) != "incompatible":
                raise AssertionError(("accepted incompatible pair", xd, yd))
            rejected += 1
        else:
            valid += 1
        for base, name in zip(FLOAT64_DYAD_WORDS, BROADCAST_WORDS):
            expected = [] if shape is None else [read_noun(next(rows))]
            if expected and expected[0][:2] != ("Float64", shape):
                raise AssertionError(("broadcast output", name, xd, yd, expected))
            actual = list(map(decode_noun, items(apply(WORDS[name], x, y))))
            if base == NEXTAFTER:
                expected = list(map(nextafter_results, expected))
                actual = list(map(nextafter_results, actual))
            if actual != expected:
                raise AssertionError((name, left, right, actual, expected))
    if next(rows, None) is not None:
        raise AssertionError("extra broadcast fixtures")
    # An empty axis can discard the preceding coordinate stream lazily.
    for dims in ([4096, 0], [4096, 0, 3]):
        empty = ("Float64", dims, [])
        x = encode_noun(empty)
        y = encode_noun(("Float64", [], [0]))
        for name in BROADCAST_WORDS:
            for a, b in ((x, y), (y, x)):
                if list(map(decode_noun, items(apply(WORDS[name], a, b)))) != [empty]:
                    raise AssertionError((name, "empty broadcast", dims))
    for other in (("Bool", [], [1]), ("Int", [0], [])):
        x = encode_noun(other)
        y = encode_noun(("Float64", [], [0]))
        for name in BROADCAST_WORDS:
            for a, b in ((x, y), (y, x)):
                if list(items(apply(WORDS[name], a, b))):
                    raise AssertionError((name, "broadcast dtype", other))
    return len(shapes)**2, valid, rejected


SEARCH_WORD = "numpySearchsorted"


def search_cases():
    inf, neg = FLOAT64_EXPONENT, FLOAT64_SIGN
    qnan = inf | (1 << 51) | 1
    for tag, rows, keys in (
        ("Int", [INT_MIN, -1, -1, 0, 2**53, 2**53 + 1, INT_MAX],
         [INT_MIN, -1, 1, 2**53 + 1, INT_MAX, INT_MAX - 1]),
        ("Float64", [neg | inf, 0, neg, 1, inf, qnan, neg | (inf + 1)],
         [neg | 1, neg, 0, 1, inf, neg | qnan]),
    ):
        rows = [x & INT_MASK for x in rows]
        keys = [x & INT_MASK for x in keys]
        vector = tag, [len(rows)], rows
        yield vector, (tag, [2, 1, 3], keys)
        yield vector, (tag, [], [keys[1]])
        yield vector, (tag, [2, 0], [])
        yield (tag, [0], []), (tag, [6], keys)
        yield (tag, [1], [rows[1]]), (tag, [6], keys)
        yield (tag, [2], rows[-2:]), (tag, [6], keys)


def check_search(output):
    lines = iter(output.splitlines())
    seen = set()
    for rows, keys in search_cases():
        case = tuple((tag, tuple(dims), tuple(bits)) for tag, dims, bits in (rows, keys))
        if case in seen or (read_noun(next(lines)), read_noun(next(lines))) != (rows, keys):
            raise AssertionError(("search fixture or duplicate", rows, keys))
        seen.add(case)
        expected = read_noun(next(lines))
        result = apply(WORDS[SEARCH_WORD], encode_noun(rows), encode_noun(keys))
        actual = list(map(decode_noun, items(result)))
        if actual != [expected]:
            raise AssertionError((SEARCH_WORD, rows, keys, actual, expected))
    if len(seen) != 12 or next(lines, None) is not None:
        raise AssertionError("search fixture coverage")
    i, f, b = ("Int", [1], [0]), ("Float64", [1], [0]), ("Bool", [1], [0])
    excluded = (
        (i, f), (f, i), (i, b), (b, b), (("Int", [], [1]), i),
        (("Float64", [1, 1], [1]), f), (("Int", [3], [1, 2, 0]), ("Int", [0], [])),
        (("Float64", [2], [FLOAT64_EXPONENT | 1, 0]), f),
        (("Float64", [3], [0, 1, FLOAT64_SIGN]), f),
    )
    for rows, keys in excluded:
        if list(items(apply(WORDS[SEARCH_WORD], encode_noun(rows), encode_noun(keys)))):
            raise AssertionError((SEARCH_WORD, "domain", rows, keys))
    return len(seen), len(excluded)


SORT_WORDS = ("numpySort", "numpyArgsort")


def sort_cases():
    inf, neg = FLOAT64_EXPONENT, FLOAT64_SIGN
    quiet = inf | (1 << 51) | 1
    signaling = neg | (inf + 1)
    return (
        ("Int", [(), (INT_MIN,), (INT_MAX, 0, INT_MIN, 0, INT_MAX, -1),
                 (2**53 + 1, 2**53, 2**53 + 1), (-1, 0, 1), (2, 1, 0, -1)]),
        ("Float64", [(), (signaling,), (quiet, neg, 1, signaling, 0, neg | 1, inf, neg | inf),
                     (0, neg, 0, neg), (signaling, quiet, signaling), (neg | 1, 0, 1)]),
        ("Bool", [(), (1,), (0, 1, 0, 1, 0), (1, 1, 0, 0)]),
    )


def check_sorts(output):
    count = 0
    for tag, cases in sort_cases():
        section, boundary, output = output.partition("end sort\n")
        if not boundary:
            raise AssertionError(("missing sort fixtures", tag))
        count += check_numpy_cases(section, SORT_WORDS, tag, cases)
    if output:
        raise AssertionError("unexpected sort fixtures")
    excluded = [(tag, dims, bits) for tag in TAGS
                for dims, bits in (([], [1]), ([1, 1], [1]), ([0, 2], []))]
    for source in excluded:
        for name in SORT_WORDS:
            if list(items(apply(WORDS[name], encode_noun(source)))):
                raise AssertionError((name, "domain", source))
    return count, len(excluded)


ARG_WORDS = ("numpyArgmin", "numpyArgmax")


def arg_cases():
    # Explicit first-position witnesses, independent of the native oracle.
    inf, neg = FLOAT64_EXPONENT, FLOAT64_SIGN
    quiet, signaling = inf | (1 << 51) | 1, neg | (inf + 1)
    return (
        (("Int", [], [INT_MIN & INT_MASK]), 0, 0),
        (("Int", [2, 3], [0, INT_MAX, INT_MIN & INT_MASK, 1, INT_MIN & INT_MASK, INT_MAX]), 2, 1),
        (("Int", [3], [2**53 + 1, 2**53, 2**53 + 1]), 1, 0),
        (("Float64", [], [signaling]), 0, 0),
        (("Float64", [2], [neg, 0]), 0, 0),
        (("Float64", [2], [0, neg]), 0, 0),
        (("Float64", [2, 2], [neg, 1, neg | 1, 0]), 2, 1),
        (("Float64", [4], [0, inf, neg | inf, inf]), 2, 1),
        (("Float64", [2, 1, 3], [inf, neg | inf, signaling, 1, quiet, 0]), 2, 2),
        (("Float64", [3], [quiet, signaling, 1]), 0, 0),
        (("Float64", [3], [1, 0, quiet]), 2, 2),
        (("Bool", [], [0]), 0, 0),
        (("Bool", [2, 2], [1, 1, 0, 0]), 2, 0),
        (("Bool", [4], [0, 1, 0, 1]), 0, 1),
    )


def check_args(output):
    lines = iter(output.splitlines())
    seen = set()
    for source, minimum, maximum in arg_cases():
        tag, dims, bits = source
        key = tag, tuple(dims), tuple(bits)
        if key in seen or read_noun(next(lines)) != source:
            raise AssertionError(("first extremum fixture or duplicate", source))
        seen.add(key)
        for name, index in zip(ARG_WORDS, (minimum, maximum), strict=True):
            native = read_noun(next(lines))
            actual = list(map(decode_noun, items(apply(WORDS[name], encode_noun(source)))))
            expected = ("Int", [], [index])
            if native != expected or actual != [expected]:
                raise AssertionError((name, source, actual, native, expected))
    if next(lines, None) is not None:
        raise AssertionError("extra first extremum fixtures")
    excluded = [(tag, dims, []) for tag in TAGS for dims in ([0], [2, 0, 1])]
    for source in excluded:
        for name in ARG_WORDS:
            if list(items(apply(WORDS[name], encode_noun(source)))):
                raise AssertionError((name, "empty", source))
    return len(seen), len(excluded)


# Expected raw inputs and results. The last field counts work states.
# Small cases also run end-to-end without observing intermediate states.
SHORT_REMAINDERS = (
    (0, 0x4000000000000000, 0, 0),
    (FLOAT64_SIGN, 0x4000000000000000, FLOAT64_SIGN, 0),
    (0xBFF0000000000000, 0x4000000000000000, 0xBFF0000000000000, 0),
    (0xC000000000000000, 0x4000000000000000, FLOAT64_SIGN, 1),
    (0x4014000000000000, 0xC000000000000000, 0x3FF0000000000000, 4),
    (0xC014000000000000, 0x4000000000000000, 0xBFF0000000000000, 4),
    (0x4015333333333333, 0x4000000000000000, 0x3FF4CCCCCCCCCCCC, 4),
)
LONG_REMAINDERS = (
    (0x4070000000000000, 0x3FF8000000000000, 0x3FF0000000000000, 10),
    (0x47F0000000000000, 0x3FF8000000000000, 0x3FF0000000000000, 130),
    (0x3FF0000000000001, 0x3FF0000000000000, 0x3CB0000000000000, 54),
    ((1 << 52) - 2, 3, 2, 55),
    (0x7FEFFFFFFFFFFFFF, 3, 2, 2100),
)


def read_run(run, checkpoints, expected):
    # Demand each bit, including the countdown, before requesting the
    # next state. Only the reducer can feed a value into its successor.
    index = -1
    for index, state in enumerate(items(run)):
        bits = [decode_bit(bit) for bit in items(state)]
        width = 66 if index < checkpoints else 64
        if index > checkpoints or len(bits) != width:
            raise AssertionError(("remainder state", index, len(bits), checkpoints))
    if index != checkpoints or sum(b << i for i, b in enumerate(bits)) != expected:
        raise AssertionError(("remainder trace", index, checkpoints, expected))


def check_remainders(output):
    lines = iter(output.splitlines())
    cases = SHORT_REMAINDERS + LONG_REMAINDERS
    for left, right, answer, steps in cases:
        x, y, expected = (("Float64", [], [v]) for v in (left, right, answer))
        if [read_noun(next(lines)) for _ in range(3)] != [x, y, expected]:
            raise AssertionError(("native remainder", x, y, expected))
        if (left, right, answer, steps) in SHORT_REMAINDERS:
            direct = apply(WORDS["numpyFmod"], encode_noun(x), encode_noun(y))
            if list(map(decode_noun, items(direct))) != [expected]:
                raise AssertionError(("direct remainder", x, y, expected))
        run, = items(apply(WORDS["remainderRuns"], encode_noun(x), encode_noun(y)))
        read_run(run, steps, answer)
        actual = decode_noun(apply(WORDS["remainderResult"], run))
        if actual != expected:
            raise AssertionError(("remainder", x, y, actual, expected))
    if next(lines, None) is not None:
        raise AssertionError("extra remainder fixtures")
    valid = ("Float64", [], [0x3FF0000000000000])
    invalid = [("Bool", [], [1]), ("Int", [], [1]), ("Float64", [1], [1]),
               ("Float64", [], [FLOAT64_EXPONENT]), ("Float64", [], [FLOAT64_EXPONENT + 1])]
    excluded = [(z, valid) for z in invalid] + [(valid, z) for z in invalid]
    excluded.extend((valid, ("Float64", [], [zero])) for zero in (0, FLOAT64_SIGN))
    for x, y in excluded:
        if list(items(apply(WORDS["numpyFmod"], encode_noun(x), encode_noun(y)))):
            raise AssertionError(("remainder domain", x, y))
    return len(cases), len(excluded)


def check_binary_text(output):
    powers = tuple(sign * (1 << bit) for bit in range(2, 63) for sign in (1, -1))
    cases = BOUNDARY + powers
    for value, line in zip(cases, output.splitlines(), strict=True):
        expected = format(value, "b")
        if line != f"{value} {expected}":
            raise AssertionError(("native binary text", value, line))
        source = encode_noun(("Int", [], [value & INT_MASK]))
        text, = items(apply(WORDS["binaryRepr"], source))
        data = bytearray()
        for byte in items(text):
            bits = list(map(decode_bit, items(byte)))
            if len(bits) != 8:
                raise AssertionError(("byte width", value, bits))
            data.append(sum(b << i for i, b in enumerate(bits)))
        if data != expected.encode("ascii"):
            raise AssertionError(("binary text", value, data, expected))
    for source in SCALAR_EXCLUDED:
        if list(items(apply(WORDS["binaryRepr"], encode_noun(source)))):
            raise AssertionError(("binary text domain", source))
    return len(cases), len(SCALAR_EXCLUDED)


def check_selections(output, names, totals):
    rows = iter(output.splitlines())
    pairs = set()
    accepted = [0] * len(names)
    for row in rows:
        key = (row, next(rows))
        source, controls = map(read_noun, key)
        if key in pairs:
            raise AssertionError(("duplicate selection", source, controls))
        pairs.add(key)
        y, x = encode_noun(source), encode_noun(controls)
        for i, name in enumerate(names):
            args = (y, x) if name == "numpyTake" else (x, y)
            result = next(rows)
            expected = [] if result == "invalid" else [read_noun(result)]
            actual = list(map(decode_noun, items(apply(WORDS[name], *args))))
            if actual != expected:
                raise AssertionError((name, source, controls, actual, expected))
            accepted[i] += len(actual)
    actual_totals = (len(pairs), *accepted)
    if actual_totals != totals:
        raise AssertionError((names, actual_totals, totals))
    return actual_totals


def check_grids(output):
    rows = iter(output.splitlines())
    sources = set()
    rejected = 0
    for row in rows:
        if row in sources:
            raise AssertionError(("duplicate iota control", row))
        sources.add(row)
        source = read_noun(row)
        result = next(rows)
        expected = [] if result == "invalid" else [read_noun(result)]
        actual = list(map(decode_noun, items(apply(WORDS["iotaGrid"], encode_noun(source)))))
        if actual != expected:
            raise AssertionError(("iotaGrid", source, actual, expected))
        rejected += not actual
    if (len(sources), rejected) != (45, 2):
        raise AssertionError((len(sources), rejected))
    return len(sources), rejected


def check_control_domain():
    # Nonempty Float64 controls fall outside the modeled gather domain,
    # even when a particular value would be accepted by native tolerance.
    for bits in (0, 0x3FE0000000000000, 0x7FF8000000000000):
        x = encode_noun(("Float64", [], [bits]))
        y = encode_noun(("Int", [1], [7]))
        if list(items(apply(WORDS["gather"], x, y))):
            raise AssertionError(("gather Float64 control", bits))
    y = encode_noun(("Int", [2], [5, 6]))
    for name in ("takeItems", "dropItems"):
        for source in (("Bool", [], [1]), ("Int", [1, 1], [1]),
                       ("Float64", [], [0]), ("Float64", [0], [])):
            if list(items(apply(WORDS[name], encode_noun(source), y))):
                raise AssertionError((name, "control domain", source))
    # These constructions handle one scalar or vector of controls.
    # Native higher-rank controls may instead invoke rank lifting.
    for name in ("copy", "transposeAxes", "rotate", "iotaGrid"):
        for source in (("Int", [1, 1], [0]), ("Float64", [], [0]), ("Float64", [0], [])):
            args = (encode_noun(source),) if name == "iotaGrid" else (encode_noun(source), y)
            if list(items(apply(WORDS[name], *args))):
                raise AssertionError((name, "control domain", source))
    # Dropping this many items is well-defined. A corresponding take would
    # need more storage than the model admits.
    maximum = encode_noun(("Int", [], [INT_MAX]))
    dropped = apply(WORDS["dropItems"], maximum, y)
    if list(map(decode_noun, items(dropped))) != [("Int", [0], [])]:
        raise AssertionError("drop at Int.MAX")


def main():
    for a in (False, True):
        for b in (False, True):
            term = apply(WORDS["nand"], encode_bit(a), encode_bit(b))
            if decode_bit(term) != (not (a and b)):
                raise AssertionError((a, b))
            for carry in (False, True):
                bits = tuple(map(encode_bit, (a, b, carry)))
                total = a + b + carry
                actual = tuple(decode_bit(apply(WORDS[name], *bits))
                               for name in ("sumBit", "carryBit"))
                if actual != (bool(total & 1), total >= 2):
                    raise AssertionError(("full adder", a, b, carry, actual))

    output = subprocess.check_output(
        ["mojo", "run", "--fp-mode", "contract=off", "-I", "src", HERE / "oracle.mojo"],
        text=True,
    )
    structural, rest = output.split("selection\n")
    selection, rest = rest.split("slice\n")
    slicing, rest = rest.split("reorder\n")
    reorder, rest = rest.split("rotate\n")
    rotation, rest = rest.split("grids\n")
    grids, rest = rest.split("joins\n")
    joins, rest = rest.split("increment\n")
    increments, rest = rest.split("reshape\n")
    reshapes, rest = rest.split("add\n")
    additions, rest = rest.split("sum\n")
    sums, rest = rest.split("subtract\n")
    subtractions, rest = rest.split("negate\n")
    negations, rest = rest.split("decrement\n")
    decrements, rest = rest.split("order\n")
    orders, rest = rest.split("multiply\n")
    multiplications, rest = rest.split("numpy-int\n")
    numpy_ints, rest = rest.split("numpy-bool\n")
    numpy_bools, rest = rest.split("numpy-product\n")
    numpy_products, rest = rest.split("float64\n")
    float64s, rest = rest.split("rounding\n")
    rounding, rest = rest.split("float64-dyad\n")
    float64_dyads, rest = rest.split("broadcast\n")
    broadcast, rest = rest.split("search\n")
    search, rest = rest.split("sort\n", 1)
    sorts, rest = rest.split("extrema\n")
    extrema, rest = rest.split("remainders\n")
    remainders, text = rest.split("binary text\n")
    count = check_structural(structural)
    cases, gathered, taken = check_selections(selection, ("gather", "numpyTake"), (100, 50, 35))
    slices, kept, dropped = check_selections(slicing, ("takeItems", "dropItems"), (110, 77, 95))
    reorder_pairs, copied, permuted = check_selections(reorder, ("copy", "transposeAxes"), (200, 85, 108))
    rotation_pairs, rotated = check_selections(rotation, ("rotate",), (130, 108))
    grid_cases, grid_rejected = check_grids(grids)
    join_pairs, _, _, stitched = check_selections(
        joins, ("appendItems", "laminate", "stitch"), (89, 89, 89, 49),
    )
    for name in ("appendItems", "laminate", "stitch"):
        args = (encode_noun(("Bool", [], [1])), encode_noun(("Int", [], [0])))
        if list(items(apply(WORDS[name], *args))):
            raise AssertionError((name, "mixed dtype"))
    check_control_domain()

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
    adds, add_rejected, totals, sum_rejected = check_arithmetic(additions, sums)
    subs, sub_rejected, negs, neg_rejected, decs, dec_rejected = check_subtraction(
        subtractions, negations, decrements
    )
    order_count = check_order(orders)
    products, overflows = check_multiplication(multiplications)
    numpy_int_count, numpy_bool_count, numpy_product_count, numpy_exclusions = check_numpy_vectors(
        numpy_ints, numpy_bools, numpy_products
    )
    float64_count, float64_exclusions = check_float64(float64s)
    rounded, rounding_exclusions = check_rounding(rounding)
    shape_pairs, broadcast_pairs, incompatible = check_broadcast(broadcast)
    searches, search_exclusions = check_search(search)
    sort_count, sort_exclusions = check_sorts(sorts)
    arg_count, arg_exclusions = check_args(extrema)
    mod_count, mod_exclusions = check_remainders(remainders)
    texts, text_exclusions = check_binary_text(text)
    float64_dyad_count, float64_dyad_exclusions = check_float64_dyads(float64_dyads)
    print(
        f"SK: 4 NAND cases, 8 full-adder cases, {count * len(OPERATIONS)} structural comparisons,"
        f" {count} ravel/itemize identities,"
        f" {count * len(ITEM_OPERATIONS)} leading-item comparisons,"
        f" {cases} selection pairs ({gathered} gathers, {taken} flat takes accepted),"
        f" {slices} slice pairs ({kept} takes, {dropped} drops accepted),"
        f" {rotation_pairs} rotation pairs ({rotated} accepted),"
        f" {join_pairs} append and laminate pairs ({stitched} stitches accepted),"
        f" {grid_cases} signed grids ({grid_rejected} rejected),"
        f" {reorder_pairs} reorder pairs ({copied} copies, {permuted} transposes accepted),"
        f" {checks} increments ({rejected} rejected),"
        f" {reshape_checks} reshapes ({reshape_rejected} rejected),"
        " 4 reshape domain exclusions,"
        f" {adds} additions ({add_rejected} rejected),"
        f" {totals} sums ({sum_rejected} rejected),"
        " 10 addition and 7 sum domain exclusions,"
        f" {subs} subtractions ({sub_rejected} rejected),"
        f" {negs} negations ({neg_rejected} rejected),"
        f" {decs} decrements ({dec_rejected} rejected),"
        " 10 subtraction and 5 each negation/decrement domain exclusions,"
        f" {order_count} pairs for each of {len(ORDER_WORDS)} order operations,"
        " 10 each order domain exclusions,"
        f" {products} checked products ({overflows} rejected), 10 multiplication domain exclusions,"
        f" {numpy_int_count} vectors for each of {len(NUMPY_INT_WORDS)} NumPy Int64 operations,"
        f" {numpy_bool_count} vectors for each of {len(NUMPY_BOOL_WORDS)} NumPy Bool operations,"
        f" {numpy_product_count} vectors for each of {len(NUMPY_PRODUCT_WORDS)} NumPy Int64 product operations,"
        f" {numpy_exclusions} NumPy domain exclusions,"
        f" {float64_count} nouns for each of {len(FLOAT64_CLASSIFIERS)} binary64 classifiers"
        f" and {len(FLOAT64_TRANSFORMS)} transforms,"
        f" {float64_exclusions} binary64 domain exclusions,"
        f" {rounded} nouns for each of {len(ROUNDING_WORDS)} rounding rules, {rounding_exclusions} exclusions,"
        f" {float64_dyad_count} pairs for each of {len(FLOAT64_DYAD_WORDS)} binary64 dyads,"
        f" {float64_dyad_exclusions} binary64 dyad domain exclusions,"
        f" {shape_pairs} shape pairs, {broadcast_pairs} broadcasts and {incompatible} shape rejections per dyad,"
        f" {searches} insertion cases and {search_exclusions} exclusions,"
        f" {sort_count} vectors for each sort and {sort_exclusions} exclusions per sort,"
        f" {arg_count} nouns for each first extremum and {arg_exclusions} exclusions per word,"
        f" {mod_count} scalar remainders and {mod_exclusions} exclusions,"
        f" {texts} binary strings and {text_exclusions} exclusions passed"
    )


if __name__ == "__main__":
    main()
