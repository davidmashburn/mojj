"""Rebuild a phrase-only census using Mojj's runtime parser, not a Python parser.

Run from any directory: python3 .../phrase-ledger/ledger.py --write (or --check).
No third-party Python packages. All persisted files stay beside this script.
"""
from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from dataclasses import dataclass, field
from enum import Enum
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
BASE = "dfaf78e39e630286d4fe8e34b72ef220a701598c"
SYNTAX = ROOT / "src/mojj/_syntax.mojo"


class Valence(str, Enum):
    MONAD = "M"
    DYAD = "D"


class Status(str, Enum):
    RETAINED = "retained"
    FREE = "free-wiring"
    EXPANDED = "syntax-expanded"
    BOUNDED = "bounded-substitution"
    UNCOVERED = "uncovered"


# Reviewed signatures, not inferred from one successful or failing input.
# Keys are parser identities; aliases can expose either supported arm.
CORE_SIGNATURES = {
    "RIGHT": "MD", "LEFT": "MD", "PLUS": "MD", "MINUS": "MD",
    "TIMES": "MD", "DIVIDE": "MD", "SQUARE": "MD", "DOUBLE": "MD",
    "SQRT": "MD", "TALLY": "MD", "EQUAL": "D", "UNEQUAL": "D",
    "LESS": "D", "GREATER": "D", "LESS_EQUAL": "MD", "GREATER_EQUAL": "MD",
    "MATCH_HALVE": "MD", "COMPLEMENT": "M", "OR": "D", "AND": "D",
    "FLOOR_MIN": "MD", "CEILING_MAX": "MD", "MAGNITUDE_RESIDUE": "MD",
    "POWER": "MD", "LOGARITHM": "MD", "CIRCLE": "MD", "SHAPE_RESHAPE": "MD",
    "IOTA": "M", "RAVEL_APPEND": "MD", "STITCH": "MD", "LAMINATE": "MD",
    "GATHER": "D", "HEAD": "MD", "TAIL": "M", "DROP": "MD", "CURTAIL": "M",
    "REVERSE_ROTATE": "MD", "TRANSPOSE": "MD", "DIAGONAL": "M",
    "MATMUL": "D", "SOLVE": "D",
}
NUMPY_DYADS = frozenset({"NUMPY_ADD", "NUMPY_SUBTRACT", "NUMPY_MULTIPLY",
                         "NUMPY_DIVIDE", "NUMPY_CONVOLVE", "NUMPY_CORRELATE",
                         "NUMPY_SEARCHSORTED", "NUMPY_TAKE", "NUMPY_TAKE_ALONG_AXIS"})
SCIENTIFIC_MONADS = frozenset({
    "NUMPY_DIFF", "NUMPY_SUM", "NUMPY_CUMSUM", "NUMPY_CUMPROD", "NUMPY_MEAN",
    "NUMPY_PROD", "NUMPY_VAR", "NUMPY_STD", "NUMPY_MIN", "NUMPY_MAX", "NUMPY_FLIP",
    "NUMPY_SORT", "NUMPY_ARGSORT", "SCIPY_SPECIAL_LOGSUMEXP", "SCIPY_SPECIAL_SOFTMAX",
    "SCIPY_SPECIAL_LOG_SOFTMAX", "NUMPY_GRADIENT", "NUMPY_FLIPUD", "NUMPY_FLIPLR",
    "NUMPY_TRANSPOSE", "SCIPY_INTEGRATE_SIMPSON", "SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID",
    "NUMPY_TRAPEZOID", "SCIPY_INTEGRATE_TRAPEZOID",
})
SCIENTIFIC_KINDS = frozenset({"SCIENTIFIC_UNARY", "SCIENTIFIC_PREDICATE",
                             "SCIENTIFIC_REDUCTION", "SCIENTIFIC_DYAD"})
FREE_VERBS = frozenset({"LEFT", "RIGHT"})
FREE_MODIFIERS = frozenset({"COMPOSE", "BIND", "REFLEX"})
MODIFIER_SAMPLES = {
    "COMPOSE": "minus of square", "ATOP": "minus atop square",
    "BIND": "plus bind 2", "INSERT": "plus insert", "REFLEX": "minus reflex",
    "DERIVATIVE": "square derivative", "RANK": "reverse rank 2",
    "REPEAT": "minus repeat 2", "PREFIX": "plus prefix", "SUFFIX": "plus suffix",
    "FLOOD": "left flood right", "DOT": "+/ . *", "AXIS": "numpy.sum axis 0",
}
MODIFIER_SIGNATURES = {
    "COMPOSE": "MD", "ATOP": "MD", "BIND": "MD", "INSERT": "MD", "REFLEX": "MD",
    "DERIVATIVE": "M", "RANK": "MD", "REPEAT": "MD", "PREFIX": "MD", "SUFFIX": "MD",
    "FLOOD": "D", "DOT": "D", "AXIS": "MD",
}
SIGNATURE_SOURCES = [
    "src/mojj/verbs.mojo", "src/mojj/predicates.mojo", "src/mojj/real_verbs.mojo",
    "src/mojj/arrays.mojo", "src/mojj/circle.mojo", "src/mojj/dense.mojo",
    "src/mojj/_numpy_verbs.mojo", "src/mojj/_unary_word.mojo",
    "src/mojj/_axis_reductions.mojo", "src/mojj/_predicate_words.mojo",
    "src/mojj/_scientific_dyad_words.mojo",
]


@dataclass
class Ast:
    root: int
    part: int
    error: str
    tokens: list = field(default_factory=list)
    nodes: dict = field(default_factory=dict)
    numbers: dict = field(default_factory=dict)


def discover():
    """Discover finite scanner words and punctuation candidates; parser filters them.

    This deliberately fails on unclassified accepted kinds. A scanner rewrite
    requires review; it is not a general Mojo source parser.
    """
    text = SYNTAX.read_text()
    kinds = {int(code): name for name, code in re.findall(
        r"comptime (\w+) = Self\((\d+)\)", text.split("struct NumberKind")[0]
    ) if name not in {"MARK", "VERB", "NOUN", "ADVERB", "CONJUNCTION", "OPEN", "CLOSE"}}
    scanner = text.split("    def tokenize(", 1)[1].split("    def top(", 1)[0]
    names_text = (ROOT / "src/mojj/_scientific_names.mojo").read_text()
    scientific = dict(re.findall(r'_ScientificName\("([^"]+)", "([^"]+)"\)', names_text))
    operations = set(scientific.values())
    ordinary = set(re.findall(r'\bword == "([^"]+)"', scanner)) - operations
    # Axis is consumed by verb_with_axis before normal tokenization.
    ordinary.add("axis")
    chars = {chr(int(code)) for code in re.findall(r'\bch == (\d+)', scanner)}
    symbols = {c + suffix for c in chars for suffix in ("", ".", ":")
               if not c.isalpha()} | {"i.", "o."}
    return kinds, scientific, ordinary, symbols


def requests_for(ordinary, scientific, symbols, config):
    requests = {}
    for spelling in sorted(ordinary | set(scientific) | symbols):
        requests["lex:" + spelling] = ("lex", spelling)
        if spelling not in {"cap", "[:", "group", "end", "(", ")", "axis"}:
            requests["word:" + spelling] = ("parse", spelling)
    for kind, phrase in MODIFIER_SAMPLES.items():
        requests["modifier:" + kind] = ("parse", phrase)
    for word in scientific.values():
        requests["native:" + word] = ("lex", word)
    for recipe in config["recipes"]:
        if "phrase" in recipe:
            requests["recipe:" + recipe["id"]] = ("parse", recipe["phrase"])
        else:
            for name, phrase in recipe["steps"]:
                requests["recipe:" + recipe["id"] + ":" + name] = ("parse", phrase)
    for control in config["controls"]:
        requests["control:" + control["id"]] = ("parse", control["phrase"])
    return requests


def run_probe(requests):
    content = "".join(key + "\t" + mode + "\t" + source.replace("\n", "\\n") + "\n"
                      for key, (mode, source) in requests.items())
    command = ["pixi", "run", "mojo", "run", "-I", "src",
               str(HERE.relative_to(ROOT) / "probe.mojo")]
    result = subprocess.run(command, input=content, text=True, cwd=ROOT,
                            capture_output=True, timeout=180)
    if result.returncode:
        raise RuntimeError("Parser probe failed:\n" + result.stderr[-6000:])
    asts = decode_probe(result.stdout)
    assert set(asts) == set(requests), "Probe omitted or added a request"
    return asts, content, result.stdout


def decode_probe(raw):
    asts = {}
    for line in raw.splitlines():
        row = line.split("\t")
        tag, key = row[:2]
        if tag == "P":
            asts[key] = Ast(int(row[2]), int(row[3]), row[4])
        elif tag == "T":
            asts[key].tokens.append(tuple(map(int, row[2:])))
        elif tag == "N":
            asts[key].nodes[int(row[2])] = (*map(int, row[3:7]), row[7])
        elif tag == "L":
            asts[key].numbers[int(row[2])] = tuple(map(int, row[3:]))
        else:
            raise ValueError(f"Unknown probe record {tag!r}")
    return asts


def signature(kind):
    if kind in CORE_SIGNATURES:
        return CORE_SIGNATURES[kind]
    if kind == "SCIENTIFIC_DYAD" or kind in NUMPY_DYADS:
        return "D"
    if kind == "NUMPY_AVERAGE":
        return "MD"
    if kind in SCIENTIFIC_KINDS or kind in SCIENTIFIC_MONADS:
        return "M"
    raise ValueError(f"Unreviewed verb kind: {kind}")


def literal_id(ast, node):
    _, start, count, _, _ = node
    numbers = [ast.numbers[i] for i in range(start, start + count)]
    # _Value.value promotes the entire noun, not each token independently.
    dtype = max(number[0] for number in numbers)
    dtype_name = ("Bool", "Int64", "Float64")[dtype]
    atoms = [f"0x{bits:016x}" if dtype == 2 else str(integer)
             for _, integer, bits in numbers]
    shape = "scalar" if count == 1 else f"vector[{count}]"
    return f"literal/{dtype_name}/{shape}/" + ",".join(atoms)


class Leaves:
    def __init__(self, kinds, scientific):
        self.kinds = kinds
        self.scientific = scientific

    def identity(self, node):
        kind = self.kinds[node[0]]
        if kind in SCIENTIFIC_KINDS:
            assert node[4] in self.scientific
            return self.scientific[node[4]]
        return kind

    def value(self, ast, index, environment):
        node = ast.nodes[index]
        kind = self.kinds[node[0]]
        _, a, b, c, name = node
        if kind == "NAME":
            if name not in environment:
                raise ValueError(f"Unbound noun {name!r}; host controls cannot be free")
            return set(environment[name])
        if kind == "LITERAL":
            return {literal_id(ast, node)}
        if kind == "MONAD":
            return self.verb(ast, a, Valence.MONAD) | self.value(ast, b, environment)
        if kind == "DYAD":
            return (self.verb(ast, a, Valence.DYAD) | self.value(ast, b, environment)
                    | self.value(ast, c, environment))
        raise ValueError(f"Unclassified noun node {kind}")

    def verb(self, ast, index, valence):
        node = ast.nodes[index]
        kind = self.kinds[node[0]]
        _, a, b, c, _ = node
        M, D = Valence.MONAD, Valence.DYAD
        def call(child, mode):
            return self.verb(ast, child, mode)
        if kind in FREE_VERBS:
            return set()
        if kind == "CONSTANT":
            return self.value(ast, a, {})
        if kind in {"COMPOSE", "ATOP"}:
            leaves = call(a, M) | call(b, valence)
            return leaves | ({"modifier/ATOP/" + valence.value} if kind == "ATOP" else set())
        if kind == "FORK":
            return call(a, valence) | call(b, D) | call(c, valence)
        if kind == "HOOK":
            return call(a, D) | call(b, M)
        if kind == "REFLEX":
            return call(a, D)
        if kind in {"BIND_LEFT", "BIND_RIGHT"}:
            if valence != M:
                raise ValueError("Noun-bound dyad is unsupported")
            noun, verb = (a, b) if kind == "BIND_LEFT" else (b, a)
            return self.value(ast, noun, {}) | call(verb, D)
        if kind == "BOND_VERBS":
            return call(a, valence) | call(b, M)
        if kind in {"INSERT", "PREFIX", "SUFFIX"}:
            # Prefix/suffix monads call the operand monad on each segment;
            # their dyads also call that monad, using the left noun as windows.
            mode = D if kind == "INSERT" else M
            return {"modifier/" + kind + "/" + valence.value} | call(a, mode)
        if kind in {"RANK", "REPEAT"}:
            return {"modifier/" + kind + "/" + valence.value} | call(a, valence) | self.value(ast, b, {})
        if kind == "DOT":
            if valence != D:
                raise ValueError("Dot monad is unsupported")
            return {"modifier/DOT/D"} | call(a, M) | call(b, D)
        if kind == "FLOOD":
            # Not used by a substitution. Runtime policy calls are data-dependent;
            # retain the conjunction schema; do not guess policy dependency valences.
            raise ValueError("Flood dependency analysis requires policy contracts")
        if kind == "DERIVATIVE":
            raise ValueError("Derivative expands generated code and adds a scalar gate; not analyzed")
        if valence.value not in signature(kind):
            raise ValueError(f"Unsupported valence {kind}/{valence.value}")
        leaf = self.identity(node) + "/" + valence.value
        leaves = {leaf}
        # Axis has no standalone AST node; its presence is recorded in a.
        if a:
            if kind not in SCIENTIFIC_KINDS and not kind.startswith(("NUMPY_", "SCIPY_")):
                raise ValueError(f"Unexpected operand on primitive {kind}")
            leaves |= {"modifier/AXIS/" + valence.value} | self.value(ast, a, {})
        return leaves

    def expression(self, ast, valence=None, environment=None):
        if ast.error:
            raise ValueError(ast.error)
        if ast.part == 1:
            assert valence is not None
            return self.verb(ast, ast.root, Valence(valence))
        if ast.part == 2:
            return self.value(ast, ast.root, environment or {})
        raise ValueError("Expression is neither verb nor noun")


def census(asts, kinds, scientific, ordinary, symbols, leaves):
    verbs = defaultdict(list)
    modifiers = defaultdict(list)
    sugar = {}
    punctuation = []
    accepted = set()
    for spelling in sorted(ordinary | set(scientific) | symbols):
        ast = asts["lex:" + spelling]
        if spelling in {"cap", "[:", "group", "end", "(", ")"}:
            punctuation.append(spelling)
            continue
        if spelling == "axis":
            modifiers["AXIS"].append(spelling)
            continue
        if ast.error or len(ast.tokens) != 1:
            assert spelling not in ordinary | set(scientific), (spelling, ast.error)
            continue
        part, code, index, _ = ast.tokens[0]
        if part in {5, 6}:
            punctuation.append(spelling)
            continue
        if part in {3, 4}:
            modifiers[kinds[code]].append(spelling)
            accepted.add(spelling)
            continue
        assert part == 1, (spelling, part)
        node = ast.nodes[index]
        kind = kinds[node[0]]
        if kind == "CAP":
            punctuation.append(spelling)
            continue
        accepted.add(spelling)
        parsed = asts["word:" + spelling]
        assert not parsed.error, (spelling, parsed.error)
        if kind in {"INSERT", "FORK", "BIND_LEFT", "DOT"}:
            sugar[spelling] = {v.value: sorted(leaves.expression(parsed, v))
                               for v in Valence if not (kind == "DOT" and v == Valence.MONAD)
                               and not (kind == "BIND_LEFT" and v == Valence.DYAD)}
        else:
            identity = leaves.identity(node)
            verbs[(identity, kind)].append(spelling)
    assert set(modifiers) == set(MODIFIER_SAMPLES), "Unreviewed or missing modifier"
    for kind in modifiers:
        assert not asts["modifier:" + kind].error, kind
    for operation in scientific.values():
        assert asts["native:" + operation].error, "Native spelling unexpectedly phrase-visible"
    assert len({v for v in scientific.values()}) == len(scientific), "Scientific alias needs review"
    return verbs, modifiers, sugar, punctuation, accepted


def inventory_reconciliation(verbs, sugar, modifiers):
    spellings = {spelling: (identity, signature(kind))
                 for (identity, kind), aliases in verbs.items() for spelling in aliases}
    spellings.update({s: (s, "".join(arms)) for s, arms in sugar.items()})
    spellings.update({s: ("modifier/" + kind, "—")
                      for kind, aliases in modifiers.items() for s in aliases})
    spellings["cap"] = ("syntax/CAP", "syntax")
    rows = []
    covered = set()
    text = (HERE.parent / "inventory.md").read_text()
    for line in text.splitlines():
        match = re.match(r'^\| `([^`]+)` \| (M|D|MD|—|API) \|', line)
        if not match:
            continue
        spelling, declared = match.groups()
        if declared == "API":
            rows.append(dict(word=spelling, declared=declared, disposition="host-only"))
            continue
        if spelling not in spellings:
            rows.append(dict(word=spelling, declared=declared, disposition="not-in-parser"))
            continue
        identity, actual = spellings[spelling]
        disposition = "syntax-only" if actual == "syntax" else "matched"
        if actual not in {declared, "syntax"}:
            disposition = "signature-differs"
        rows.append(dict(word=spelling, declared=declared, actual=actual,
                         identity=identity, disposition=disposition))
        if actual != "syntax":
            covered.update((identity, arm) for arm in declared if arm in actual)
            if actual == "—":
                covered.update((identity, arm) for arm in MODIFIER_SIGNATURES[identity.split("/")[1]])
    missing = []
    for (identity, kind), aliases in verbs.items():
        for arm in signature(kind):
            if (identity, arm) not in covered:
                missing.append(identity + "/" + arm)
    missing += ["modifier/" + k + "/" + arm for k in modifiers
                for arm in MODIFIER_SIGNATURES[k] if ("modifier/" + k, arm) not in covered]
    return dict(rows=rows, parser_targets_absent_from_inventory=sorted(missing),
                disposition_counts=dict(sorted(Counter(r["disposition"] for r in rows).items())))


def build(asts, kinds, scientific, ordinary, symbols, config):
    leaves = Leaves(kinds, scientific)
    verbs, modifiers, sugar, punctuation, accepted = census(
        asts, kinds, scientific, ordinary, symbols, leaves)
    recipes = []
    for recipe in config["recipes"]:
        prefix = "recipe:" + recipe["id"]
        if "phrase" in recipe:
            dependencies = leaves.expression(asts[prefix], recipe["target"].split("/")[-1])
        else:
            environment = {argument: set() for argument in recipe["arguments"]}
            for name, _ in recipe["steps"]:
                environment[name] = leaves.expression(asts[prefix + ":" + name], environment=environment)
            dependencies = environment[recipe["steps"][-1][0]]
        assert not dependencies & set(config["withheld"]), "Recipe depends on a withheld target"
        recipes.append({**recipe, "leaves": sorted(dependencies), "count": len(dependencies),
                        "status": Status.BOUNDED.value})
    by_target = defaultdict(list)
    for recipe in recipes:
        by_target[recipe["target"]].append(recipe["id"])
    targets = []
    for (identity, kind), aliases in sorted(verbs.items()):
        for arm in signature(kind):
            target = identity + "/" + arm
            baseline = Status.FREE if kind in FREE_VERBS else Status.RETAINED
            proposal = baseline
            if target in config["withheld"]:
                proposal = Status.BOUNDED if target in by_target else Status.UNCOVERED
            targets.append(dict(id=target, kind=kind, valence=arm, spellings=aliases,
                                baseline=baseline.value, proposal=proposal.value,
                                recipes=by_target[target]))
    for kind, aliases in sorted(modifiers.items()):
        status = Status.FREE if kind in FREE_MODIFIERS else Status.RETAINED
        for arm in MODIFIER_SIGNATURES[kind]:
            targets.append(dict(id="modifier/" + kind + "/" + arm, kind=kind, valence=arm,
                                spellings=aliases, baseline=status.value,
                                proposal=status.value, recipes=[]))
    for spelling, arms in sorted(sugar.items()):
        for arm, dependencies in arms.items():
            targets.append(dict(id=spelling + "/" + arm, kind="sugar", valence=arm,
                                spellings=[spelling], baseline=Status.EXPANDED.value,
                                proposal=Status.EXPANDED.value, leaves=dependencies,
                                recipes=[]))
    all_ids = {t["id"] for t in targets}
    assert len(all_ids) == len(targets), "Duplicate canonical target"
    assert set(config["withheld"]) <= all_ids, "Unknown withheld target"
    baseline = {t["id"] for t in targets if t["baseline"] == Status.RETAINED.value}
    # Include literals introduced by named sugar, and keep them explicit.
    for arms in sugar.values():
        for dependencies in arms.values():
            assert set(dependencies) - baseline <= {d for d in dependencies if d.startswith("literal/")}
            baseline.update(d for d in dependencies if d.startswith("literal/"))
    proposal = baseline - set(config["withheld"])
    for recipe in recipes:
        proposal.update(recipe["leaves"])
    for target in targets:
        if target["kind"] == "sugar":
            target["unresolved_dependencies"] = sorted(set(target["leaves"]) - proposal)
            if target["unresolved_dependencies"]:
                target["proposal"] = Status.UNCOVERED.value
    unresolved = [t["id"] for t in targets if t["proposal"] in
                  {Status.BOUNDED.value, Status.UNCOVERED.value}]
    controls = [{**c, "leaves": sorted(leaves.expression(asts["control:" + c["id"]], c["valence"]))}
                for c in config["controls"]]
    r = {recipe["id"]: set(recipe["leaves"]) for recipe in recipes}
    unions = {"gather+tally": sorted(r["transpose-gather"] | r["leading-count"]),
              "take+tally": sorted(r["transpose-take"] | r["leading-count"])}
    counts = dict(scientific_spellings=len(scientific),
                  ordinary_word_candidates=len(ordinary),
                  accepted_verb_modifier_spellings=len(accepted) + 1,  # axis is contextual
                  primitive_verb_identities=len(verbs),
                  primitive_verb_spellings=sum(map(len, verbs.values())),
                  primitive_verb_targets=sum(len(signature(k)) for _, k in verbs),
                  modifier_schemas=len(modifiers),
                  modifier_spellings=sum(map(len, modifiers.values())),
                  modifier_targets=sum(len(MODIFIER_SIGNATURES[k]) for k in modifiers),
                  sugar_spellings=len(sugar), sugar_targets=sum(map(len, sugar.values())),
                  target_rows=len(targets), baseline_leaves=len(baseline),
                  proposal_leaves=len(proposal), unresolved_proposal_targets=len(unresolved))
    return dict(base=BASE, counts=counts, targets=targets,
                scope={
                    "literal_family": "All parser-admitted literal nouns and constant verbs remain allowed; only concrete literals introduced by named sugar or recipes enter finite leaf lists.",
                    "modifier_targets": "Valence-specific schemas parameterized by their admitted verb/noun operands, not an enumeration of every derived verb.",
                    "excluded": "Host APIs, CLI statement/control language, parser error text and resource exhaustion equivalence.",
                    "candidate_is_sufficient": False,
                    "minimality_proven": False,
                },
                syntax_only=sorted(punctuation), sugar=sugar,
                recipes=recipes, controls=controls, unions=unions,
                baseline_leaves=sorted(baseline), proposal_leaves=sorted(proposal),
                unresolved_proposal_targets=sorted(unresolved),
                inventory=inventory_reconciliation(verbs, sugar, modifiers))


def markdown(data):
    lines = ["# Generated phrase target/leaf ledger", "",
             "Rebuild with `python3 tests/trials/primitive-basis/phrase-ledger/ledger.py --write`.",
             "Read [README.md](../README.md) for scope, equivalence, evidence and limits. Counts are syntactic,",
             "not a minimum or a semantic independence result.", "", "## Reconciled counts", "",
             "| Census | Count |", "| --- | ---: |"]
    lines += [f"| {key} | {value} |" for key, value in data["counts"].items()]
    lines += ["", "## Bounded recipes", "", "| Recipe | Target | Distinct leaves |",
              "| --- | --- | ---: |"]
    for recipe in data["recipes"]:
        lines.append(f"| {recipe['id']} | {recipe['target']} | {recipe['count']} |")
    lines += ["", "| Pair | Union size |", "| --- | ---: |"]
    lines += [f"| {key} | {len(value)} |" for key, value in data["unions"].items()]
    lines += ["", "## Every canonical target", "",
              "`proposal` withholds both arms of square, double, tally and transpose.",
              "A bounded substitution remains an unresolved whole-domain target. Literal families",
              "and operand-parameterized modifier schemas are not finite enumerations of phrases.", "",
              "| Target | Spellings | Baseline | Proposal | Recipe |",
              "| --- | --- | --- | --- | --- |"]
    for target in data["targets"]:
        aliases = ", ".join("`" + a.replace("|", "&#124;") + "`" for a in target["spellings"])
        lines.append(f"| {target['id']} | {aliases} | {target['baseline']} | {target['proposal']} | "
                     + ", ".join(target["recipes"]) + " |")
    lines += ["", "## Inventory reconciliation", "",
              "Inventory MD rows split into arms; repeated spellings coalesce by parser identity.",
              "API rows are outside the phrase target. cap is syntax, not a callable verb.", "",
              "| Disposition | Rows |", "| --- | ---: |"]
    lines += [f"| {k} | {v} |" for k, v in data["inventory"]["disposition_counts"].items()]
    lines += ["", "| Word | Inventory | Parser | Disposition |", "| --- | --- | --- | --- |"]
    for row in data["inventory"]["rows"]:
        if row["disposition"] not in {"matched", "host-only"}:
            lines.append(f"| {row['word']} | {row['declared']} | {row.get('actual', 'absent')} | {row['disposition']} |")
    lines += ["", "Parser targets absent from inventory: " + ", ".join(
        f"`{t}`" for t in data["inventory"]["parser_targets_absent_from_inventory"]) + ".", ""]
    return "\n".join(lines)


def encoded(data):
    return json.dumps(data, indent=2, ensure_ascii=True) + "\n"


def sha(content):
    return hashlib.sha256(content.encode()).hexdigest()


def replay_source(config):
    """Generate evaluation entry points from the very same billed recipes."""
    lines = ['"""Generated by ledger.py; fixture construction belongs in controls.mojo."""',
             "from mojj import Expr, Noun", "from mojj._session import Session, evaluate", ""]
    for recipe in config["recipes"]:
        arguments = recipe.get("arguments", ["source"] if recipe["target"].endswith("/M")
                               else ["counts", "source"])
        name = "replay_" + recipe["id"].replace("-", "_")
        parameters = ", ".join(a + ": Noun" for a in arguments)
        lines += ["", f"def {name}({parameters}) raises -> Noun:"]
        if "phrase" in recipe:
            method = "monad" if recipe["target"].endswith("/M") else "dyad"
            phrase = json.dumps(recipe["phrase"])
            lines.append(f"    return Expr[{phrase}].{method}({', '.join(arguments)})")
        else:
            lines.append("    var env = Session()")
            lines += [f'    env.assign("{a}", {a}.copy())' for a in arguments]
            for step, phrase in recipe["steps"]:
                lines.append(f'    env.assign("{step}", evaluate[{json.dumps(phrase)}](env))')
            lines.append(f'    return env.lookup("{recipe["steps"][-1][0]}")')
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--write", action="store_true")
    mode.add_argument("--check", action="store_true")
    args = parser.parse_args()
    config = json.loads((HERE / "recipes.json").read_text())
    kinds, scientific, ordinary, symbols = discover()
    requests = requests_for(ordinary, scientific, symbols, config)
    asts, request_text, raw = run_probe(requests)
    data = build(asts, kinds, scientific, ordinary, symbols, config)
    outputs = {"ledger.json": encoded(data), "ledger.md": markdown(data),
               "parser-input.tsv": request_text, "parser-output.tsv": raw,
               "replay.mojo": replay_source(config)}
    sources = ["src/mojj/_syntax.mojo", "src/mojj/_scientific_names.mojo",
               "src/mojj/numpy_unary.mojo", "src/mojj/array_modifiers.mojo",
               "src/mojj/modifiers.mojo", "tests/trials/primitive-basis/inventory.md",
               "src/mojj/_scalar_derivative.mojo", "src/mojj/_seeded_flood.mojo",
               "src/mojj/_session.mojo", "src/mojj/strings.mojo", "src/mojj/_optimizer.mojo",
               "docs/PRIMITIVE-BASIS-COUNTING.md", "docs/SYNTAX.md", "pixi.toml", "pixi.lock",
               *SIGNATURE_SOURCES]
    sources += [str(p.relative_to(ROOT)) for p in sorted(HERE.glob("*.py"))]
    sources += [str(p.relative_to(ROOT)) for p in sorted(HERE.glob("*.mojo"))]
    sources += [str((HERE / "recipes.json").relative_to(ROOT))]
    sources += [str((HERE / "README.md").relative_to(ROOT))]
    sources += [str(p.relative_to(ROOT)) for p in (
        HERE.parent / "copy-gather.mojo", HERE.parent / "copy-gather.mojj",
        HERE.parent / "transpose.mojj", HERE.parent / "tally.mojj",
        HERE.parent / "take-vs-gather.mojj", HERE.parent / "arithmetic.mojj",
        HERE.parent / "run_mojj.py")]
    outputs["manifest.json"] = encoded(dict(
        study_base=BASE,
        command="python3 tests/trials/primitive-basis/phrase-ledger/ledger.py --write",
        sources={p: sha((ROOT / p).read_text()) for p in sorted(set(sources))},
        outputs={p: sha(content) for p, content in outputs.items()}, counts=data["counts"]))
    directory = HERE / "outputs"
    if args.write:
        directory.mkdir(exist_ok=True)
        for name, content in outputs.items():
            (directory / name).write_text(content)
    else:
        mismatches = [name for name, content in outputs.items()
                      if not (directory / name).is_file() or (directory / name).read_text() != content]
        if mismatches:
            raise SystemExit("Stale outputs: " + ", ".join(mismatches))
    print(encoded(data["counts"]), end="")
    print("Outputs " + ("written" if args.write else "reproduced exactly") + " under " + str(directory.relative_to(ROOT)))


if __name__ == "__main__":
    main()
