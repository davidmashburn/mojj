#!/usr/bin/env python3
"""Build, install locally, and test outside the checkout; no environment mutation."""
import argparse
import csv
from enum import IntEnum
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


class Arity(IntEnum):
    UNARY = 1
    BINARY = 2


GROUP_SIZE = 8


def named_words(root):
    """Keep the shared surface in sync with the public vocabulary inventory."""
    inventory = root.parent / "docs/inventory/qualified-words.csv"
    forms = {"monad": (Arity.UNARY,), "dyad": (Arity.BINARY,), "both": tuple(Arity)}
    seen = set()
    with inventory.open(newline="") as stream:
        for row in csv.DictReader(stream):
            if row["compiled_phrase"] == "no" and row["prepared_named"] == "not_phrase":
                continue
            word = row["qualified"]
            if (row["compiled_phrase"] != "yes" or word in seen
                    or not re.fullmatch(r"[a-z]+(?:\.[a-z0-9_]+)+", word)):
                raise ValueError(f"Check compiled and prepared coverage for {word!r}")
            seen.add(word)
            for form in forms[row["prepared_named"]]:
                yield form, word
    registry = (root.parent / "src/mojj/_scientific_names.mojo").read_text()
    names = re.findall(r'_ScientificName\("([^"]+)",', registry)
    if len(names) != len(seen) or set(names) != seen:
        raise ValueError(f"Scientific phrase registry differs from inventory: {seen ^ set(names)}")
    yield Arity.UNARY, "diagonal"
    yield Arity.BINARY, "matmul"
    yield Arity.BINARY, "solve"


def compile_references(root, work, named):
    compiler = ["mojo", "run", "--fp-mode", "contract=off",
                "-I", str(root.parent / "src"), "-I", str(root / "tests")]
    reference = work / "prepared-reference.tsv"
    with reference.open("w") as stream:
        subprocess.run([*compiler, str(root / "tests/prepared_reference.mojo")],
                       stdout=stream, check=True)
    if named:
        # Specializing the whole vocabulary at once can exhaust compiler memory.
        words = list(named_words(root))
        source = work / "named_cases.mojo"
        with (work / "named-reference.tsv").open("w") as stream:
            for start in range(0, len(words), GROUP_SIZE):
                group = words[start:start + GROUP_SIZE]
                calls = [f'    {form.name.lower()}_cases["{word}"]()' for form, word in group]
                if start == 0:
                    calls.append("    extra_cases()")
                source.write_text(
                    "from named_reference import unary_cases, binary_cases, extra_cases\n\n"
                    "def main() raises:\n" + "\n".join(calls) + "\n"
                )
                rows = subprocess.check_output([*compiler, str(source)], text=True)
                # Each inventory entry needs a successful evaluation at its own arity.
                covered = {(row.split("\t")[0], row.count("\t") - 1) for row in rows.splitlines()
                           if "\terror " not in row}
                for form, word in group:
                    if (word, form) not in covered:
                        raise AssertionError(f"Missing compiled result for {form.name} {word}")
                stream.write(rows)
    return reference


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    oracle = parser.add_mutually_exclusive_group()
    oracle.add_argument(
        "--numpy-python",
        help="Optional interpreter with NumPy 2.5.5 for prepared-phrase tests; SciPy is optional",
    )
    oracle.add_argument(
        "--reference", action="store_true",
        help="Also run with pinned NumPy alone and with pinned NumPy and SciPy",
    )
    arguments = parser.parse_args()
    root = Path(__file__).resolve().parent
    uv = shutil.which("uv")
    if uv is None:
        parser.error("uv is required for this local package-build and install check")
    with tempfile.TemporaryDirectory(prefix="mojj-python-installed-") as temporary:
        work = Path(temporary)
        wheels = work / "dist"
        install = work / "installed"
        subprocess.run([uv, "build", "--wheel", "--python", sys.executable,
                        "--out-dir", str(wheels), str(root)], check=True)
        wheel, = wheels.glob("*.whl")
        subprocess.run([uv, "pip", "install", "--python", sys.executable,
                        "--target", str(install), str(wheel)], check=True)
        reference = compile_references(root, work, arguments.reference or arguments.numpy_python)
        suite = [str(root / "tests" / "test_api.py"), str(install), str(reference)]
        # -I and -S exclude checkout imports, environment overrides, site packages
        # and therefore NumPy. Import and all evaluations disable process launch.
        subprocess.run([sys.executable, "-I", "-S", *suite], cwd=work, check=True)
        if arguments.reference:
            for extra in ([], ["--with", "scipy==1.18.0"]):
                subprocess.run([uv, "run", "--isolated", "--no-project", "--python", "3.13",
                                "--with", "numpy==2.5.5", *extra, "python", "-I", *suite],
                               cwd=work, check=True)
        elif arguments.numpy_python:
            subprocess.run([arguments.numpy_python, "-I", *suite], cwd=work, check=True)


if __name__ == "__main__":
    main()
