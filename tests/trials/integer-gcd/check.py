"""Pin J's integer +. contract and a sample-rate ratio before extending Mojj."""

import math
import sys
from fractions import Fraction
from itertools import product
from pathlib import Path
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tests/reference"))
import compare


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

    for i, (left, right) in enumerate(product(samples, repeat=2)):
        # 0 + forces an integer operand for literal 0 or 1.
        x, y = (f"(0 + {str(v).replace('-', '_')})" for v in (left, right))
        divisor = math.gcd(left, right)
        dtype = compare.DType.INT if divisor <= high else compare.DType.FLOAT
        record(f"pair-{i}", f"{x} +. {y}", dtype, [], [divisor])

    record("promoted-vector", "_9223372036854775808 9223372036854775807 +. 0 0",
           compare.DType.FLOAT, [2], [2**63, 2**63])

    # One row per source/target rate. Reduce the up/down factors exactly.
    rates = [(44100, 48000), (48000, 44100), (48000, 16000), (48000, 48000)]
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
        script = Path(temp) / "gcd.ijs"
        script.write_text("\n".join(program + ["output 'DONE'", "2!:55''"]) + "\n")
        path = str(script).replace("'", "''")
        output = compare.run([str(executable), "-jprofile", "/dev/null"],
                             input=f"0!:0 <'{path}'\n")
    if "DONE" not in output.splitlines() or "VERSION|" + pin["version"] not in output.splitlines():
        raise RuntimeError("Pinned J did not complete the gcd oracle")
    results = compare.parse_results(output, True)
    if results != expected:
        for name in results.keys() | expected.keys():
            if results.get(name) != expected.get(name):
                raise AssertionError((name, results.get(name), expected.get(name)))
    print(f"{len(samples)**2} integer pairs, vector promotion, four rate ratios, Boolean OR and two J errors passed")


if __name__ == "__main__":
    main()
