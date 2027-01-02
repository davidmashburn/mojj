"""Inventory executable reference bodies separately from primitive elimination.

The Mojo probe reads the ordered _BODIES table and parses the registered
targets and bodies. The parser expands sugar before the inventory counts leaves.
See outputs/ledger.md for the separate inventory of inline definitions.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from graphlib import CycleError, TopologicalSorter
import subprocess

import ledger
import literal_basis


PROBE_REQUEST = "reference-bodies\treferences\t\n"
PROBE = str(ledger.HERE.relative_to(ledger.ROOT) / "probe.mojo")
OUTPUTS = ledger.HERE / "outputs"
REPORT = "reference-bodies"
REFERENCE_TAG = "R"


@dataclass(frozen=True)
class Definition:
    index: int
    arm: ledger.Valence
    word: str
    forwards_axis: bool
    paired_bits: bool
    phrase: str
    integral_phrase: str | None = None
    boolean_phrase: str | None = None

    def bodies(self):
        yield "body", self.phrase
        if self.integral_phrase is not None:
            yield "integral", self.integral_phrase
        if self.boolean_phrase is not None:
            yield "boolean", self.boolean_phrase

    def key(self, part):
        return f"reference:{self.index}:{part}"


MASK_ARITHMETIC = {"numpy.add", "numpy.multiply"}


def valid_alternatives(fields):
    if len(fields) == 7:
        return True
    if not all(field.strip() for field in fields[7:]):
        return False
    if fields[2] == ledger.Valence.MONAD:
        return True
    if fields[2] != ledger.Valence.DYAD:
        return False
    if fields[3] == "max":
        return len(fields) == 9
    if fields[3] == "plus":
        return len(fields) == 8
    return fields[3] in MASK_ARITHMETIC and len(fields) == 9 and fields[6] == fields[7]


def decode(raw):
    definitions = []
    ast_lines = []
    for line in raw.splitlines():
        fields = line.split("\t")
        if fields[0] != REFERENCE_TAG:
            # Captured TSV omits the empty final diagnostic on successful parses.
            if fields[0] == "P" and len(fields) == 4:
                line += "\t"
            ast_lines.append(line)
            continue
        if (len(fields) not in (7, 8, 9) or not set(fields[4:6]) <= {"0", "1"}
                or not valid_alternatives(fields)):
            raise ValueError("Invalid reference metadata: " + line)
        _, index, arm, word, axis, paired, phrase = fields[:7]
        definitions.append(Definition(int(index), ledger.Valence(arm), word, axis == "1", paired == "1",
                                      phrase, *fields[7:]))
    if not definitions:
        raise ValueError("No executable reference bodies returned by the Mojo probe")
    if len({d.index for d in definitions}) != len(definitions):
        raise ValueError("Duplicate reference index")
    if len({(d.word, d.arm) for d in definitions}) != len(definitions):
        raise ValueError("Duplicate reference word and valence")
    return definitions, ledger.decode_probe("\n".join(ast_lines))


def build(definitions, asts, leaves):
    expected = {d.key("target") for d in definitions}
    expected.update(d.key(part) for d in definitions for part, _ in d.bodies())
    if set(asts) != expected:
        raise ValueError("Reference target/body ASTs differ from the metadata")
    rows = []
    for definition in definitions:
        target_ast = asts[definition.key("target")]
        body_asts = [asts[definition.key(part)] for part, _ in definition.bodies()]
        if target_ast.error or any(ast.error for ast in body_asts):
            raise ValueError("Invalid reference syntax for " + definition.word)
        if target_ast.part != 1 or any(ast.part != 1 for ast in body_asts):
            raise ValueError("Reference targets and bodies must be verbs")
        targets = leaves.expression(target_ast, definition.arm)
        if len(targets) != 1:
            raise ValueError("Reference target must name one retained verb arm")
        target = next(iter(targets))
        dependencies = set().union(*(leaves.expression(ast, definition.arm) for ast in body_asts))
        row = dict(id=target, word=definition.word, valence=definition.arm.value,
                   body_index=definition.index, phrase=definition.phrase,
                   forwards_axis=definition.forwards_axis, paired_bits=definition.paired_bits,
                   body_leaves=sorted(dependencies))
        for part, phrase in definition.bodies():
            if part != "body":
                row[part + "_phrase"] = phrase
        rows.append(row)
    by_target = {row["id"]: row for row in rows}
    if len(by_target) != len(rows):
        raise ValueError("Duplicate canonical reference target")
    graph = {row["id"]: set(row["body_leaves"]) & by_target.keys() for row in rows}
    try:
        TopologicalSorter(graph).prepare()
    except CycleError as error:
        raise ValueError("Cyclic reference bodies") from error
    for target, dependencies in graph.items():
        if any(by_target[dep]["body_index"] >= by_target[target]["body_index"]
               for dep in dependencies):
            raise ValueError("Forward reference in body of " + target)

    expanded = {}

    def terminals(target):
        if target not in by_target:
            return {target}
        if target not in expanded:
            expanded[target] = set().union(*(terminals(dep) for dep in by_target[target]["body_leaves"]))
        return expanded[target]

    for row in rows:
        row["reference_dependencies"] = sorted(graph[row["id"]])
        row["terminal_leaves"] = sorted(terminals(row["id"]))
        row["body_leaf_count"] = len(row["body_leaves"])
        row["terminal_leaf_count"] = len(row["terminal_leaves"])
    union = sorted(set().union(*(set(row["terminal_leaves"]) for row in rows)))
    reverse = [dict(id=leaf, used_by=sorted(row["id"] for row in rows
                                          if leaf in row["terminal_leaves"])) for leaf in union]
    return dict(counts=dict(reference_bodies=len(rows),
                            distinct_body_leaves=len(set().union(*(set(row["body_leaves"]) for row in rows))),
                            terminal_leaves=len(union)),
                definitions=rows, terminals=reverse)


def inventory(definitions, asts, leaves, sources):
    constants = {key: asts[key] for key in sources if key in asts}
    data = build(definitions, {k: v for k, v in asts.items() if k not in sources}, leaves)
    data["literal_basis"] = literal_basis.expand(data, constants, leaves, sources)
    return data


def definition_levels(rows):
    """Group names by their longest chain of named dependencies."""
    depths = {}
    levels = {}
    for row in sorted(rows, key=lambda item: item["body_index"]):
        depth = 1 + max((depths[dep] for dep in row["reference_dependencies"]), default=0)
        depths[row["id"]] = depth
        levels.setdefault(depth, []).append(row)
    return levels


def markdown(data):
    counts = data["counts"]
    lines = [
        "# Dependencies of executable reference bodies", "",
        f"{counts['reference_bodies']} named reference bodies use "
        f"{counts['terminal_leaves']} distinct terminal leaves after expansion.", "",
        "Each row shows how `Expr[..., optimize=False]` evaluates one name. "
        "The [body table](../../../../../src/mojj/_recipes.mojo) combines selected "
        "recipe phrases with arithmetic, logical and structural definitions. The Mojo parser expands built-in sugar. "
        "The [leaf rules](../README.md#leaf-rules-and-expansion) count each "
        "distinct valence and literal once and omit free wiring. For example, "
        "`nor` is the dyad `DOUBLE/D`. A projection like `right` needs no leaves.", "",
        "Where a name has several phrases, the input type selects one after "
        "validation. The ledger includes leaves from every alternative, "
        "even if a particular call uses only one. "
        "Body leaves can include earlier "
        "names in this table. Terminal leaves are what remains after recursively "
        "expanding those names for unqualified calls. A forwarded axis reaches "
        "each reduction in the body. The whole-array definitions of `numpy.flip`, "
        "`numpy.all`, `numpy.count_nonzero`, `numpy.min` and `numpy.nanmin` apply only without an axis. For instance, `numpy.any axis 0` "
        "uses native `numpy.all axis 0` on the negated input.", "",
        "With no axis, `numpy.diff` compares neighbors in the last dimension. "
        "Empty inputs, Int64 overflow and selected axes use native differences. "
        "The name wraps Int64 differences even though written `minus` checks overflow.", "",
        "For `numpy.trapezoid`, [rowArea](../../sampled.mojj) sums the averages of adjacent "
        "pairs within each last-axis row. The name retains native validation. Empty inputs, "
        "nonfinite samples and selected or inherited axes use the native kernel.", "",
        "For [ordinary maximum](../../strict-maximum.mojj), promote each agreed pair "
        "before reversing the order. Int64 uses reflection around −½, Float64 uses "
        "sign reversal and two bits use `or`. Strict minimum picks the right value "
        "on a tie or unordered comparison, including its exact NaN payload.", "",
        "For [addition](../../checked-addition.mojj), leading agreement supplies each pair. "
        "With a Float64 operand, promote the other atom before negation. Nonfinite pairs "
        "use native addition. Vector sums with NaNs share the native right fold. On integers, `_1 bind minus` reflects the whole signed range "
        "onto itself, so only the middle subtraction can overflow.", "",
        "For `numpy.add`, `numpy.subtract`, `numpy.multiply` and `numpy.divide`, "
        "trailing-axis broadcasting supplies the atom pairs. Division requires two Float64 nouns. "
        "Two masks use `or` for addition and `and` for multiplication. Subtraction rejects two masks. "
        "A mask paired with an integer contributes zero or one. "
        "On checked integer overflow, the whole operation retries with "
        "[wrapping arithmetic](../../../lean-rewrite-checks/README.md#multiplying-broadcast-pairs).", "",
        "For paired bits, the named word checks shape agreement first, then converts "
        "each participating pair to two bits. Empty results need no bit conversions. "
        "The four Boolean phrases reduce to less-than and one only after this conversion.", "",
        "For [`iota`](../../iota-digits.mojj), the name converts controls to signed Int64 "
        "extents. The [digit fold](../../../lean-rewrite-checks/AxisDigits.lean) counts up "
        "from the smaller of the extent and −1, then drops the seed and takes absolute values. "
        "The evaluator keeps the native rank driver for framed controls. Zero widths, widths "
        "above 256 and grids larger than 4,096 atoms use the native loop.", "",
        "For [`transpose`](../../transpose-fold.mojj), each axis prepends one dimension to "
        "the address grid. The table uses the dyadic form of `insert`. Identity permutations, "
        "empty arrays and oversized grids use native transpose. The [fold proof](../../../lean-rewrite-checks/TransposeFold.lean) "
        "covers every valid output coordinate.", "",
        "For `drop`, the name applies cell ranks and converts the counts to an Int64 list. "
        "The [trial](../../drop-take.mojj) names the repeated parts of its phrase.", "",
        "For `numpy.mean` and `numpy.var`, the [whole-array definitions](../../centered.md) "
        "divide by the atom count and use the same pairwise sum for the original "
        "values and their squared deviations. Empty arrays and selected or inherited "
        "axes use native reductions. Variance also uses its native reduction on "
        "nonfinite inputs.", "",
        "For `numpy.min`, the [two folds](../../signed-minimum.mojj) take the strict minimum "
        "of the values and of their unit signs. Copying the latter sign makes negative zero "
        "win a tie in either order. Empty inputs, NaNs and selected or inherited axes "
        "use the native reduction.", "",
        "For `numpy.minimum`, the [pair reduction](../../pair-min.mojj) preserves result bits. "
        "A signaling NaN anywhere on the right selects native minimum to preserve "
        "exception flags. This fallback is outside the phrase count.", "",
        "For `scipy.special.log_expit`, the [log sigmoid](../../log-sigmoid.md) "
        "subtracts a small correction from the negative part of the input. "
        "A NaN selects the native word to preserve result bits and exception flags.", "",
        "For `numpy.nanmin`, the [whole-array phrase](../../skip-minimum.mojj) replaces "
        "NaNs with positive infinity unless every atom is NaN. Empty inputs and "
        "signaling NaNs use the native kernel to preserve errors and exception flags.", "",
        "Each name still supplies its public ranks, domain checks, description and "
        "diagnostics. Optimized calls can use native code. The [inline substitution "
        "counts](ledger.md) and [trial witnesses](witnesses.md) answer separate questions. "
        "These dependencies alone establish neither irreducibility nor complete "
        "elimination of a primitive.", "",
        *literal_basis.report(data["literal_basis"]),
        "## Reading order", "",
        "Level 1 uses only the [terminal dependencies](#terminal-dependencies) and wiring. "
        "Each subsequent level introduces names that need earlier definitions. "
        "For example, `and` gives us `nand`, then `or`, then `nor`. "
        "A name appears one level after its deepest dependency across all input types. "
        "An optimized call can skip intermediate steps.", "",
        "| Level | One argument | Two arguments |",
        "| --- | --- | --- |",
    ]
    for depth, rows in sorted(definition_levels(data["definitions"]).items()):
        cells = [
            ", ".join(f"`{row['word']}`" for row in rows if row["valence"] == arm) or "—"
            for arm in (ledger.Valence.MONAD, ledger.Valence.DYAD)
        ]
        lines.append(f"| {depth} | {cells[0]} | {cells[1]} |")
    lines += [
        "", "## Definitions", "",
        "| Named target | Written body | Optional axis forwarded | Paired bits | Body leaves | Terminal leaves |",
        "| --- | --- | --- | --- | --- | --- |",
    ]
    for row in data["definitions"]:
        display = ", ".join(f"`{leaf}`" for leaf in row["body_leaves"])
        terminal = ", ".join(f"`{leaf}`" for leaf in row["terminal_leaves"])
        axis = "yes" if row["forwards_axis"] else "no"
        paired = "yes" if row["paired_bits"] else "no"
        body = f"`{row['phrase']}`"
        if row["word"] in MASK_ARITHMETIC:
            body = f"{body} for numeric pairs<br>`{row['boolean_phrase']}` for two masks"
        elif row["id"] == "PLUS/D":
            body = f"{body} for finite Float64 pairs<br>`{row['integral_phrase']}` for Int64 and Bool pairs"
        elif "boolean_phrase" in row:
            body = (f"{body} for Float64<br>`{row['integral_phrase']}` for Int64"
                    f"<br>`{row['boolean_phrase']}` for Bool")
        elif "integral_phrase" in row:
            body = f"{body} for Float64<br>`{row['integral_phrase']}` for other accepted inputs"
        lines.append(f"| `{row['word']}/{row['valence']}` | {body} | "
                     f"{axis} | {paired} | {display or 'none'} | {terminal or 'none'} |")
    lines += ["", "## Terminal dependencies", "",
              "| Terminal leaf | Reference targets requiring it |", "| --- | --- |"]
    for row in data["terminals"]:
        targets = ", ".join(f"`{target}`" for target in row["used_by"])
        lines.append(f"| `{row['id']}` | {targets} |")
    return "\n".join(lines) + "\n"


def source_paths():
    sources = ["src/mojj/_syntax.mojo", "src/mojj/_scientific_names.mojo",
               "src/mojj/_recipes.mojo", "src/mojj/strings.mojo", "src/mojj/_atomic.mojo",
               "src/mojj/predicates.mojo",
               *ledger.SIGNATURE_SOURCES, "pixi.toml", "pixi.lock"]
    sources.extend(str((ledger.HERE / name).relative_to(ledger.ROOT))
                   for name in ("ledger.py", "probe.mojo", "reference_bodies.py", "README.md"))
    sources.extend(str(file.relative_to(ledger.ROOT)) for file in
                   (ledger.HERE / "literal_basis.py", literal_basis.TRIAL))
    return sorted(sources)


def run_probe(phrases, mojo=None):
    command = [str(mojo)] if mojo else ["pixi", "run", "mojo"]
    command += ["run", "-I", "src", PROBE]
    request = PROBE_REQUEST + "".join(f"{key}\tparse\t{body}\n" for key, body in phrases.items())
    result = subprocess.run(command, input=request, cwd=ledger.ROOT,
                            text=True, capture_output=True, timeout=180)
    if result.returncode:
        raise RuntimeError("Reference parser probe failed:\n" + result.stderr[-6000:])
    return result.stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--write", action="store_true")
    action.add_argument("--check", action="store_true")
    parser.add_argument("--mojo", help="use an existing Mojo executable instead of pixi run mojo")
    args = parser.parse_args()
    sources = source_paths()
    hashes = ledger.source_hashes(ledger.ROOT, sources)
    phrases = literal_basis.phrases(literal_basis.TRIAL.read_text())
    raw = run_probe(phrases, args.mojo)
    definitions, asts = decode(raw)
    data = inventory(definitions, asts, ledger.Leaves(*ledger.discover()[:2]), phrases)
    outputs = {REPORT + ".json": ledger.encoded(data).encode(),
               REPORT + ".md": markdown(data).encode(),
               REPORT + "-parser.tsv": raw.replace("\t\n", "\n").encode()}
    manifest = dict(command="python3 -B tests/trials/primitive-basis/phrase-ledger/reference_bodies.py --write",
                    sources=hashes, outputs={name: ledger.sha(content) for name, content in outputs.items()},
                    counts=data["counts"])
    outputs[REPORT + "-manifest.json"] = ledger.encoded(manifest).encode()
    if ledger.source_hashes(ledger.ROOT, sources) != hashes:
        raise SystemExit("Reference sources changed during generation; rerun with stable inputs")
    if args.write:
        OUTPUTS.mkdir(exist_ok=True)
        for name, content in outputs.items():
            (OUTPUTS / name).write_bytes(content)
    else:
        ledger.check_outputs(OUTPUTS, outputs)
    print(f"{data['counts']['reference_bodies']} reference bodies using "
          f"{data['counts']['terminal_leaves']} terminal leaves")


if __name__ == "__main__":
    main()
