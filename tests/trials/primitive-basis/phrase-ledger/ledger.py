"""Rebuild a phrase-only census using Mojj's runtime parser, not a Python parser.

Run from any directory: python3 .../phrase-ledger/ledger.py --write (or --check).
No third-party Python packages. All persisted files stay beside this script.
"""
from __future__ import annotations

import argparse
from collections import Counter, defaultdict
from dataclasses import dataclass, field
from enum import Enum, IntEnum
import hashlib
import json
from pathlib import Path
import re
import runpy
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
BASE = "b476752456eb136f9d955a9a43071402b1e30dab"
SYNTAX = ROOT / "src/mojj/_syntax.mojo"


class Valence(str, Enum):
    MONAD = "M"
    DYAD = "D"


class Status(str, Enum):
    RETAINED = "retained"
    FREE = "free-wiring"
    EXPANDED = "syntax-expanded"
    BOUNDED = "bounded-substitution"
    CONDITIONAL = "conditional-substitution"
    CERTIFIED_VALUE = "certified-monadic-value"
    UNCOVERED = "uncovered"


class Evidence(str, Enum):
    FIXTURE = "fixture-only"
    SOURCE = "source-argument-and-fixtures"


class Delegation(str, Enum):
    FIXED_AXIS = "fixed-axis"
    SCIENTIFIC_IDENTITY = "scientific-identity"
    REFLECTED_COMPARISON = "reflected-comparison"


class Reach(str, Enum):
    DIRECT = "direct-call"
    MONADIC = "monadic-contexts"
    CELL = "staged-cell"
    STAGED = "staged-direct"
    NAMED_DYAD = "named-dyadic-arm"


# Reviewed signatures, not inferred from one successful or failing input.
# Match WordRole in _syntax.mojo. The probe records each node's actual
# restriction, including nodes inside authored verbs and syntax expansions.
class WordRole(IntEnum):
    SHARED = 0
    UNARY = 1
    BINARY = 2
    MULTIPLY = 3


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
REQUIRED_TYPED_REPLAYS = frozenset({
    "transpose-packed", "transpose-gather-monad", "transpose-gather-dyad",
    "transpose-axis-order", "transpose-positions",
})


@dataclass
class Ast:
    root: int
    part: int
    error: str
    tokens: list = field(default_factory=list)
    nodes: dict = field(default_factory=dict)
    roles: dict = field(default_factory=dict)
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
    scanner = text.split("    def tokenize", 1)[1].split("    def top(", 1)[0]
    names_text = (ROOT / "src/mojj/_scientific_names.mojo").read_text()
    scientific = dict(re.findall(r'_ScientificName\("([^"]+)", "([^"]+)"\)', names_text))
    operations = set(scientific.values())
    ordinary = set(re.findall(r'\bword == "([^"]+)"', scanner)) - operations
    # Built-ins are now parsed from a definition table before leaf lookup.
    ordinary.update(re.findall(r'_DerivedDefinition\("([^"]+)",', text))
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
        if "rank_adapter" in recipe:
            requests["adapter:" + recipe["id"]] = ("parse", recipe["rank_adapter"])
        if "parser_context" in recipe:
            context = recipe["parser_context"]
            for name, phrase in (("native", context["native"]), ("expanded", recipe["phrase"])):
                wrapped = f"{context['outer']} of (" * context["depth"] + phrase + ")" * context["depth"]
                requests[f"context:{recipe['id']}:{name}"] = ("parse", wrapped)
    for control in config["controls"]:
        requests["control:" + control["id"]] = ("parse", control["phrase"])
    return requests


def trial_source(filename, transform=None):
    """Expand the verb aliases with the CLI's own frontend."""
    sys.path.insert(0, str(ROOT / "bin"))
    try:
        from mojj_prompt import expand_verbs
    finally:
        sys.path.pop(0)

    text = (HERE.parent / filename).read_text(encoding="utf-8")
    if transform:
        # The trial runner modifies sys.path to import its local helpers.
        old_path = sys.path[:]
        try:
            text = runpy.run_path(str(HERE.parent / transform))["transformed"](text)
        finally:
            sys.path[:] = old_path
    declarations, *blocks = re.split(r"(?m)(?=^source is )", text)
    aliases = {}
    for line in declarations.splitlines():
        if line:
            name, source = line.split(" is ", 1)
            aliases[name] = expand_verbs(source, aliases)
    return aliases, blocks, expand_verbs


def trial_steps(trial, arguments):
    """Read the stages after the selected fixture's input assignments."""
    aliases, blocks, expand_verbs = trial_source(trial["file"], trial.get("transform"))
    block = blocks[trial["block"]]
    if "display_result" in trial:
        body, result, reference = block.strip().rsplit("\n", 2)
        if " is " in result or " is " in reference:
            raise ValueError(f"Expected trailing derived and native displays: {trial}")
    else:
        body = block
    assignments = re.findall(r"(?m)^(\w+) is (.+)$", body)
    if {name for name, _ in assignments[:len(arguments)]} != set(arguments):
        raise ValueError(f"Fixture inputs differ from recipe inputs: {trial}")
    stages = [[name, expand_verbs(source, aliases)] for name, source in assignments[len(arguments):]]
    if "display_result" in trial:
        stages.append([trial["display_result"], expand_verbs(result, aliases)])
    return stages


def typed_body(source, declaration):
    lines = source.splitlines()
    matches = [index for index, line in enumerate(lines) if line.strip() == declaration]
    if len(matches) != 1:
        raise ValueError(f"Expected one typed declaration: {declaration}")
    start = matches[0]
    indent = len(lines[start]) - len(lines[start].lstrip())
    body = []
    for line in lines[start + 1:]:
        if not line.strip():
            continue
        if len(line) - len(line.lstrip()) <= indent:
            break
        body.append(line[indent + 4:])
    return body


def stage_assignments(steps):
    return [f'env.assign("{name}", evaluate[{json.dumps(phrase)}](env))'
            for name, phrase in steps]


def verify_typed_replay(recipe, source):
    """Check that the typed transpose evaluator runs the exact billed stages."""
    typed = recipe["typed_replay"]
    steps = recipe["steps"]
    inputs = ["source", *(name for name in recipe["arguments"] if name != "source")]
    preparation = ["var env = Session()"]
    preparation += [f'env.assign("{name}", {name}.copy())' for name in inputs]
    result = f'return env.lookup("{steps[-1][0]}")'
    expected = {}
    if "tail" in typed:
        split = [name for name, _ in steps].index(typed["tail_start"])
        expected[typed["entry"]] = preparation + stage_assignments(steps[:split]) + ["return permute(env)"]
        expected[typed["tail"]] = stage_assignments(steps[split:]) + [result]
    else:
        expected[typed["entry"]] = preparation + stage_assignments(steps) + [result]
    if "driver" in typed:
        expected["def main() raises:"] = [typed["driver"]]
    for declaration, body in expected.items():
        if typed_body(source, declaration) != body:
            raise ValueError(f"Typed replay differs from billed stages for {recipe['id']}: {declaration}")


def resolve_recipes(recipes):
    """Expand staged definitions before parsing so replay and billing use the same phrases."""
    by_id = {recipe["id"]: recipe for recipe in recipes}
    if len(by_id) != len(recipes):
        raise ValueError("Duplicate recipe id")
    resolved = {}

    def resolve(name, visiting):
        if name in visiting:
            raise ValueError("Cyclic recipe reference: " + " -> ".join((*visiting, name)))
        if name not in by_id:
            raise ValueError(f"Unknown recipe reference: {name}")
        if name in resolved:
            return resolved[name]
        recipe = by_id[name].copy()
        if "trial" in recipe:
            trial = recipe["trial"]
            if "verb" in trial:
                aliases, _, _ = trial_source(trial["file"], trial.get("transform"))
                recipe["phrase"] = aliases[trial["verb"]]
            else:
                recipe["steps"] = trial_steps(trial, recipe["arguments"])
        if "extends" in recipe:
            parent = resolve(recipe["extends"], (*visiting, name))
            if recipe["arguments"] != parent.get("arguments"):
                raise ValueError(f"Incompatible input names for recipe {name}")
            recipe["steps"] = [*recipe.get("setup", []), *parent["steps"], *recipe["steps"]]
        if name in REQUIRED_TYPED_REPLAYS and "typed_replay" not in recipe:
            raise ValueError(f"Recipe {name} requires typed_replay evidence")
        if "typed_replay" in recipe:
            source = HERE / recipe["typed_replay"]["file"]
            verify_typed_replay(recipe, source.read_text(encoding="utf-8"))
        resolved[name] = recipe
        return recipe

    return [resolve(recipe["id"], ()) for recipe in recipes]


def staged_leaves(recipe, asts, leaves):
    # Preserve named dependencies while walking the expression DAG. Replay
    # evaluates every stage, so reject dead stages whose errors could be missed.
    environment = {argument: set() for argument in recipe["arguments"]}
    stage_ids = set()
    for name, _ in recipe["steps"]:
        if name in environment:
            raise ValueError(f"Duplicate assignment {name} in {recipe['id']}")
        stage = "stage:" + name
        stage_ids.add(stage)
        ast = asts[f"recipe:{recipe['id']}:{name}"]
        environment[name] = leaves.expression(ast, environment=environment) | {stage}
    result = environment[recipe["steps"][-1][0]]
    if stage_ids - result:
        raise ValueError(f"Unused stages in {recipe['id']}: {sorted(stage_ids - result)}")
    return result - stage_ids


def run_probe(requests):
    content = "".join(key + "\t" + mode + "\t" + source.replace("\n", "\\n") + "\n"
                      for key, (mode, source) in requests.items())
    command = ["pixi", "run", "mojo", "run", "-I", "src",
               str(HERE.relative_to(ROOT) / "probe.mojo")]
    result = subprocess.run(command, input=content.encode("utf-8"), cwd=ROOT,
                            capture_output=True, timeout=180)
    if result.returncode:
        raise RuntimeError("Parser probe failed:\n" + result.stderr[-6000:].decode("utf-8", errors="replace"))
    raw = result.stdout.decode("utf-8")
    asts = decode_probe(raw)
    assert set(asts) == set(requests), "Probe omitted or added a request"
    return asts, content, raw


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
            asts[key].roles[int(row[2])] = WordRole(int(row[8]))
            asts[key].nodes[int(row[2])] = (*map(int, row[3:7]), row[7])
        elif tag == "L":
            asts[key].numbers[int(row[2])] = tuple(map(int, row[3:]))
        else:
            raise ValueError(f"Unknown probe record {tag!r}")
    return asts


def signature(kind, role=WordRole.SHARED):
    if kind in CORE_SIGNATURES:
        if role == WordRole.UNARY:
            return "M"
        if role == WordRole.BINARY:
            return "D"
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

    def identity(self, node, role, valence):
        kind = self.kinds[node[0]]
        # Unary * and sign still select the sign kernel. Unary times
        # multiplies by integer one, so it needs its own retained target.
        if kind == "TIMES" and valence == Valence.MONAD and role != WordRole.MULTIPLY:
            return "SIGN"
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
        if valence.value not in signature(kind, ast.roles[index]):
            raise ValueError(f"Unsupported valence {kind}/{valence.value}")
        leaf = self.identity(node, ast.roles[index], valence) + "/" + valence.value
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
            for arm in signature(kind, ast.roles[index]):
                identity = leaves.identity(node, ast.roles[index], Valence(arm))
                verbs[(identity, kind, arm)].append(spelling)
    assert set(modifiers) == set(MODIFIER_SAMPLES), "Unreviewed or missing modifier"
    for kind in modifiers:
        assert not asts["modifier:" + kind].error, kind
    for operation in scientific.values():
        assert asts["native:" + operation].error, "Native spelling unexpectedly phrase-visible"
    assert len({v for v in scientific.values()}) == len(scientific), "Scientific alias needs review"
    return verbs, modifiers, sugar, punctuation, accepted


def inventory_reconciliation(verbs, sugar, modifiers, text=None):
    by_arm = {}
    for (identity, kind, arm), aliases in verbs.items():
        for spelling in aliases:
            by_arm.setdefault(spelling, {})[arm] = identity
    spellings = {}
    for spelling, identities in by_arm.items():
        arms = "".join(a for a in "MD" if a in identities)
        # A single glyph can refer to different operations at each valence.
        label = "/".join(dict.fromkeys(identities[a] for a in arms))
        spellings[spelling] = (label, arms)
    spellings.update({s: (s, "".join(arms)) for s, arms in sugar.items()})
    spellings.update({s: ("modifier/" + kind, "—")
                      for kind, aliases in modifiers.items() for s in aliases})
    spellings["cap"] = ("syntax/CAP", "syntax")
    rows = []
    covered = set()
    if text is None:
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
            covered.update((by_arm.get(spelling, {}).get(arm, identity), arm)
                           for arm in declared if arm in actual)
            if actual == "—":
                covered.update((identity, arm) for arm in MODIFIER_SIGNATURES[identity.split("/")[1]])
    missing = []
    for identity, _, arm in verbs:
        if (identity, arm) not in covered:
            missing.append(identity + "/" + arm)
    missing += [name + "/" + arm for name, arms in sugar.items() for arm in arms
                if (name, arm) not in covered]
    missing += ["modifier/" + k + "/" + arm for k in modifiers
                for arm in MODIFIER_SIGNATURES[k] if ("modifier/" + k, arm) not in covered]
    return dict(rows=rows, parser_targets_absent_from_inventory=sorted(missing),
                disposition_counts=dict(sorted(Counter(r["disposition"] for r in rows).items())))


def build(asts, kinds, scientific, ordinary, symbols, config):
    leaves = Leaves(kinds, scientific)
    verbs, modifiers, sugar, punctuation, accepted = census(
        asts, kinds, scientific, ordinary, symbols, leaves)
    recipes = []
    withheld = set(config["withheld"])
    conditional = {recipe["target"] for recipe in config["recipes"] if recipe.get("conditional")}
    retained_verb_arms = {
        f"{identity}/{arm}" for identity, kind, arm in verbs if kind not in FREE_VERBS
    }
    if unsupported := (withheld | conditional) - retained_verb_arms:
        raise ValueError(f"Only retained verb arms can be withheld or delegated: {sorted(unsupported)}")
    for recipe in config["recipes"]:
        prefix = "recipe:" + recipe["id"]
        arm = Valence(recipe["target"].rsplit("/", 1)[1])
        if "phrase" in recipe:
            dependencies = leaves.expression(asts[prefix], arm)
        else:
            dependencies = staged_leaves(recipe, asts, leaves)
        adapter = set()
        if "rank_adapter" in recipe:
            adapter = leaves.expression(asts["adapter:" + recipe["id"]], arm)
        if "parser_context" in recipe:
            context = "context:" + recipe["id"]
            if asts[context + ":native"].error or "expression nesting exceeds" not in asts[
                    context + ":expanded"].error:
                raise ValueError(f"Parser-context admission changed for {recipe['id']}")
        billed = dependencies | adapter
        if blocked := billed & (withheld | conditional):
            raise ValueError(f"Recipe {recipe['id']} depends on withheld targets: {sorted(blocked)}")
        recipes.append({**recipe, "form": "callable" if "phrase" in recipe else "staged",
                        "claim": Evidence(recipe.get("claim", Evidence.FIXTURE)).value,
                        "reach": Reach(recipe.get("reach", Reach.DIRECT)).value,
                        "body_leaves": sorted(dependencies), "adapter_leaves": sorted(adapter),
                        "leaves": sorted(billed), "count": len(billed),
                        "status": (Status.CONDITIONAL if recipe.get("conditional") else Status.BOUNDED).value})
    by_target = defaultdict(list)
    for recipe in recipes:
        by_target[recipe["target"]].append(recipe["id"])
    targets = []
    for (identity, kind, arm), aliases in sorted(verbs.items(), key=lambda item: item[0][:2]):
        target = identity + "/" + arm
        baseline = Status.FREE if kind in FREE_VERBS else Status.RETAINED
        proposal = baseline
        if target in withheld:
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
            target = spelling + "/" + arm
            targets.append(dict(id=target, kind="sugar", valence=arm,
                                spellings=[spelling], baseline=Status.EXPANDED.value,
                                proposal=Status.EXPANDED.value, leaves=dependencies,
                                recipes=by_target[target]))
    all_ids = {t["id"] for t in targets}
    assert len(all_ids) == len(targets), "Duplicate canonical target"
    assert set(by_target) <= all_ids, "Recipe for unknown target"
    baseline = {t["id"] for t in targets if t["baseline"] == Status.RETAINED.value}
    # Include literals introduced by named sugar, and keep them explicit.
    for arms in sugar.values():
        for dependencies in arms.values():
            assert set(dependencies) - baseline <= {d for d in dependencies if d.startswith("literal/")}
            baseline.update(d for d in dependencies if d.startswith("literal/"))
    retained = baseline - withheld
    proposal = retained.copy()
    for recipe in recipes:
        unknown = {leaf for leaf in recipe["leaves"] if leaf not in retained
                   and not leaf.startswith("literal/")}
        if unknown:
            raise ValueError(f"Recipe {recipe['id']} uses unknown leaves: {sorted(unknown)}")
        if not recipe.get("conditional"):
            proposal.update(recipe["leaves"])
    delegations = [recipe for recipe in recipes if recipe.get("conditional")]
    for recipe in delegations:
        Delegation(recipe["conditional"])

    def delegation_union(selected):
        targets = {recipe["target"] for recipe in selected}
        required = {leaf for recipe in selected for leaf in recipe["leaves"]}
        counts = {
            label: len((population - targets) | required)
            for label, population in (("baseline", baseline),
                                      ("without_recipe_literals", retained), ("expanded", proposal))
        }
        return dict(targets=sorted(targets), leaves=sorted(required), counts=counts)

    fixed_axis = [recipe for recipe in delegations if recipe["conditional"] == Delegation.FIXED_AXIS]
    reflected = [recipe for recipe in delegations if recipe["conditional"] == Delegation.REFLECTED_COMPARISON]
    without_reflected = [recipe for recipe in delegations if recipe["conditional"] != Delegation.REFLECTED_COMPARISON]
    value_certificates = {}
    for recipe in recipes:
        if recipe.get("value_certified"):
            name = recipe["target"]
            if (name in value_certificates or not name.endswith("/M")
                    or recipe["form"] != "callable" or recipe["claim"] != Evidence.SOURCE.value
                    or recipe["reach"] != Reach.MONADIC.value or recipe.get("conditional")):
                raise ValueError(f"Invalid monadic value certificate: {recipe['id']}")
            value_certificates[name] = set(recipe["leaves"])
    for target in targets:
        name = target["id"]
        if target["kind"] == "sugar":
            target["unresolved_dependencies"] = sorted(set(target["leaves"]) - proposal)
            if target["unresolved_dependencies"]:
                target["proposal"] = (Status.BOUNDED if target["recipes"] else Status.UNCOVERED).value
            expanded = set().union(*(value_certificates.get(leaf, {leaf}) for leaf in target["leaves"]))
            if name in value_certificates and value_certificates[name] != expanded:
                raise ValueError(f"Monadic value certificate differs from expanded sugar: {name}")
            target["value_leaves"] = sorted(expanded)
            target["unresolved_value_dependencies"] = sorted(expanded - proposal)
        if name in value_certificates:
            target["value_proposal"] = Status.CERTIFIED_VALUE.value
            target["value_leaves"] = sorted(value_certificates[name])
        else:
            target["value_proposal"] = target["proposal"]
    unresolved = [t["id"] for t in targets if t["proposal"] in
                  {Status.BOUNDED.value, Status.UNCOVERED.value}]
    unresolved_values = [name for name in unresolved if name not in value_certificates]
    controls = []
    for control in config["controls"]:
        ast = asts["control:" + control["id"]]
        expected_error = control.get("expected_leaf_error")
        try:
            bill = sorted(leaves.expression(ast, control["valence"]))
        except ValueError as error:
            if str(error) != expected_error:
                raise
            bill = []
        else:
            if expected_error:
                raise ValueError(f"Control {control['id']} now has a leaf bill")
        controls.append({**control, "leaves": bill})
    r = {recipe["id"]: set(recipe["leaves"]) for recipe in recipes}
    unions = {"gather+tally": sorted(r["transpose-gather"] | r["leading-count"]),
              "take+tally": sorted(r["transpose-take"] | r["leading-count"]),
              "arithmetic-direct": sorted(r["square-reflex"] | r["double-reflex"]
                                          | r["nand-via-and"] | r["nor-via-or"]),
              "arithmetic-atomic-monads": sorted(r["square-atomic"] | r["double-atomic"]),
              "reflected-comparison-dyads": sorted(r["greater-via-reflected-less"]
                                                   | r["greater-equal-via-reflected-less-equal"])}
    counts = dict(scientific_spellings=len(scientific),
                  ordinary_word_candidates=len(ordinary),
                  accepted_verb_modifier_spellings=len(accepted) + 1,  # axis is contextual
                  primitive_verb_identities=len({identity for identity, _, _ in verbs}),
                  primitive_verb_spellings=len({word for words in verbs.values() for word in words}),
                  primitive_verb_targets=len(verbs),
                  modifier_schemas=len(modifiers),
                  modifier_spellings=sum(map(len, modifiers.values())),
                  modifier_targets=sum(len(MODIFIER_SIGNATURES[k]) for k in modifiers),
                  sugar_spellings=len(sugar), sugar_targets=sum(map(len, sugar.values())),
                  target_rows=len(targets), baseline_leaves=len(baseline),
                  withheld_targets=len(withheld), retained_without_recipe_literals=len(retained),
                  proposal_leaves=len(proposal), unresolved_value_targets=len(unresolved_values),
                  unresolved_proposal_targets=len(unresolved))
    return dict(base=BASE, counts=counts, targets=targets,
                scope={
                    "literal_family": "All parser-admitted literal nouns and constant verbs remain allowed; only concrete literals introduced by named sugar or recipes enter finite leaf lists.",
                    "modifier_targets": "Valence-specific schemas parameterized by their admitted verb/noun operands, not an enumeration of every derived verb.",
                    "excluded": "Host APIs, CLI statement/control language, parser error text and resource exhaustion equivalence.",
                    "monadic_value_certificates": "Numeric outcomes and monadic rank on canonical dense nouns with representable intermediates. Arithmetic and mean optimizer bit checks use the pinned arm64 macOS build.",
                    "candidate_is_sufficient": False,
                    "minimality_proven": False,
                },
                syntax_only=sorted(punctuation), sugar=sugar,
                recipes=recipes, controls=controls, unions=unions,
                conditional_fixed_axis=delegation_union(fixed_axis),
                conditional_flips_and_conjugate=delegation_union(without_reflected),
                conditional_reflected_comparisons=delegation_union(reflected),
                conditional_named_delegations=delegation_union(delegations),
                proposal_recipe_literals=sorted(proposal - retained),
                baseline_leaves=sorted(baseline), proposal_leaves=sorted(proposal),
                unresolved_proposal_targets=sorted(unresolved),
                unresolved_value_targets=sorted(unresolved_values),
                inventory=inventory_reconciliation(verbs, sugar, modifiers))


def markdown(data):
    lines = ["# Generated phrase target/leaf ledger", "",
             "Rebuild with `python3 tests/trials/primitive-basis/phrase-ledger/ledger.py --write`.",
             "Read [README.md](../README.md) for scope, equivalence, evidence and limits. Minimality and",
             "semantic independence remain open. The proposal includes all regular recorded",
             "witnesses and their rank adapters, including alternative recipes for the same target.",
             "", "## Reconciled counts", "",
             "| Census | Count |", "| --- | ---: |"]
    lines += [f"| {key} | {value} |" for key, value in data["counts"].items()]
    lines += ["", "## Recorded recipes", "",
              "| Recipe | Target | Form | Reach | Evidence | Body leaves | Adapter leaves | Total |",
              "| --- | --- | --- | --- | --- | ---: | ---: | ---: |"]
    for recipe in data["recipes"]:
        lines.append(f"| {recipe['id']} | {recipe['target']} | {recipe['form']} | {recipe['reach']} | "
                     f"{recipe['claim']} | {len(recipe['body_leaves'])} | "
                     f"{len(recipe['adapter_leaves'])} | {recipe['count']} |")
    lines += ["", "Rank adapter counts bill the parsed rank schema and control literal. "
              "Typed wrappers apply those ranks around the staged cell bodies.",
              "", "| Recipe group | Union size |", "| --- | ---: |"]
    lines += [f"| {key} | {len(value)} |" for key, value in data["unions"].items()]
    fixed_axis = data["conditional_fixed_axis"]["counts"]
    flips_and_conjugate = data["conditional_flips_and_conjugate"]["counts"]
    reflected = data["conditional_reflected_comparisons"]["counts"]
    combined = data["conditional_named_delegations"]["counts"]
    lines += ["", "## Conditional named delegation", "",
              "The native fixed-axis helpers delegate to the same retained axis kernel. "
              "The two Float64 identity words use the same unary evaluation hooks. "
              "The comparison adapters swap atoms after public agreement and keep both public verb shells. "
              "Each profile assumes preservation of public identity and behavior.",
              "", "| Population | Delegations off | Fixed-axis pair | Flips and conjugate | Reflected pair only | All five |",
              "| --- | ---: | ---: | ---: | ---: | ---: |"]
    for label, count in (("baseline", "baseline_leaves"),
                         ("without_recipe_literals", "retained_without_recipe_literals"),
                         ("expanded", "proposal_leaves")):
        lines.append(f"| {label} | {data['counts'][count]} | {fixed_axis[label]} | "
                     f"{flips_and_conjugate[label]} | {reflected[label]} | {combined[label]} |")
    lines += ["", "## NumPy average comparison controls", "",
              "These parser bills accompany native value and admission counterexamples. "
              "The controls do not contribute leaves to any proposal.", "",
              "| Expression | Valence | Billed leaves or admission |", "| --- | --- | --- |"]
    for control in data["controls"]:
        if control.get("comparison"):
            bill = control.get("expected_leaf_error") or ", ".join(f"`{leaf}`" for leaf in control["leaves"])
            lines.append(f"| `{control['phrase']}` | {control['valence']} | {bill} |")
    lines += ["", "## Every canonical target", "",
              "`proposal` withholds square/NAND, double/NOR, tally/copy and both transpose arms.",
              "A bounded substitution remains an unresolved whole-domain target. Literal families",
              "and operand-parameterized modifier schemas are not finite enumerations of phrases.", "",
              "| Target | Spellings | Baseline | Proposal | Value proposal | Recipe |",
              "| --- | --- | --- | --- | --- | --- |"]
    for target in data["targets"]:
        aliases = ", ".join("`" + a.replace("|", "&#124;") + "`" for a in target["spellings"])
        lines.append(f"| {target['id']} | {aliases} | {target['baseline']} | "
                     f"{target['proposal']} | {target['value_proposal']} | "
                     + ", ".join(target["recipes"]) + " |")
    lines += ["", "## Inventory reconciliation", "",
              "Inventory MD rows split into arms; spellings coalesce by operation and arm.",
              "API rows are outside the phrase target. cap is syntax, not a callable verb.", "",
              "| Disposition | Rows |", "| --- | ---: |"]
    lines += [f"| {k} | {v} |" for k, v in data["inventory"]["disposition_counts"].items()]
    lines += ["", "| Word | Inventory | Parser | Disposition |", "| --- | --- | --- | --- |"]
    for row in data["inventory"]["rows"]:
        if row["disposition"] not in {"matched", "host-only"}:
            lines.append(f"| {row['word']} | {row['declared']} | {row.get('actual', 'absent')} | {row['disposition']} |")
    absent = data["inventory"]["parser_targets_absent_from_inventory"]
    names = ", ".join(f"`{t}`" for t in absent) or "none"
    lines += ["", f"Parser targets absent from inventory: {names}.", ""]
    return "\n".join(lines)


def encoded(data):
    return json.dumps(data, indent=2, ensure_ascii=True) + "\n"


def sha(content):
    return hashlib.sha256(content).hexdigest()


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
            lines.extend("    " + assignment for assignment in stage_assignments(recipe["steps"]))
            lines.append(f'    return env.lookup("{recipe["steps"][-1][0]}")')
    return "\n".join(lines) + "\n"


def manifest_sources(recipes, control_evidence=()):
    sources = ["src/mojj/_syntax.mojo", "src/mojj/_scientific_names.mojo", "src/mojj/_recipes.mojo",
               "src/mojj/numpy_unary.mojo", "src/mojj/array_modifiers.mojo",
               "src/mojj/_verb_base.mojo", "src/mojj/_atomic.mojo", "src/mojj/nouns.mojo",
               "src/mojj/_noun_storage.mojo", "src/mojj/_numpy_layout.mojo",
               "src/mojj/numpy_permutations.mojo", "src/mojj/numpy_scans.mojo", "src/mojj/numpy_sort.mojo",
               "src/mojj/modifiers.mojo", "tests/trials/primitive-basis/inventory.md",
               "src/mojj/_scalar_derivative.mojo", "src/mojj/_seeded_flood.mojo",
               "src/mojj/_session.mojo", "src/mojj/strings.mojo", "src/mojj/_optimizer.mojo",
               "docs/PRIMITIVE-BASIS-COUNTING.md", "docs/SYNTAX.md", "pixi.toml", "pixi.lock",
               *SIGNATURE_SOURCES]
    sources += [str(p.relative_to(ROOT)) for p in sorted(HERE.glob("*.py"))]
    sources += [str(p.relative_to(ROOT)) for p in sorted(HERE.glob("*.mojo"))]
    sources += [str(p.relative_to(ROOT)) for p in sorted(HERE.glob("*.mojo.in"))]
    sources += [str((HERE / "recipes.json").relative_to(ROOT))]
    sources += [str((HERE / "README.md").relative_to(ROOT))]
    sources += ["bin/mojj_prompt.py"]
    sources += [str((HERE.parent / name).relative_to(ROOT)) for name in ("arithmetic.mojj", "run_mojj.py")]
    for recipe in recipes:
        evidence = recipe["evidence"]
        if "trial" in recipe:
            evidence = [*evidence, "../" + recipe["trial"]["file"]]
            if "transform" in recipe["trial"]:
                evidence.append("../" + recipe["trial"]["transform"])
        if "typed_replay" in recipe:
            evidence = [*evidence, recipe["typed_replay"]["file"]]
        sources.extend(str((HERE / path).resolve(strict=True).relative_to(ROOT)) for path in evidence)
    sources.extend(str((HERE / path).resolve(strict=True).relative_to(ROOT)) for path in control_evidence)
    return sorted(set(sources))


def source_hashes(root, sources):
    return {path: sha((root / path).read_bytes()) for path in sources}


def check_outputs(directory, outputs):
    mismatches = [name for name, content in outputs.items()
                  if not (directory / name).is_file() or (directory / name).read_bytes() != content]
    if mismatches:
        raise SystemExit("Stale outputs: " + ", ".join(mismatches))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--write", action="store_true")
    mode.add_argument("--check", action="store_true")
    args = parser.parse_args()
    recipe_file = HERE / "recipes.json"
    recipe_bytes = recipe_file.read_bytes()
    config = json.loads(recipe_bytes)
    sources = manifest_sources(config["recipes"], config["control_evidence"])
    hashes = source_hashes(ROOT, sources)
    if hashes[str(recipe_file.relative_to(ROOT))] != sha(recipe_bytes):
        raise SystemExit("Ledger recipes changed during generation. Rerun with stable inputs.")
    config["recipes"] = resolve_recipes(config["recipes"])
    kinds, scientific, ordinary, symbols = discover()
    requests = requests_for(ordinary, scientific, symbols, config)
    asts, request_text, raw = run_probe(requests)
    data = build(asts, kinds, scientific, ordinary, symbols, config)
    generated = {"ledger.json": encoded(data), "ledger.md": markdown(data),
                 "parser-input.tsv": request_text, "parser-output.tsv": raw,
                 "replay.mojo": replay_source(config)}
    outputs = {name: content.encode("utf-8") for name, content in generated.items()}
    outputs["manifest.json"] = encoded(dict(
        study_base=BASE,
        command="python3 tests/trials/primitive-basis/phrase-ledger/ledger.py --write",
        sources=hashes,
        outputs={p: sha(content) for p, content in outputs.items()}, counts=data["counts"])).encode("utf-8")
    if source_hashes(ROOT, sources) != hashes:
        raise SystemExit("Ledger sources changed during generation. Rerun with stable inputs.")
    directory = HERE / "outputs"
    if args.write:
        directory.mkdir(exist_ok=True)
        for name, content in outputs.items():
            (directory / name).write_bytes(content)
    else:
        check_outputs(directory, outputs)
    print(encoded(data["counts"]), end="")
    print("Outputs " + ("written" if args.write else "reproduced exactly") + " under " + str(directory.relative_to(ROOT)))


if __name__ == "__main__":
    main()
