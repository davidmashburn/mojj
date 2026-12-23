"""Compare two-column stable Float64 grade with the pinned J matrix primitive."""

from collections import Counter
from dataclasses import dataclass
from itertools import product
import json
import math
from pathlib import Path
import random
import struct
from tempfile import TemporaryDirectory

import check as vector
from check import (
    Direction, HERE, MASK, NINF, NQNAN, NZERO, ONE, PINF, PZERO, QNAN, ROOT, SIGN,
    check_value, compare, expand_verbs, noun, parsed, require, signed,
)


@dataclass(frozen=True)
class Table:
    name: str
    rows: tuple[tuple[int, int], ...]

    @property
    def bits(self):
        return [signed(b) for row in self.rows for b in row]

    @property
    def ids(self):
        return list(range(1000 + len(self.rows), 1000, -1))


def cases():
    yield Table("empty", ())
    yield Table("singleton", ((ONE, QNAN),))
    yield Table("same", ((QNAN, ONE), (QNAN, ONE)))
    yield Table("forward", ((QNAN, ONE), (ONE, ONE)))
    yield Table("swapped", ((ONE, ONE), (QNAN, ONE)))
    yield Table("secondary", ((ONE, ONE), (ONE, QNAN)))
    yield Table("unequal", ((ONE, NQNAN), (PZERO, QNAN)))
    atoms = [NINF, NZERO, PZERO, ONE, PINF, QNAN, NQNAN]
    for i, (a, b, c, d) in enumerate(product(atoms, repeat=4)):
        yield Table(f"pair{i}", ((a, b), (c, d)))
    rng = random.Random(423984)
    for n in (3, 8, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129, 513):
        for name, pool in (("numeric", vector.NUMERIC), ("mixed", vector.NUMERIC + vector.ALL_NANS)):
            rows = [(rng.choice(pool), rng.choice(pool)) for _ in range(n)]
            rows[-1] = rows[0]
            yield Table(f"{name}{n}", tuple(rows))


def number(bits):
    x = struct.unpack(">d", bits.to_bytes(8, "big"))[0]
    return (1, 0.) if math.isnan(x) else (0, x)


def representation(bits):
    if bits & ~SIGN == 0:
        return SIGN
    return MASK ^ bits if bits & SIGN else bits | SIGN


def order(table, direction, key):
    return sorted(range(len(table.rows)), reverse=direction is Direction.DOWN,
                  key=lambda i: tuple(map(key, table.rows[i])))


def unordered_column(rows):
    """Which NaN reaches the comparison before a decisive numeric column?"""
    for column, (a, b) in enumerate(zip(*rows, strict=True)):
        x, y = number(a), number(b)
        if x[0] or y[0]:
            return column
        if x != y:
            break
    return None


def expressions():
    first, *definitions = (HERE / "rowgrade.mojj").read_text().splitlines()
    require(first == "import grade", "Expected the vector grade module")
    verbs = {f"grade.{name}": body for name, body in vector.phrases().items()}
    for line in definitions:
        if line:
            name, body = line.split(" is ", 1)
            verbs[name] = expand_verbs(body, verbs)
    return {d: verbs[d] for d in Direction}


def sources(tables):
    mojo = [compare.MOJO_HEADER, """from std.memory import bitcast

def words(k: Noun, n: Int) raises -> Noun:
    if not k.is_float64() or k.dims() != List[Int]([n, 2]):
        raise Error("expected an n by two Float64 matrix")
    var bits = List[Int]()
    for v in k.float_values:
        bits.append(Int(bitcast[DType.int64](v)))
    return Noun(bits^)

def main() raises:
    var input: String
    with open("/dev/stdin", "r") as f:
        input = f.read()
    for line in input.splitlines():
        var fields = line.split("|")
        var name = String(fields[0])
        var values = List[Float64]()
        var labels = List[Int]()
        for word in fields[1].split():
            values.append(bitcast[DType.float64](Int64(Int(word))))
        for label in fields[2].split():
            labels.append(Int(label))
        var n = len(labels)
        var k = Noun(values^).with_shape([n, 2])
        var ids = Noun(labels^)
        emit(name + "/before", words(k, n))"""]
    for d, expr in expressions().items():
        mojo += [f'''        var {d} = Expr[{json.dumps(expr)}].monad(k)
        emit(name + "/{d}/order", {d})
        emit(name + "/{d}/ids", Expr["gather"].dyad({d}, ids))
        emit(name + "/{d}/bits", words(Expr["gather"].dyad({d}, k), n))''']
    mojo.append('        emit(name + "/after", words(k, n))')
    j = [compare.J_HEADER, "words=: 3 : '_3 (3!:4) 2 (3!:5) ,y'"]
    payload = []
    for t in tables:
        payload.append(f"{t.name}|" + " ".join(map(str, t.bits)) + "|" + " ".join(map(str, t.ids)))
        j += [f"k=: {len(t.rows)} 2 $ _2 (3!:5) 3 (3!:4) {compare.j_noun(noun(t.bits))}",
              f"ids=: {compare.j_noun(noun(t.ids))}", f"'{t.name}/before' emit words k",
              f"'{t.name}/type' emit 3!:0 k", f"'{t.name}/shape' emit $ k"]
        for d, grade in ((Direction.UP, "/:"), (Direction.DOWN, "\\:")):
            j += [f"p=: {grade} k", f"'{t.name}/{d}/order' emit p",
                  f"'{t.name}/{d}/ids' emit p {{ ids", f"'{t.name}/{d}/bits' emit words p {{ k"]
        j.append(f"'{t.name}/after' emit words k")
    return "\n".join(mojo), "\n".join(j), "\n".join(payload) + "\n"


def reconcile(tables, moj, j):
    stats = Counter()
    require(len(moj) == len(tables) * 8, "Unexpected Mojj result count")
    require(len(j) == len(tables) * 10, "Unexpected J result count")
    for t in tables:
        check_value(j, t.name + "/type", {"dtype": compare.DType.INT, "rank": 0,
                                         "shape": [], "values": [8]})
        check_value(j, t.name + "/shape", noun([len(t.rows), 2]))
        has_nan = any(number(b)[0] for row in t.rows for b in row)
        for results in (moj, j):
            for when in ("before", "after"):
                check_value(results, f"{t.name}/{when}", noun(t.bits))
        for d in Direction:
            prefix = f"{t.name}/{d}"
            numeric = order(t, d, number)
            observed = j[prefix + "/order"]["values"]
            require(sorted(observed) == list(range(len(t.rows))), prefix)
            for results, p in ((moj, numeric), (j, observed)):
                check_value(results, prefix + "/order", noun(p))
                check_value(results, prefix + "/ids", noun([t.ids[i] for i in p]))
                check_value(results, prefix + "/bits", noun([signed(b) for i in p for b in t.rows[i]]))
            if len(t.rows) == 2:
                column = unordered_column(t.rows)
                require(observed == (numeric if column is None else [1, 0]), prefix)
                if t.name.startswith("pair") and d is Direction.UP:
                    stats[f"first_unordered_{column}"] += 1
            if not has_nan:
                require(observed == numeric, prefix)
            stats["with_nan" if has_nan else "without_nan"] += 1
            stats["numeric_match"] += observed == numeric
            stats["bit_model_match"] += observed == order(t, d, representation)
            if t.name in {"forward", "swapped", "same", "secondary", "unequal"}:
                print(prefix, "Mojj", numeric, "J", observed)
    print(len(tables), "tables", dict(stats))


def main():
    tables = list(cases())
    jconsole, pin = compare.runtime(False, None)
    mojo, j, payload = sources(tables)
    with TemporaryDirectory() as tmp:
        compare.BUILD = Path(tmp)
        output = compare.j_run(jconsole, j, "rows")
        require("VERSION|" + pin["version"] in output.splitlines(), "Unexpected J version")
        reference = parsed(output, True)
        source = Path(tmp) / "rows.mojo"
        binary = Path(tmp) / "rows"
        source.write_text(mojo)
        for flags in ([], ["--fp-mode", "contract=off"]):
            compare.run(["mojo", "build", *flags, "-I", str(ROOT / "src"), str(source),
                         "-o", str(binary)], timeout=600)
            results = parsed(compare.run([str(binary)], input=payload), False)
            print("Mojo", flags)
            reconcile(tables, results, reference)


if __name__ == "__main__":
    main()
