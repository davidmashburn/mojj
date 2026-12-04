#!/usr/bin/env python3
"""Reuse the example's Adam update with a native regression gradient."""
import argparse
import ast
import json
import math
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT / "bin"))
from mojj_prompt import expand_verbs

SAMPLES = ((-1.0, -2.0), (1.0, 1.0), (1.0, 1.0), (1.0, 1.0))
CHECKPOINTS = (1, 10, 100, 1024, 2048)
REGRESSION = (HERE / "gradient.mojj").read_text().strip().split(" is ", 1)[1]


def expanded_adam(gradient):
    """Use the same named-verb expansion as bin/mojj, without evaluating it."""
    source = (ROOT / "examples/algorithms/adam.mojj").read_text()
    definitions = source.split("constantRows is ", 1)[0]
    assert definitions.count("gradient is identity\n") == 1
    words = {}
    for line in definitions.splitlines():
        if line.strip():
            name, body = line.split(" is ", 1)
            words[name] = expand_verbs(gradient if name == "gradient" else body, words)
    return words["adam"]


def native_source():
    declaration = "modifier adamUsing g is " + expanded_adam("g")
    quadratic = declaration + "\nidentity adamUsing"
    regression = declaration + f"\n({REGRESSION}) adamUsing"
    repeated = declaration + f"\n(({REGRESSION}) adamUsing) repeat 1024"
    residual = "(minus bind _2.0 1.0 1.0 1.0) of " + (
        "((4 2 reshape 1.0 _1 1 1 1 1 1 1) bind dot)"
    )
    direct = "(0.25 bind times) of (((2 4 reshape 1.0 1 1 1 _1 1 1 1) bind dot) of " + residual + ")"
    captures = "modifier captured g is move of g\nidentity captured"
    nested = "modifier once g is g\nmodifier outer g is g once\nidentity outer"
    q = json.dumps
    return f'''from mojj import Expr, Noun
from mojj._syntax import parse
from std.testing import assert_equal


def trace[source: StringLiteral](name: String, initial: Noun, count: Int) raises -> Noun:
    var state = initial.copy()
    for step in range(1, count + 1):
        state = Expr[source].monad(state)
        if step == 1 or step == 10 or step == 100 or step == 1024 or step == 2048:
            print(name, step, state.as_floats())
    return state^


def main() raises:
    # A native modifier must produce the example's exact expression tree.
    assert_equal(Expr[{q(quadratic)}].describe(), Expr[{q(expanded_adam('identity'))}].describe())
    assert_equal(Expr[{q(regression)}].describe(), Expr[{q(expanded_adam(REGRESSION))}].describe())
    var original = Expr["5 3 reshape 3.0 _4.0 2.0 1 1 1 1 1 1 0 0 0 0 0 0"].value()
    _ = trace[{q(quadratic)}]("quadratic", original, 100)
    var initial = Expr["5 2 reshape 3.0 _4.0 1 1 1 1 0 0 0 0"].value()
    var fit = trace[{q(regression)}]("regression", initial, 2048)
    var repeated = Expr[{q(repeated)}].monad(initial)
    repeated = Expr[{q(repeated)}].monad(repeated)
    assert_equal(repeated.dims(), fit.dims())
    assert_equal(repeated.as_floats(), fit.as_floats())
    print("repeat agrees")
    print("gradient 0", Expr[{q(REGRESSION)}].monad(Expr["3.0 _4.0"].value()).as_floats())
    print("gradient 1", Expr[{q(REGRESSION)}].monad(Expr["0.0 0.0"].value()).as_floats())
    print("gradient 2", Expr[{q(REGRESSION)}].monad(Expr["_0.5 1.5"].value()).as_floats())
    print("limit capture", parse({q(captures)}).error)
    print("limit nested", parse({q(nested)}).error)
    print("limit residual", parse({q(expanded_adam(direct))}).error)
'''


def loss(weights):
    return sum((weights[0] + weights[1] * x - y) ** 2 for x, y in SAMPLES) / (2 * len(SAMPLES))


def gradient(weights):
    errors = [weights[0] + weights[1] * x - y for x, y in SAMPLES]
    return [sum(errors) / len(SAMPLES),
            sum(error * x for error, (x, _) in zip(errors, SAMPLES)) / len(SAMPLES)]


def reference(initial, derivative, count):
    """Scalar Adam; bias correction uses powers, not the poem's carried rows."""
    weights = list(initial)
    first = [0.0] * len(weights)
    second = [0.0] * len(weights)
    states = {}
    for step in range(1, count + 1):
        derivatives = derivative(weights)
        for j, value in enumerate(derivatives):
            first[j] = 0.9 * first[j] + 0.1 * value
            second[j] = 0.999 * second[j] + 0.001 * value * value
            corrected_first = first[j] / (1 - 0.9 ** step)
            corrected_second = second[j] / (1 - 0.999 ** step)
            weights[j] -= 0.01 * corrected_first / (math.sqrt(corrected_second) + 1e-8)
        if step in CHECKPOINTS:
            states[step] = (weights[:] + [0.9 ** step] * len(weights)
                            + [0.999 ** step] * len(weights) + first[:] + second[:])
    return states


def check_vector(actual, expected, label):
    assert len(actual) == len(expected), label
    error = max(abs(a - e) for a, e in zip(actual, expected))
    assert all(math.isclose(a, e, rel_tol=1e-10, abs_tol=1e-11)
               for a, e in zip(actual, expected)), (label, error, actual, expected)
    return error


def compare(output):
    expected = {
        "quadratic": reference([3.0, -4.0, 2.0], lambda w: w[:], 100),
        "regression": reference([3.0, -4.0], gradient, 2048),
    }
    observed = {}
    native_gradients = {}
    limits = {}
    max_error = 0.0
    for line in output.splitlines():
        parts = line.split(" ", 2)
        if len(parts) != 3:
            continue
        name, key, value = parts
        if name in expected:
            key = int(key)
            observed[name, key] = ast.literal_eval(value)
            max_error = max(max_error, check_vector(observed[name, key], expected[name][key], (name, key)))
        elif name == "gradient":
            native_gradients[int(key)] = ast.literal_eval(value)
        elif name == "limit":
            limits[key] = value
    assert set(observed) == {(name, step) for name, states in expected.items() for step in states}
    for index, weights in enumerate(([3.0, -4.0], [0.0, 0.0], [-0.5, 1.5])):
        check_vector(native_gradients[index], gradient(weights), ("gradient", index))
        for j in range(2):
            left, right = list(weights), list(weights)
            left[j] -= 1e-5
            right[j] += 1e-5
            assert math.isclose((loss(right) - loss(left)) / 2e-5,
                                gradient(weights)[j], abs_tol=1e-8)
    assert "repeat agrees" in output
    assert "unknown or captured name 'move'" in limits["capture"]
    assert "authored modifiers in modifier bodies are not supported" in limits["nested"]
    assert "expression exceeds 64 AST nodes" in limits["residual"]
    fit = observed["regression", 2048][:2]
    assert max(abs(a - b) for a, b in zip(fit, [-0.5, 1.5])) < 1e-4
    assert loss(fit) < 4e-9
    print(f"8 complete states agree; maximum absolute error {max_error:.3g}")
    print(f"regression: weights={fit}, loss={loss(fit):.12g} (initial {loss([3.0, -4.0]):g})")
    print("native repeat agrees; gradients and three modifier/parser limits checked")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--emit", action="store_true", help="print the generated native Mojo replay")
    parser.add_argument("--timeout", type=float, default=180, help="seconds allowed for native compilation and execution")
    args = parser.parse_args()
    source = native_source()
    if args.emit:
        print(source, end="")
        return
    with tempfile.TemporaryDirectory(prefix="mojj-adam-gradient-") as directory:
        replay = Path(directory) / "replay.mojo"
        replay.write_text(source)
        command = ["pixi", "run", "mojo", "run", "--fp-mode", "contract=off", "-I", str(ROOT / "src"), str(replay)]
        with subprocess.Popen(command, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                              text=True, start_new_session=True) as process:
            try:
                output, _ = process.communicate(timeout=args.timeout)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                output, _ = process.communicate()
                raise RuntimeError(f"native replay exceeded {args.timeout:g}s\n{output}") from None
        if process.returncode:
            raise RuntimeError(output)
        compare(output)


if __name__ == "__main__":
    main()
