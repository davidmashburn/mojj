"""Compare the trial compiler's pre-link trees with Lean's bracket abstraction."""

import os
from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryDirectory

HERE = Path(__file__).resolve().parent
TRIAL = HERE.parent / "primitive-basis" / "constructive"
sys.path.insert(0, str(TRIAL))
from sk import compile_words, definitions


def quoted(name):
    # Only emit the identifier alphabet used by arrays.sk into generated Lean.
    if not re.fullmatch(r"[a-zA-Z_][a-zA-Z_0-9]*", name):
        raise ValueError(name)
    return f'"{name}"'


def term(tree):
    if isinstance(tree, str):
        return f"(atom {quoted(tree)})"
    return f"(app {term(tree[0])} {term(tree[1])})"


def comparison(name, parameters, body, translated):
    arguments = "[" + ", ".join(map(quoted, parameters)) + "]"
    return (
        f"-- {quoted(name)}\n"
        f"example : compile {arguments} {term(body)} = {term(translated)} := by rfl\n"
        f"example : ∀ x ∈ ({arguments} : List String), x ≠ \"S\" ∧ x ≠ \"K\" := by "
        "simp <;> decide\n"
    )


def main():
    path = TRIAL / "arrays.sk"
    words = compile_words(path)
    checks = [comparison(*entry) for entry in definitions(path.read_text().splitlines())]
    if not checks or len(checks) + 2 != len(words):
        raise ValueError("expected one comparison per definition plus two primitives")

    with TemporaryDirectory() as directory:
        work = Path(directory)
        source = work / "Compare.lean"
        source.write_text("import Bracket\nopen Bracket Bracket.Term\n" + "".join(checks))
        lean = ["lean", "-DwarningAsError=true"]
        subprocess.run([*lean, "-o", work / "Bracket.olean", "Bracket.lean"],
                       cwd=HERE, check=True)
        subprocess.run([*lean, source], cwd=HERE, check=True,
                       env={**os.environ, "LEAN_PATH": str(work)})
    print(f"Checked bracket abstraction and binder names for {len(checks)} definitions.")


if __name__ == "__main__":
    main()
