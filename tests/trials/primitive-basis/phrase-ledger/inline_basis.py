"""Separate primitive arms by observation under fixed inline substitution."""
from collections import Counter, defaultdict
import json
from pathlib import Path
import re
import subprocess
import tempfile

from ledger import HERE, ROOT, Valence

CASES = {Valence.MONAD: 15, Valence.DYAD: 18}
COUNTS = {Valence.MONAD: 132, Valence.DYAD: 59}
FREE = "free-wiring"
# Direct monadic calls only. Keep the shorter of the two public spellings.
DIRECT = {
    "numpy_real/M": "PLUS/M",
    "numpy_conjugate/M": "numpy_positive/M",
    "scipy_special_cbrt/M": "numpy_cbrt/M",
    "scipy_special_i0/M": "numpy_i0/M",
    "scipy_special_log1p/M": "numpy_log1p/M",
    "SCIPY_INTEGRATE_TRAPEZOID/M": "NUMPY_TRAPEZOID/M",
}
# These two substitutions admit derivatives rejected by the source.
DERIVATIVE_SPLITS = {"numpy_real/M", "numpy_conjugate/M"}
STRICT = {k: v for k, v in DIRECT.items() if k not in DERIVATIVE_SPLITS}
AXES = ("0", "1", "_1", "_2", "2")


def arms():
    """Use exactly the same representative spellings as the obstruction checks."""
    data = json.loads((HERE / "outputs/ledger.json").read_text())
    source = (HERE.parent / "primitive-obstructions.mojo").read_text()
    menu = {}
    free = set()
    for arm in Valence:
        name = arm.name.lower()
        spellings = re.findall(rf'^    {name}\["([^"]+)"\]\(matrix\)$', source, re.MULTILINE)
        targets = {row["id"]: row for row in data["targets"]
                   if row["valence"] == arm.value and row["kind"] != "sugar"
                   and not row["id"].startswith("modifier/")}
        aliases = {word: key for key, row in targets.items() for word in row["spellings"]}
        if arm == Valence.MONAD:
            # The derivative checks and descriptions exercise all identity spellings.
            assert set(targets["PLUS/M"]["spellings"]) == {"+", "plus"}
            for name in ("positive", "real", "conjugate"):
                assert targets[f"numpy_{name}/M"]["spellings"] == [f"numpy.{name}"]
        assert len(targets) == COUNTS[arm]
        assert Counter(aliases[word] for word in spellings) == Counter(targets.keys())
        menu.update({(arm, word): aliases[word] for word in spellings})
        free.update(key for key, row in targets.items() if row["baseline"] == FREE)
    return menu, free


def compare(menu, text, *, exact=False):
    """One differing observation rules out a pair. A tie gives no proof."""
    groups = defaultdict(list)
    seen = set()
    for line in text.splitlines():
        label, word, rank, *values = line.split("\t")
        arm = Valence(label)
        key = arm, word
        assert key not in seen and key in menu, key
        seen.add(key)
        assert len(rank.split(",")) == (1 if arm == Valence.MONAD else 2)
        ranks = tuple(map(int, rank.split(",")))
        assert len(values) == CASES[arm] and all(values), key
        assert any(value != "error" for value in values), key
        if not exact:
            values = [re.sub(r"\b(nan|zero):[0-9]+\b", r"\1", v) for v in values]
        groups[arm, ranks, tuple(values)].append(menu[key])
    assert seen == menu.keys(), menu.keys() - seen
    return groups


def check_direct(menu, groups, free, replacements=DIRECT):
    """Check the proposed substitutions on raw bits before coarsening."""
    words = {key: word for (arm, word), key in menu.items() if arm == Valence.MONAD}
    classes = {key: items for items in groups.values() for key in items}
    kept = set(menu.values()) - replacements.keys() - free
    for source, target in replacements.items():
        assert target in kept and source not in free
        assert len(words[target]) <= len(words[source])
        assert target in classes[source], (source, target)
    return len(kept)


def context_checks(menu):
    """Generate the same modifier probes for both sides of each substitution."""
    words = {key: word for (arm, word), key in menu.items() if arm == Valence.MONAD}
    for source, target in DIRECT.items():
        pair = words[source], words[target]
        if source in STRICT:
            for word in pair:
                yield f'    reject_derivative({json.dumps(word)})'
        for axis in AXES:
            left, right = (json.dumps(f"{word} axis {axis}") for word in pair)
            if source == "SCIPY_INTEGRATE_TRAPEZOID/M":
                yield f"    check_axis[{left}, {right}](monads)"
            else:
                yield f"    reject_axis({left})"
                yield f"    reject_axis({right})"


def report(groups, free):
    for arm in Valence:
        buckets = [rows for key, rows in groups.items() if key[0] == arm]
        print(arm.value, sum(map(len, buckets)), "arms,", len(buckets), "distinct observations")
        for rows in buckets:
            if len(rows) > 1:
                print("unresolved:", ", ".join(sorted(rows)))
    paid = sum(free.isdisjoint(rows) for rows in groups.values())
    print(len(groups), "classes,", paid, "require a paid primitive arm")
    return paid


def with_contexts(groups, free, *, preserve_rejections=False):
    """Separate accepted axis calls and, optionally, rejected derivatives."""
    paid = [set(rows) for rows in groups.values() if free.isdisjoint(rows)]
    # Both bare and axis probes separate this pair. Count the split once.
    assert {"NUMPY_AVERAGE/M"} in paid
    assert {"NUMPY_MEAN/M"} in paid
    assert {"numpy_conjugate/M", "numpy_positive/M"} in paid
    assert {"PLUS/M", "numpy_real/M"} in paid
    return len(paid) + (2 if preserve_rejections else 0)


def described_arms(menu):
    """Include only monads with a unique qualified spelling in the census."""
    targets = {row["id"]: row["spellings"] for row in
               json.loads((HERE / "outputs/ledger.json").read_text())["targets"]}
    return {key: word for (arm, word), key in menu.items()
            if arm == Valence.MONAD and "." in word and targets[key] == [word]}


def with_descriptions(groups, free, descriptions):
    """Both aliases of PLUS describe themselves as + in the native checks."""
    descriptions = {**descriptions, "PLUS/M": "+"}
    paid = 0
    for rows in groups.values():
        if not free.isdisjoint(rows):
            assert set(rows) <= free
            continue
        if len(rows) > 1:
            assert all(key in descriptions for key in rows)
            assert len({descriptions[key] for key in rows}) == len(rows)
        paid += len(rows)
    return paid


def main():
    if not __debug__:
        raise SystemExit("Run without -O so the census checks execute")
    menu, free = arms()
    source = (HERE / "inline_basis.mojo.in").read_text()
    for line in context_checks(menu):
        source += line + "\n"
    descriptions = described_arms(menu)
    for word in descriptions.values():
        literal = json.dumps(word)
        source += f"    assert_equal(Expr[{literal}].describe(), String({literal}))\n"
    for arm, word in menu:
        cases = arm.name.lower() + "s"
        source += f"    check_{arm.value}[{json.dumps(word)}]({cases})\n"
    with tempfile.TemporaryDirectory() as directory:
        trial = Path(directory) / "inline_basis.mojo"
        trial.write_text(source)
        result = subprocess.run(["pixi", "run", "--locked", "mojo", "run", "--fp-mode",
                                 "contract=off", "-I", "src", str(trial)], cwd=ROOT,
                                check=True, stdout=subprocess.PIPE, text=True)
    exact = compare(menu, result.stdout, exact=True)
    kept = check_direct(menu, exact, free)
    groups = compare(menu, result.stdout)
    direct = report(groups, free)
    assert direct == kept == 181
    print(len(DIRECT), "direct substitutions checked on exact bits")
    minimum = with_contexts(groups, free)
    assert minimum == direct
    print(minimum, "paid arms required with fixed axis contexts")
    strict = with_contexts(groups, free, preserve_rejections=True)
    assert strict == check_direct(menu, exact, free, STRICT) == 183
    print(len(STRICT), "substitutions preserve the tested axis and derivative contexts")
    print(strict, "paid arms required when derivative rejections must also match")
    paid = with_descriptions(groups, free, descriptions)
    assert paid == len(menu) - len(free) == 187
    print(len(descriptions), "qualified descriptions checked,", paid,
          "paid arms required when descriptions must also match")


if __name__ == "__main__":
    main()
