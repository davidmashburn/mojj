"""Compare a Mojj gcd phrase with pinned J and Python integer arithmetic."""

import json
import math
import sys
from fractions import Fraction
from itertools import product
from pathlib import Path
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tests/reference"))
import compare
sys.path.insert(0, str(ROOT / "bin"))
from mojj_prompt import expand_verbs


def signed_pairs(samples, rates):
    pairs = dict.fromkeys([*product(samples, repeat=2), *rates])
    small, large = 1, 2
    while large <= compare.INT64_MAX:
        for a, b in ((small, large), (large, small)):
            for left_sign, right_sign in product((-1, 1), repeat=2):
                pairs[left_sign * a, right_sign * b] = None
        small, large = large, small + large
    return list(pairs)


def run_phrase(directory, pairs):
    verbs = {}
    for line in Path(__file__).with_name("euclid.mojj").read_text().splitlines():
        name, body = line.split(" is ", 1)
        verbs[name] = expand_verbs(body, verbs)
    source = directory / "euclid.mojo"
    source.write_text(compare.MOJO_HEADER + f"""
def main() raises:
    var wire: String
    with open("/dev/stdin", "r") as stream:
        wire = stream.read()
    for line in wire.splitlines():
        var fields = line.split(" ")
        var pair = Noun(List[Int]([Int(fields[1]), Int(fields[2])]))
        emit(String(fields[0]), Expr[{json.dumps(verbs["common"])}].monad(pair))
    print("DONE")
""")
    binary = directory / "euclid"
    compare.run(["mojo", "build", "--fp-mode", "contract=off", "-I", "src",
                 str(source), "-o", str(binary)])
    wire = "".join(f"pair-{i} {a} {b}\n" for i, (a, b) in enumerate(pairs))
    output = compare.run([str(binary)], input=wire)
    if output.splitlines()[-1:] != ["DONE"]:
        raise RuntimeError("Mojj did not finish the gcd trial")
    parsed = compare.parse_results(output, False)
    if len(parsed) != sum(line.startswith("RESULT|") for line in output.splitlines()):
        raise RuntimeError("Duplicate Mojj result")
    return parsed


def main():
    executable, pin = compare.runtime(False, None)
    low, high = -(2**63), 2**63 - 1
    samples = (low, low + 1, -24, -18, -1, 0, 1, 2, 18, 24, high)
    program = [compare.J_HEADER]
    expected = {}

    def record(name, expression, dtype, shape, values):
        program.append(f"'{name}' emit {expression}")
        expected[name] = dict(status=compare.Status.VALUE, dtype=dtype,
                              rank=len(shape), shape=shape, values=values)

    rates = [(44100, 48000), (48000, 44100), (48000, 16000), (48000, 48000)]
    pairs = signed_pairs(samples, rates)
    for i, (left, right) in enumerate(pairs):
        # 0 + forces an integer operand for literal 0 or 1.
        x, y = (f"(0 + {str(v).replace('-', '_')})" for v in (left, right))
        divisor = math.gcd(left, right)
        dtype = compare.DType.INT if divisor <= high else compare.DType.FLOAT
        record(f"pair-{i}", f"{x} +. {y}", dtype, [], [divisor])

    record("promoted-vector", "_9223372036854775808 9223372036854775807 +. 0 0",
           compare.DType.FLOAT, [2], [2**63, 2**63])

    # One row per source/target rate. Reduce the up/down factors exactly.
    for axis, name in enumerate(("sources", "targets")):
        program.append(name + "=: " + " ".join(str(pair[axis]) for pair in rates))
    program.append("divisors=: sources +. targets")
    ratios = [Fraction(target, source) for source, target in rates]
    record("up", "<. targets % divisors", compare.DType.INT, [len(rates)],
           [r.numerator for r in ratios])
    record("down", "<. sources % divisors", compare.DType.INT, [len(rates)],
           [r.denominator for r in ratios])
    record("boolean", "0 0 1 1 +. 0 1 0 1", compare.DType.BOOL, [4], [0, 1, 1, 1])

    # Catch the J error number. A successful evaluation would emit zero.
    program.extend(["errornumber=: 3 : 0", " try.", '  ". y', "  0",
                    " catch.", "  13!:11''", " end.", ")"])
    record("length-error", "errornumber '2 3 +. 5 7 11'", compare.DType.INT, [], [9])
    record("domain-error", "errornumber '4 +. ''a'''", compare.DType.INT, [], [3])
    with TemporaryDirectory() as temp:
        native = run_phrase(Path(temp), pairs)
        script = Path(temp) / "gcd.ijs"
        script.write_text("\n".join(program + ["output 'DONE'", "2!:55''"]) + "\n")
        path = str(script).replace("'", "''")
        output = compare.run([str(executable), "-jprofile", "/dev/null"],
                             input=f"0!:0 <'{path}'\n")
    if "DONE" not in output.splitlines() or "VERSION|" + pin["version"] not in output.splitlines():
        raise RuntimeError("Pinned J did not complete the gcd oracle")
    results = compare.parse_results(output, True)
    if len(results) != sum(line.startswith("RESULT|") for line in output.splitlines()):
        raise RuntimeError("Duplicate J result")
    pair_expected = {key: value for key, value in expected.items() if key.startswith("pair-")}
    for runtime, actual, wanted in (("Mojj", native, pair_expected), ("J", results, expected)):
        for key in actual.keys() | wanted.keys():
            if actual.get(key) != wanted.get(key):
                raise AssertionError((runtime, key, actual.get(key), wanted.get(key)))
    print(f"{len(pairs)} scalar gcd results match Mojj, J and math.gcd. "
          "J vector promotion, four rate ratios, Boolean OR and two errors passed.")


if __name__ == "__main__":
    main()
