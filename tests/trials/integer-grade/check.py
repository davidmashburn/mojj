"""Compare the two integer grade phrases against the pinned J runtime."""

import ast
import shutil
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT / "tests/reference"))
import compare


def main():
    jconsole, _ = compare.runtime(False, None)
    cases = [
        ("iota 0", "i. 0"),
        ("1 reshape 7", "1 $ 7"),
        ("2 _1 2 3 _1", "2 _1 2 3 _1"),
        ("_9223372036854775808 0 9223372036854775807 _9223372036854775808",) * 2,
    ]
    program = ["import grade"]
    oracle = [compare.J_HEADER]
    for i, (mojj_keys, j_keys) in enumerate(cases):
        program.extend([f"keys is {mojj_keys}", "grade.up keys", "grade.down keys"])
        oracle.extend([f"k =: {j_keys}", f"'up{i}' emit /: k", f"'down{i}' emit \\: k"])

    # The row labels reveal any reversal of equal-key rows.
    program.extend((HERE / "aligned.mojj").read_text().splitlines()[1:])
    oracle.extend(["k =: 2 _1 2 3 _1", "rows =: 10 20 30 40 50",
                   "'rowsUp' emit (/: k) { rows", "'rowsDown' emit (\\: k) { rows"])
    with TemporaryDirectory() as directory:
        trial = Path(directory)
        shutil.copy(HERE / "grade.mojj", trial)
        driver = trial / "check.mojj"
        driver.write_text("\n".join(program) + "\n")
        observed = [ast.literal_eval(line) for line in
                    compare.run([str(ROOT / "bin/mojj"), "run", str(driver)]).splitlines()]
    output = compare.j_run(jconsole, "\n".join(oracle), "integer-grade")
    expected = [row["values"] for row in compare.parse_results(output, True).values()]
    if len(expected) != 2 * len(cases) + 2 or observed != expected:
        raise AssertionError(f"Mojj {observed!r}, J {expected!r}")
    print(f"{len(expected)} integer grade and gather results agree with pinned J")


if __name__ == "__main__":
    main()
