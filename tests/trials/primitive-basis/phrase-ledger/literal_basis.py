"""Recount reference leaves after constructing their literals as closed nouns."""

from graphlib import CycleError, TopologicalSorter

import ledger


TRIAL = ledger.HERE.parent / "one-constant.mojj"
STAGE = "stage:"
TARGET = "literal:"


def phrases(text):
    """Read a noun preamble and paired displays, keeping fixtures separate."""
    preamble, *blocks = text.strip().split("\n\n")
    result = {}
    for line in preamble.splitlines():
        name, body = line.split(" is ", 1)
        if not name.isidentifier() or name == "source" or STAGE + name in result:
            raise ValueError(f"Invalid constant assignment: {line}")
        result[STAGE + name] = body
    for block in blocks:
        binding, name, check = block.splitlines()
        if (not binding.startswith("source is ") or check != "source"
                or STAGE + name not in result or TARGET + name in result):
            raise ValueError(f"Expected a distinct constructed noun and source: {block}")
        result[TARGET + name] = binding.removeprefix("source is ")
    return result


def expand(data, asts, leaves, sources):
    if set(asts) != sources.keys():
        raise ValueError("Constant ASTs differ from the trial")
    # Substitute the existing named bodies before checking cycles. A call to
    # plus, for example, also needs the literals used by plus and negate.
    bodies = {row["id"]: row["terminal_leaves"] for row in data["definitions"]}
    terminals = {row["id"] for row in data["terminals"]}
    environment = {}
    stages = {key for key in sources if key.startswith(STAGE)}
    replacements = {}
    rows = []
    for key, source in sources.items():
        ast = asts[key]
        if ast.error or ast.part != 2:
            raise ValueError(f"Expected a noun at {key}: {source}")
        if key.startswith(STAGE):
            direct = leaves.expression(ast, environment=environment)
            environment[key.removeprefix(STAGE)] = set().union(
                *(bodies.get(leaf, [leaf]) for leaf in direct)) | {key}
            continue
        name = key.removeprefix(TARGET)
        node = ast.nodes[ast.root]
        if leaves.kinds[node[0]] != "LITERAL":
            raise ValueError(f"Expected a literal fixture: {source}")
        target = ledger.literal_id(ast, node)
        if target in replacements:
            raise ValueError(f"Duplicate literal fixture: {target}")
        replacements[target] = environment[name]
        rows.append(dict(name=name, phrase=sources[STAGE + name], source=source, target=target))
    if replacements.keys() != {leaf for leaf in terminals if leaf.startswith("literal/")}:
        raise ValueError("Constructed literals differ from the reference terminals")
    try:
        order = tuple(TopologicalSorter(replacements).static_order())
    except CycleError as error:
        raise ValueError("Cyclic literal construction") from error
    # Every target occurs in the reference table. Its dependencies are
    # charged once, including any new operations or constants.
    needed = terminals.copy()
    for target in reversed(order):
        if target in replacements:
            needed.remove(target)
            needed.update(replacements[target])
    if stages - needed:
        raise ValueError(f"Unused constant assignments: {sorted(stages - needed)}")
    return dict(constructions=rows, terminal_leaves=sorted(needed - stages))


def report(basis):
    return [
        "## Constructing the literals", "",
        f"The [one-constant trial](../../one-constant.mojj) reduces the written total to "
        f"**{len(basis['terminal_leaves'])} leaves** if we also expand closed nouns. "
        "It starts with the Float64 approximation to π. The parser checks the dependencies "
        "of the assignments separately from the expected literals below. The exact trial "
        "checks values, shapes and types. This count leaves the evaluator unchanged. "
        "Computing the angle factors at runtime can raise the floating-point inexact flag.", "",
        "| Constructed noun | Last step | Expected literal |", "| --- | --- | --- |",
        *(f"| `{row['name']}` | `{row['phrase']}` | `{row['source']}` |"
          for row in basis["constructions"]),
        "",
    ]
