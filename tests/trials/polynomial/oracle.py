#!/usr/bin/env python3
"""Generate exact interpolation/dual-number fixtures and run the Mojo trial.

The reference never extracts coefficients by walking sums/products. It evaluates
integer trees at distinct points and recovers coefficients with rational Lagrange
interpolation. Derivatives come from exact dual arithmetic on the original tree.
Only Python's standard library is needed.
"""

import argparse
from dataclasses import dataclass
from enum import Enum
from fractions import Fraction
from pathlib import Path
import random
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
INPUTS = (-3, -1, 0, 1, 2, 4)
SEED = 20261210


class Kind(Enum):
    VARIABLE = "variable"
    CONSTANT = "constant"
    ADD = "+"
    SUBTRACT = "-"
    MULTIPLY = "*"


@dataclass(frozen=True)
class Tree:
    kind: Kind
    value: int = 0
    left: "Tree | None" = None
    right: "Tree | None" = None

    @property
    def degree_bound(self):
        if self.kind is Kind.VARIABLE:
            return 1
        if self.kind is Kind.CONSTANT:
            return 0
        a, b = self.left.degree_bound, self.right.degree_bound
        return a + b if self.kind is Kind.MULTIPLY else max(a, b)

    def dual(self, x):
        if self.kind is Kind.VARIABLE:
            return x, 1
        if self.kind is Kind.CONSTANT:
            return self.value, 0
        a, da = self.left.dual(x)
        b, db = self.right.dual(x)
        if self.kind is Kind.ADD:
            return a + b, da + db
        if self.kind is Kind.SUBTRACT:
            return a - b, da - db
        return a * b, da * b + a * db

    def sentence(self):
        if self.kind is Kind.VARIABLE:
            return "x"
        if self.kind is Kind.CONSTANT:
            return str(self.value).replace("-", "_")
        return f"({self.left.sentence()} {self.kind.value} {self.right.sentence()})"

    def verb(self):
        if self.kind is Kind.VARIABLE:
            return "identity"
        if self.kind is Kind.CONSTANT:
            return str(self.value).replace("-", "_") + ":"
        word = {Kind.ADD: "plus", Kind.SUBTRACT: "minus", Kind.MULTIPLY: "times"}[self.kind]
        return f"({self.left.verb()} {word} {self.right.verb()})"


def interpolate(values):
    """Exact Lagrange interpolation at integer points 0..n-1."""
    result = [Fraction(0) for _ in values]
    for x, value in enumerate(values):
        basis, denominator = [Fraction(1)], 1
        for other in range(len(values)):
            if other == x:
                continue
            # Multiply only the known linear interpolation basis, independently
            # of the expression tree and of the checked Mojo convolution.
            basis = [Fraction(0), *basis]
            for i in range(len(basis) - 1):
                basis[i] -= other * basis[i + 1]
            denominator *= x - other
        for i, coefficient in enumerate(basis):
            result[i] += value * coefficient / denominator
    assert all(value.denominator == 1 for value in result)
    while len(result) > 1 and result[-1] == 0:
        result.pop()
    return [int(value) for value in result]


def generate(rng, depth):
    if depth == 0 or rng.random() < 0.25:
        return Tree(Kind.VARIABLE) if rng.random() < 0.5 else Tree(Kind.CONSTANT, rng.randint(-5, 5))
    left = generate(rng, depth - 1)
    # Repeated subexpressions and complete cancellation are deliberate cases.
    right = left if rng.random() < 0.2 else generate(rng, depth - 1)
    return Tree(rng.choice((Kind.ADD, Kind.SUBTRACT, Kind.MULTIPLY)), left=left, right=right)


def fixtures(count):
    rng = random.Random(SEED)
    x = Tree(Kind.VARIABLE)
    trees = [x, Tree(Kind.CONSTANT, 0), Tree(Kind.CONSTANT, -7)]
    trees += [generate(rng, 3) for _ in range(count)]
    for tree in trees:
        coefficients = interpolate([tree.dual(i)[0] for i in range(tree.degree_bound + 1)])
        derivative = interpolate([tree.dual(i)[1] for i in range(max(1, tree.degree_bound))])
        values, slopes = zip(*(tree.dual(i) for i in INPUTS))
        assert all(-(1 << 63) <= value < 1 << 63 for group in (coefficients, derivative, values, slopes) for value in group)
        for source in (tree.sentence(), tree.verb()):
            yield "\t".join([source, *( ",".join(map(str, group)) for group in (coefficients, derivative, values, slopes))])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--count", type=int, default=250, help="generated trees, each checked as a sentence and a verb")
    args = parser.parse_args()
    if args.count < 1:
        parser.error("--count must be positive")
    # Self-check the interpolation basis against independent known values.
    assert interpolate([3, 10, 27]) == [3, 2, 5]
    assert interpolate([0, 0, 0]) == [0]
    with tempfile.TemporaryDirectory(prefix="mojj-polynomial-") as scratch:
        path = Path(scratch) / "oracle.tsv"
        rows = list(fixtures(args.count))
        path.write_text("\n".join(rows) + "\n")
        subprocess.run(["pixi", "run", "mojo", "run", "--fp-mode", "contract=off", "-I", "src", str(HERE / "oracle.mojo"), str(path)], cwd=ROOT, check=True)
    distinct = len({row.split("\t")[0] for row in rows})
    print(f"oracle seed={SEED}, generated={args.count}, baseline=3, spellings=2, distinct_sources={distinct}")


if __name__ == "__main__":
    main()
