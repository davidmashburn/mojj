"""Compare the trial compiler's trees and linked graph with Lean's bracket abstraction."""

from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryDirectory

import check_models as models

HERE = Path(__file__).resolve().parent
TRIAL = HERE.parent / "primitive-basis" / "constructive"
sys.path.insert(0, str(TRIAL))
import lambda_terms as terms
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


MODELS = (
    "LinkedLists", "LinkedBits", "LinkedSign", "LinkedScalar", "LinkedAdder",
    "LinkedArithmetic", "LinkedOrder", "LinkedExtent", "LinkedShape", "LinkedSum",
    "LinkedVector", "LinkedTruth", "LinkedScan",
)


def witnesses(graph):
    """Name the actual compiled roots used by the models in one shallow environment."""
    laws = {}
    for model in MODELS:
        source = (HERE / f"{model}.lean").read_text()
        laws[model] = re.findall(r"^  r_(\w+)\s*:", source, re.M)
    names = sorted({name for fields in laws.values() for name in fields})
    # A lookup through several hundred nested binds per field exhausts Lean's
    # recursion limit. Keep the original environments for compile_correct.
    entries = ["def library : Env := fun name => match name with"]
    for name in names:
        index, _ = graph[name]
        entries.append(f"  | {quoted(name)} => graph{index}")
    entries.append("  | _ => atom name")
    return ["\n".join(entries) + "\n"] + [
        witness(model, fields, graph) for model, fields in laws.items()
    ]


def witness(model, fields, graph):
    """Discharge each model equation by applying its compiled word at full arity."""
    if not fields:
        raise ValueError(f"no reduction laws in {model}")
    lines = [f"theorem check{model} : {model}.Laws library where"]
    for name in fields:
        index, arity = graph[name]
        args = [f"x{i}" for i in range(arity)]
        binder = f"fun {' '.join(args)} => " if args else ""
        lines.append(f"  r_{name} := {binder}apply{index} [{', '.join(args)}] rfl")
    return "\n".join(lines) + "\n"


def comparisons(path):
    words = compile_words(path)
    previous = {"S": "S", "K": "K"}
    checks = []
    indices = {}
    for i, (name, parameters, body, translated) in enumerate(definitions(path.read_text().splitlines())):
        arguments = "[" + ", ".join(map(quoted, parameters)) + "]"
        graph = linked_term(words[name], previous)
        n = i + 1
        indices[name] = (n, len(parameters))
        checks.append(
            f"-- {quoted(name)}\n"
            f"def graph{n} := {graph}\n"
            f"example : compile {arguments} {term(body)} = {term(translated)} := by rfl\n"
            f"theorem linked{n} : instantiate env{i} {term(translated)} = graph{n} := by rfl\n"
            f"theorem apply{n} (args : List Term) (arity : ({arguments} : List String).length = args.length) :\n"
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
    return checks, witnesses(indices)


OBSERVERS = ("Confluence", "Observations", "ObservedInt", "ObservedVector",
             "GateBasis", "ObservedGate", "Lambda", "LambdaPredicates", "LambdaNumerals", "Observe")


def lambda_checks():
    """Quote the actual unreduced graphs before the Python reducer memoizes them."""
    programs = [
        ("Lambda.zeroTest", terms.closed(terms.ZERO_TEST)),
        ("LambdaNumerals.churchToScott", terms.closed(terms.TO_SCOTT)),
        ("LambdaNumerals.successor", terms.closed(terms.SUCCESSOR)),
    ]
    inputs = [(f"(Lambda.numeral {n})", terms.closed(terms.numeral(n))) for n in range(9)]
    primitive = {"S": "S", "K": "K"}
    checks = []
    for i, (expr, graph) in enumerate(programs + inputs):
        checks.append(f"def root{i} := {linked_term(graph, primitive)}\n"
                      f"example : Lambda.translate {expr} = root{i} := by rfl\n")
    # Evaluate the quoted roots independently, with the depth bound set
    # to exactly the required number of Scott constructors (including zero).
    for n in range(len(inputs)):
        value = f"root{len(programs) + n}"
        choice = "yes" if n == 0 else "no"
        checks.append(
            f'example : Observe.head 512 (root0 ·ₐ {value} ·ₐ atom "yes" ·ₐ atom "no")'
            f' = some ("{choice}", []) := by rfl\n'
        )
        for program, expected in ((1, n), (2, n + 1)):
            checks.append(
                f"example : Observe.scott {expected + 1} 512 (root{program} ·ₐ {value})"
                f" = some {expected} := by rfl\n"
            )
    terms.check(*(graph for _, graph in programs), [graph for _, graph in inputs])
    return "".join(checks)


def observations():
    """Specialize the decoder results to the same compiled roots."""
    return (HERE / "Compiled.lean.in").read_text()


def main():
    lean, environment = models.pinned_lean()
    checks, witnesses = comparisons(TRIAL / "arrays.sk")

    with TemporaryDirectory() as directory:
        work = Path(directory)
        source = work / "Compare.lean"
        source.write_text(
            "".join(f"import {model}\n" for model in (*MODELS, *OBSERVERS))
            + "open Bracket Bracket.Term\nset_option maxRecDepth 4096\n"
            "def env0 : Env := atom\ntheorem fixed0 : Fixed env0 := by constructor <;> rfl\n"
            + lambda_checks() + "".join(checks + witnesses) + observations()
        )
        environment["LEAN_PATH"] = str(work)
        for model in ("Bracket", "CheckedAddition", *MODELS, *OBSERVERS):
            path = HERE / f"{model}.lean"
            reports = models.expected_reports(path, models.source_code(path.read_text()))
            models.check_model(lean, environment, path, reports)
        reports = models.expected_reports(source, models.source_code(source.read_text()))
        # The full linked graph takes longer than an individual model.
        result = subprocess.run([lean, "-DwarningAsError=true", source], cwd=HERE,
                                env=environment, stdout=subprocess.PIPE, text=True)
        if result.returncode:
            print(result.stdout, file=sys.stderr)
            result.check_returncode()
        models.check_axioms(result.stdout, reports)
    print("Checked zero test, conversion and successor graphs and their readings on Church inputs 0 through 8.")
    print(f"Checked bracket abstraction and linked graphs for {len(checks)} definitions.")
    print(f"Verified decoded results for {', '.join(reports)}.")
    print(f"Verified compiled equations for {', '.join(MODELS)}.")


if __name__ == "__main__":
    main()
