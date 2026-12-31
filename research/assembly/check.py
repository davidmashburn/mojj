"""Check trial.mojo output with independent, flat row-major reference arrays."""
from ast import literal_eval
from dataclasses import dataclass
from math import prod, inf
import sys


@dataclass(frozen=True)
class Array:
    dims: tuple
    values: tuple
    dtype: str = "Int"

    def __post_init__(self):
        assert prod(self.dims) == len(self.values)


def strict(*arms):
    """Hypothesis: one or more arms, identical dimensions and element type."""
    if not arms or any((a.dims, a.dtype) != (arms[0].dims, arms[0].dtype) for a in arms):
        raise ValueError("incompatible arms")
    return Array((len(arms), *arms[0].dims),
                 tuple(v for a in arms for v in a.values), arms[0].dtype)


def rejects(*arms):
    try:
        strict(*arms)
    except ValueError:
        return
    raise AssertionError(arms)


def read(lines):
    cases = {}
    for line in lines:
        label, field, *extra = line.strip().split("|")
        if label == "IN":
            dims = (tuple(literal_eval(field)), extra[0])
            assert dims not in cases
            cases[dims] = rows = {}
            continue
        assert label not in rows
        rows[label] = extra[0] if field == "error" else Array(
            tuple(literal_eval(extra[0])), tuple(map(float, extra[1][1:-1].split(','))) if extra[1] != '[]' else (), field)
    return cases


def check(cases):
    inputs = {(): (3,), (3,): (2, 3, 4), (2, 3): (1, 2, 3, 4, 5, 6),
              (0,): (), (2, 0): (), (0, 3): ()}
    assert set(cases) == {(d, "Int") for d in inputs} | {((0,), "Bool")}
    for dims, v in inputs.items():
        rows = cases[dims, "Int"]
        x = Array(dims, v)
        y = Array(dims, tuple(i*i for i in v))
        z = Array(dims, tuple(i+1 for i in v))
        assert rows["right data"] == x
        assert rows["square data"] == y
        assert rows["increment data"] == z
        assert rows["(right laminate square) data"] == strict(x, y)
        for name in ("((right laminate square) append increment) data",
                     "(laminate append ((laminate of square) append (laminate of increment))) data"):
            assert rows[name] == strict(x, y, z), (dims, name, rows[name])
        mixed = Array(dims, tuple(i + 0.5 for i in v), "Float64")
        rejects(x, mixed)
        assert rows["(right laminate (plus bind 0.5)) data"] == Array(
            (2, *dims), v + mixed.values, "Float64")
        pair = rows["(right stitch square) data"]
        assert pair == rows["(right (append rank _1) square) data"]
        w = dims[1] if len(dims) == 2 else 1
        pairs = tuple(j for i in range(0, len(v), w or 1)
                      for j in v[i:i+w] + y.values[i:i+w])
        assert pair == Array((dims[0], 2*w) if dims else (2,), pairs)
        assert rows["(right append square) data"] == Array(
            (2*dims[0], *dims[1:]) if dims else (2,), v + y.values)
        nested = rows["(right laminate (square laminate increment)) data"]
        assert nested == Array((2, 2, *dims), v + ((0,)*len(v) if dims else v) + y.values + z.values)
        stitched = rows["(right stitch (square stitch increment)) data"]
        triples = tuple(j for i in range(0, len(v), w or 1)
                        for j in v[i:i+w] + y.values[i:i+w] + z.values[i:i+w])
        assert stitched == (Array((dims[0], 3*w), triples) if dims else Array((2, 2), (3, 9, 3, 4)))
        summary = {
            (): (3, 3, 3),
            (3,): (2, 9, 4),
            (2, 3): (1, 2, 3, 5, 7, 9, 4, 5, 6),
            (0,): (inf, 0, -inf),
            (2, 0): (),
            (0, 3): (inf, inf, inf, 0, 0, 0, -inf, -inf, -inf),
        }[dims]
        dtype = "Float64" if inf in summary else "Int"
        assert rows["((minimum insert) append (sum append (maximum insert))) data"] == Array(
            (len(summary),), summary, dtype)
        assert rows["(((minimum insert) laminate sum) append (maximum insert)) data"] == Array(
            (3, *dims[1:]), summary, dtype)
        padded = v[w:] + (0,)*w if v and dims else ()
        assert rows["((right laminate square) append behead) data"] == (
            Array((3, *dims), v + y.values + padded) if dims else Array((2,), (3, 9)))
        assert rows["(right laminate behead) data"] == (
            Array((2, *dims), v + padded) if dims else Array((2, 0), ()))
        assert rows["(head laminate right) data"] == {
            (): Array((2,), (3, 3)),
            (3,): Array((2, 3), (2, 2, 2, 2, 3, 4)),
            (2, 3): Array((2, 2, 3), (1, 2, 3, 0, 0, 0, 1, 2, 3, 4, 5, 6)),
            (0,): Array((2, 0), ()),
            (2, 0): Array((2, 2, 0), ()),
            (0, 3): Array((2, 1, 3), (0,)*6),
        }[dims]
        assert len(rows) == 17
    booleans = cases[(0,), "Bool"]
    baseline = cases[(0,), "Int"].copy()
    for name in ("right data", "(head laminate right) data", "(right laminate behead) data"):
        baseline[name] = Array(baseline[name].dims, (), "Bool")
    assert booleans == baseline
    rejects(booleans["right data"], booleans["square data"], booleans["increment data"])
    rejects()
    rejects(Array((0, 3), ()), Array((2, 0), ()))
    rejects(Array((), (3,)), Array((), (9,)), Array((0,), ()))
    rejects(Array((3,), (2, 3, 4)), Array((3,), (4, 9, 16)), Array((2,), (3, 4)))
    print("PASS: 7 inputs x 17 phrases; 6 homogeneous triplets; 11 strict rejections")


if __name__ == "__main__":
    if not __debug__:
        sys.exit("Run with assertions enabled")
    check(read(sys.stdin))
