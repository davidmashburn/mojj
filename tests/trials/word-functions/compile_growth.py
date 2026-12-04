"""Compare native compilation of monadic twice expansion and counted repeat."""
import json
from pathlib import Path
import subprocess
import tempfile
from time import monotonic

from derive import derive, read

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "build/word-functions/growth"
PROGRAM = """from mojj import Expr, Noun
from std.sys import argv

def main() raises:
    var value = Noun(Float64(Int(argv()[1])))
    print(Expr["PHRASE"].monad(value).float_value)
"""


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    rows = []
    for depth in (1, 3, 5, 7):
        expression = "halve" + " twice" * depth
        expanded = derive(read("modifier twice f is f of f\nprobe is " + expression), "probe")
        count = 2**depth
        arms = [("expanded", expanded), ("repeat", f"halve repeat {count}")]
        if depth in (3, 7):
            arms.reverse()
        for arm, phrase in arms:
            label = f"{count}-{arm}"
            with tempfile.TemporaryDirectory() as directory:
                source = Path(directory) / "probe.mojo"
                binary = source.with_suffix("")
                source.write_text(PROGRAM.replace("PHRASE", phrase))
                start = monotonic()
                try:
                    result = subprocess.run(
                        ["pixi", "run", "--locked", "mojo", "build", "--fp-mode", "contract=off",
                         "-I", "src", str(source), "-o", str(binary)], cwd=ROOT,
                        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=35,
                    )
                    elapsed = monotonic() - start
                    (OUT / (label + ".log")).write_text(result.stdout)
                    status = "built" if result.returncode == 0 else "compiler rejected"
                except subprocess.TimeoutExpired:
                    elapsed = monotonic() - start
                    status = "timeout"
                expected_limit = arm == "expanded" and len(phrase) > 512
                if expected_limit:
                    assert status == "compiler rejected" and "exceeds 512 ASCII bytes" in result.stdout
                else:
                    assert status == "built", (label, status)
                if status == "built":
                    for number in (-3, 1, 17):
                        observed = subprocess.check_output([binary, str(number)], text=True, timeout=10)
                        assert float(observed) == number * 2.0**-count, (label, number, observed)
                rows.append(dict(count=count, arm=arm, phrase_bytes=len(phrase), status=status,
                                 compile_seconds=round(elapsed, 3)))
                (OUT / "results.json").write_text(json.dumps(rows, indent=2) + "\n")
                print(rows[-1], flush=True)


if __name__ == "__main__":
    main()
