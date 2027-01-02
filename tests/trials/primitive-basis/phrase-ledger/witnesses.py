"""Audit dependencies of trial definitions separately from the withholding experiment."""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from graphlib import TopologicalSorter
import sys

import ledger

sys.path.insert(0, str(ledger.HERE.parent))
from compiled import ASSIGN, expand_verbs, sentences

M, D = ledger.Valence.MONAD, ledger.Valence.DYAD
REPORT = ledger.HERE / "outputs" / "witnesses.md"


@dataclass(frozen=True)
class Witness:
    trial: str
    target: str
    verb: str
    arm: ledger.Valence = M
    # Other verbs called in separate assignments, in the same source block.
    stages: tuple[str, ...] = ()


# Each entry points at definitions in a runnable trial. No formula is copied
# here. Separate rows preserve domain splits, such as odd/even sample counts.
WITNESSES = (
    Witness("empty-rows", "iota", "countUp"),
    Witness("empty-rows", "iota", "digits"),
    Witness("copy-gather", "copy", "copyItems", D),
    Witness("flat-take", "numpy.take", "flatTake", D),
    Witness("maximum-minimum", "numpy.maximum", "maximumFromMinimum", D),
    Witness("insertion", "numpy.searchsorted", "integerInsertion", D),
    Witness("insertion", "numpy.searchsorted", "floatInsertion", D),
    Witness("normalized", "scipy.special.softmax", "probabilities", M, ("splitPeak",)),
    Witness("normalized", "scipy.special.log_softmax", "logProbabilities", M, ("splitPeak",)),
    Witness("normalized", "scipy.special.logsumexp", "logTotal", M, ("splitPeak", "summarize")),
    Witness("removable", "numpy.sinc", "sinc"),
    Witness("removable", "scipy.special.exprel", "exprel"),
    Witness("log-products", "scipy.special.xlogy", "xlogy", D),
    Witness("log-products", "scipy.special.xlog1py", "xlog1py", D),
    Witness("spacing", "numpy.spacing", "spacingFromNext"),
    *(Witness("circle-words", "numpy." + target, name) for target, name in (
        ("sin", "sine"), ("cos", "cosine"), ("tan", "tangent"),
        ("sinh", "hyperbolicSine"), ("cosh", "hyperbolicCosine"), ("tanh", "hyperbolicTangent"),
        ("arcsin", "arcsine"), ("arccos", "arccosine"), ("arctan", "arctangent"),
        ("asinh", "inverseHyperbolicSine"), ("acosh", "inverseHyperbolicCosine"),
        ("atanh", "inverseHyperbolicTangent"),
    )),
    Witness("windows-products", "numpy.convolve", "fullConvolution", D),
    Witness("windows-products", "numpy.correlate", "validCorrelation", D),
    Witness("finitize", "numpy.nan_to_num", "finiteBySelection"),
    Witness("finitize", "numpy.heaviside", "stepBySelection", D),
    Witness("angles", "numpy.deg2rad", "radians"),
    Witness("angles", "numpy.rad2deg", "degrees"),
    *(Witness("rounding", "numpy." + word, word + "ByRemainder")
      for word in ("floor", "ceil", "trunc", "rint")),
    *(Witness("simpson", "scipy.integrate.simpson", name)
      for name in ("pairSimpson", "oddSimpson", "evenSimpson",
                   "rowPairSimpson", "rowOddSimpson", "rowEvenSimpson")),
    Witness("entropy", "scipy.special.entr", "entr"),
    Witness("entropy", "scipy.special.rel_entr", "positiveRelEntr", D),
    Witness("entropy", "scipy.special.rel_entr", "guardRelative", D, ("positiveRelEntr", "domainKind")),
    Witness("logit", "scipy.special.logit", "logit"),
    Witness("bessel", "numpy.i0", "i0FromScaled"),
    Witness("bessel", "scipy.special.i0", "i0FromScaled"),
    Witness("bessel", "scipy.special.i1", "i1FromScaled"),
    Witness("elementary", "numpy.exp2", "twoTo"),
    Witness("normal-tail", "scipy.special.ndtr", "area"),
    Witness("hypotenuse", "numpy.hypot", "hypotenuse", D),
    Witness("quadrants", "numpy.arctan2", "quadrants", D),
    Witness("log-grid", "numpy.log2", "log2Grid"),
    Witness("log-grid", "numpy.log10", "log10Grid"),
    Witness("expm1", "numpy.expm1", "smallExpm1"),
    Witness("error-function", "scipy.special.erf", "errorFunction"),
)


def definitions(path):
    """Collect the leading assignments and source blocks of these trials."""
    aliases = {}
    blocks = []
    for number, line in sentences(path):
        binding = ASSIGN.fullmatch(line)
        if binding and binding[1] == "source":
            blocks.append([])
        elif blocks:
            if binding and binding[1] in aliases:
                raise ValueError(f"{path}:{number}: redefined leading name {binding[1]}")
            blocks[-1].append(line)
        elif binding and binding[1] not in aliases:
            aliases[binding[1]] = expand_verbs(binding[2], aliases).strip()
        else:
            raise ValueError(f"{path}:{number}: expected a unique leading assignment")
    return aliases, blocks


def select(witness, aliases, blocks):
    """Find the comparison and keep fixture construction outside its inputs."""
    name = witness.verb
    target = witness.target
    position = 0 if witness.arm == M else 1
    for block in blocks:
        displays = [line for line in block if not ASSIGN.fullmatch(line)]
        if not witness.stages:
            for line in displays:
                words = line.split()
                if len(words) <= position + 1 or words[position] != name:
                    continue
                words[position] = target
                if " ".join(words) in displays:
                    return {"phrase": aliases[name], "display": " ".join(words)}
            continue

        # The staged examples use simple noun names on the reference side.
        # Take every assignment from the block, including eager branches.
        for reference in displays:
            words = reference.split()
            if len(words) != position + 2 or words[position] != target:
                continue
            args = words[:position] + words[position + 1:]
            if len(set(args)) != len(args) or not all(arg.isidentifier() for arg in args):
                continue
            steps = [ASSIGN.fullmatch(line) for line in block[:-2]]
            if (len(steps) != len(witness.stages) or not all(steps)
                    or name not in block[-2].split() or block[-1] != reference):
                continue
            if not all(verb in step[2].split() for verb, step in zip(witness.stages, steps)):
                continue
            assignments = [(step[1], step[2]) for step in steps] + [("result", block[-2])]
            # Only expand stage verbs. Named reference inputs are arbitrary
            # nouns here, even when a fixture built them in the preamble.
            verbs = {verb: aliases[verb] for verb in (*witness.stages, name)}
            return {"display": reference, "arguments": args, "steps": [
                (label, expand_verbs(expr, verbs).strip()) for label, expr in assignments
            ]}
    raise ValueError(f"No paired displays for {witness}")


def prepare(witnesses):
    trials = {}
    requests = {}
    recipes = {}
    for w in witnesses:
        if w in recipes:
            raise ValueError(f"Duplicate witness {w}")
        if w.trial not in trials:
            trials[w.trial] = definitions(ledger.HERE.parent / (w.trial + ".mojj"))
        recipe = select(w, *trials[w.trial])
        recipe["id"] = str(len(recipes))
        recipes[w] = recipe
        requests[w.target] = ("parse", w.target)
        key = "recipe:" + recipe["id"]
        requests[key + ":display"] = ("parse", recipe["display"])
        if "phrase" in recipe:
            requests[key] = ("parse", recipe["phrase"])
        else:
            for label, expr in recipe["steps"]:
                requests[key + ":" + label] = ("parse", expr)
    return recipes, requests


def audit(recipes, asts, leaves):
    graph = {}
    rows = []
    for w, recipe in recipes.items():
        target, = leaves.expression(asts[w.target], w.arm)
        display = asts["recipe:" + recipe["id"] + ":display"]
        if display.error or display.part != 2:
            raise ValueError(f"Invalid reference for {w}: {display.error}")
        kind, verb, *_ = display.nodes[display.root]
        if (leaves.kinds[kind] != ("MONAD" if w.arm == M else "DYAD")
                or leaves.verb(display, verb, w.arm) != {target}):
            raise ValueError(f"Wrong reference call for {w}")
        if "phrase" in recipe:
            ast = asts["recipe:" + recipe["id"]]
            if ast.part != 1:
                raise ValueError(f"Expected a verb for {w}: {ast.error}")
            dependencies = leaves.expression(ast, w.arm)
        else:
            for label, _ in recipe["steps"]:
                stage = asts["recipe:" + recipe["id"] + ":" + label]
                if stage.part != 2 or stage.error:
                    raise ValueError(f"Expected a noun for {label} in {w}: {stage.error}")
            dependencies = ledger.staged_leaves(recipe, asts, leaves)
        if target in dependencies:
            raise ValueError(f"Self-reference in {w}")
        if len(dependencies) < 2:
            raise ValueError(f"Expected a construction beyond a single word for {w}")
        graph.setdefault(target, set()).update(dependencies)
        rows.append((w, target, dependencies))
    # Check every alternative together. Even a cycle involving two different
    # conditional domains must be investigated before adding a witness here.
    TopologicalSorter(graph).prepare()
    return rows


def render(rows):
    targets = {target for _, target, _ in rows}
    used = set().union(*(deps for _, _, deps in rows))
    lines = [
        "# Direct dependencies of trial phrases",
        "",
        f"{len(rows)} constructions for {len(targets)} distinct target arms across "
        f"{len({w.trial for w, _, _ in rows})} trials. The combined dependency graph is acyclic.",
        "",
        "Each row follows one paired display in the linked trial. Read its domain note "
        "before reusing a formula. Multiple alternatives can require different input types, "
        "lengths or shapes. An edge to another target does not establish that its domain fits.",
        "",
        "The [ledger rules](../README.md) distinguish monads (M) and dyads (D), count "
        "concrete literals, and omit free wiring. A stage passes a computed noun to another "
        "verb. Fixture inputs and the reference call are outside the construction. "
        "These rows neither establish equivalence nor change the withholding experiment.",
        "",
        "Targets also used as dependencies: " +
        (", ".join(f"`{key}`" for key in sorted(targets & used)) or "none") + ".",
        "",
        "| Target and domain | Trial verbs in evaluation order | Direct leaves after expanding local verbs |",
        "| --- | --- | --- |",
    ]
    for w, _, deps in rows:
        link = f"[`{w.target}/{w.arm.value}`](../../{w.trial}.md)"
        stages = " → ".join(f"`{name}`" for name in (*w.stages, w.verb))
        verbs = f"[{stages}](../../{w.trial}.mojj)"
        cells = ", ".join(f"`{key}`" for key in sorted(deps))
        lines.append(f"| {link} | {verbs} | {cells} |")
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_mutually_exclusive_group(required=True)
    actions.add_argument("--write", action="store_true")
    actions.add_argument("--check", action="store_true")
    args = parser.parse_args()
    recipes, requests = prepare(WITNESSES)
    asts, _, _ = ledger.run_probe(requests)
    rows = audit(recipes, asts, ledger.Leaves(*ledger.discover()[:2]))
    report = render(rows)
    if args.write:
        REPORT.write_text(report, encoding="utf-8")
    elif not REPORT.is_file() or REPORT.read_text(encoding="utf-8") != report:
        raise SystemExit("Stale trial dependencies. Run witnesses.py --write")
    print(report.splitlines()[2])


if __name__ == "__main__":
    main()
