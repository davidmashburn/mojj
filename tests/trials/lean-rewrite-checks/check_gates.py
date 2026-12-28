"""Run the Lean-generated NAND circuits through the sharing S/K reducer."""

from itertools import product
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

import check_models as models

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "primitive-basis" / "constructive"))
from check import WORDS, decode_bit, encode_bit
from sk import apply


def circuits():
    lean, env = models.pinned_lean()
    with TemporaryDirectory() as directory:
        env["LEAN_PATH"] = directory
        basis = HERE / "GateBasis.lean"
        reports = models.expected_reports(basis, models.source_code(basis.read_text()))
        models.check_model(lean, env, basis, reports)
        sample = Path(directory) / "GateSamples.lean"
        sample.write_text((HERE / "GateSamples.lean.in").read_text())
        return models.run([lean, "-DwarningAsError=true", "--run", str(sample)], env)


def execute(program, inputs):
    stack = []
    for instruction in program:
        if instruction == "*":
            right = stack.pop()
            left = stack.pop()
            stack.append(apply(WORDS["nand"], left, right))
        elif instruction.isdecimal():
            stack.append(encode_bit(inputs[int(instruction)]))
        else:
            raise ValueError(instruction)
    result, = stack
    return decode_bit(result)


def verify(output):
    remaining = {(n, code) for n in range(1, 4) for code in range(1 << (1 << n))}
    count = len(remaining)
    rows = 0
    for line in output.splitlines():
        arity, number, *program = line.split()
        n, code = int(arity), int(number)
        remaining.remove((n, code))
        table = format(code, f"0{1 << n}b")
        for inputs, bit in zip(product((False, True), repeat=n), table, strict=True):
            if execute(program, inputs) != (bit == "1"):
                raise AssertionError((n, table, inputs))
            rows += 1
    if remaining:
        raise ValueError(f"missing {len(remaining)} circuits")
    print(f"Verified {count} NAND circuits on {rows} input rows through S/K.")


if __name__ == "__main__":
    verify(circuits())
