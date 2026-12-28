"""Compare the trial compiler's trees and linked graph with Lean's bracket abstraction."""

import os
from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryDirectory

HERE = Path(__file__).resolve().parent
TRIAL = HERE.parent / "primitive-basis" / "constructive"
sys.path.insert(0, str(TRIAL))
from sk import UNREDUCED, App, compile_words, definitions


def quoted(name):
    # Only emit the identifier alphabet used by arrays.sk into generated Lean.
    if not re.fullmatch(r"[a-zA-Z_][a-zA-Z_0-9]*", name):
        raise ValueError(name)
    return f'"{name}"'


def term(tree):
    if isinstance(tree, str):
        return f"(atom {quoted(tree)})"
    return f"(app {term(tree[0])} {term(tree[1])})"


def linked_term(node, previous):
    """Quote new applications, retaining references to earlier graph roots."""
    if node in previous:
        return previous[node]
    if not isinstance(node, App) or node.reduced is not UNREDUCED:
        raise ValueError("expected an unreduced graph over S and K")
    return f"(app {linked_term(node.function, previous)} {linked_term(node.argument, previous)})"


def comparisons(path):
    words = compile_words(path)
    previous = {"S": "S", "K": "K"}
    checks = []
    for i, (name, parameters, body, translated) in enumerate(definitions(path.read_text().splitlines())):
        arguments = "[" + ", ".join(map(quoted, parameters)) + "]"
        graph = linked_term(words[name], previous)
        n = i + 1
        checks.append(
            f"-- {quoted(name)}\n"
            f"def graph{n} := {graph}\n"
            f"example : compile {arguments} {term(body)} = {term(translated)} := by rfl\n"
            f"theorem linked{n} : instantiate env{i} {term(translated)} = graph{n} := by rfl\n"
            f"example (args : List Term) (arity : ({arguments} : List String).length = args.length) :\n"
            f"    Reduces (supply graph{n} args) (instantiate (assign env{i} {arguments} args) {term(body)}) := by\n"
            f"  rw [← linked{n}]\n"
            f"  exact compile_correct env{i} fixed{i} {arguments} {term(body)} args arity (by simp <;> decide)\n"
            f"def env{n} := bind env{i} {quoted(name)} graph{n}\n"
            f"theorem fixed{n} : Fixed env{n} := by\n"
            f"  exact fixed_bind env{i} fixed{i} {quoted(name)} graph{n} (by decide)\n"
        )
        previous[words[name]] = f"graph{n}"
    if not checks or len(checks) + 2 != len(words):
        raise ValueError("expected one comparison per definition plus two primitives")
    return checks


def main():
    checks = comparisons(TRIAL / "arrays.sk")

    with TemporaryDirectory() as directory:
        work = Path(directory)
        source = work / "Compare.lean"
        source.write_text(
            "import Bracket\nopen Bracket Bracket.Term\nset_option maxRecDepth 4096\n"
            "def env0 : Env := atom\ntheorem fixed0 : Fixed env0 := by constructor <;> rfl\n"
            + "".join(checks)
        )
        lean = ["lean", "-DwarningAsError=true"]
        subprocess.run([*lean, "-o", work / "Bracket.olean", "Bracket.lean"],
                       cwd=HERE, check=True)
        subprocess.run([*lean, source], cwd=HERE, check=True,
                       env={**os.environ, "LEAN_PATH": str(work)})
    print(f"Checked bracket abstraction and linked graphs for {len(checks)} definitions.")


if __name__ == "__main__":
    main()
