#!/usr/bin/env python3
"""Enumerate minimum leaf unions over classified menus in a pinned phrase ledger."""

from __future__ import annotations

import argparse
from collections import defaultdict
from dataclasses import dataclass
from hashlib import sha256
from itertools import product
import json
from pathlib import Path
import subprocess
import sys


LEDGER_REVISION = "3470d06606b6db0fc209a8fca6ff8854611cad33"
LEDGER_PATH = Path("tests/trials/primitive-basis/phrase-ledger/outputs/ledger.json")
SOURCE_SHA256 = "7e863dfc847ae0979cc793d3a04a1930cd4fb3c621f3c35f1bac162bc25c7b60"
CURRENT_REVISION = "66fe1a3e91362feed1906a93aeb648c24b8a6261"
CURRENT_SHA256 = "bf5e7120bfbbc39a9e0eed8875a833b0a922e32cb1a9f6f327b9ee02483fcabf"
HISTORICAL_SNAPSHOT = "historical"
CURRENT_SNAPSHOT = "current"

NATIVE = "native"
FREE_WIRING = "free wiring"
RAW_SUGAR = "raw sugar"
RETAINED = "retained"
SYNTAX_EXPANDED = "syntax-expanded"
FREE_WIRING_DISPOSITION = "free-wiring"
LITERAL_PREFIX = "literal/"

ATOMIC_MONADS = {"square-atomic", "double-atomic"}
DIRECT_DYADS = {"nand-via-and", "nor-via-or"}
DENSE_MONADIC = {"leading-count-no-append", "mean-from-leading-count"}
CHECKED_COPY_PAIR = {
    "TALLY/D": "checked-copy",
    "mean/D": "mean-from-checked-copy",
}
SHARED_TALLY_PAIRS = CHECKED_COPY_PAIR | {
    "TALLY/M": "leading-count-no-append",
    "mean/M": "mean-from-leading-count",
}
STAGED_TRANSPOSE = {"transpose-packed", "transpose-gather-monad", "transpose-gather-dyad"}
HISTORICAL_STAGED = ATOMIC_MONADS | DIRECT_DYADS | set(SHARED_TALLY_PAIRS.values()) | STAGED_TRANSPOSE
MEAN_TALLY = {"mean/M": "TALLY/M", "mean/D": "TALLY/D"}
FLIPS = {"fixed-axis-fliplr", "fixed-axis-flipud"}
NAMED = FLIPS | {"conjugate-via-real"}
HISTORICAL_REGULAR = HISTORICAL_STAGED | {
    "square-reflex", "double-reflex", "leading-count", "count-vector-copy",
    "transpose-gather", "transpose-take", "transpose-numpy-alias",
}
CONSTRUCTED_COPY = "checked-copy-constructed-zero"
CONSTRUCTED_MEAN = "mean-from-checked-copy-constructed-zero"
GUARDED_MEANS = {
    "mean-from-bounded-denominator", "mean-from-bounded-denominator-constructed-zero",
}
DIRECT_REFLECTIONS = {
    "greater-named-reflection": "greater-via-reflected-less",
    "greater-equal-named-reflection": "greater-equal-via-reflected-less-equal",
}
CERTIFIED_MONADS = DENSE_MONADIC | ATOMIC_MONADS | {"transpose-packed-callable", "average-via-transpose"}
OFFSET_TRANSPOSES = {"transpose-axis-order", "transpose-positions"}
CURRENT_STAGED = HISTORICAL_STAGED | OFFSET_TRANSPOSES
CURRENT_REGULAR = CERTIFIED_MONADS | HISTORICAL_REGULAR | OFFSET_TRANSPOSES | GUARDED_MEANS | set(DIRECT_REFLECTIONS.values()) | {
    CONSTRUCTED_COPY, CONSTRUCTED_MEAN, "copy-uniform-assembly",
}
MATCHED_DENOMINATORS = {"mean-from-checked-copy": "checked-copy", CONSTRUCTED_MEAN: CONSTRUCTED_COPY}


@dataclass(frozen=True)
class Profile:
    recipes: set[str] | None = None  # None means every regular recipe in the pin
    withhold: bool = False
    graph_only: bool = False
    required: tuple[tuple[str, str], ...] = ()


PROFILES = {
    "historical-graph": Profile(withhold=True, graph_only=True),
    "historical-recorded": Profile(withhold=True),
    "historical-checked-copy": Profile(withhold=True, required=tuple(CHECKED_COPY_PAIR.items())),
    "historical-shared-tally": Profile(withhold=True, required=tuple(SHARED_TALLY_PAIRS.items())),
    "historical-staged": Profile(HISTORICAL_STAGED, withhold=True,
                                 required=tuple(SHARED_TALLY_PAIRS.items())),
    # Even granting the scoped monadic candidates, six targets cannot be covered.
    "historical-callable": Profile(DENSE_MONADIC | ATOMIC_MONADS, withhold=True),
    "direct-with-fallbacks": Profile(DENSE_MONADIC | ATOMIC_MONADS | DIRECT_DYADS),
    "monadic-rank-with-fallbacks": Profile(DENSE_MONADIC | ATOMIC_MONADS),
    "certified-with-fallbacks": Profile(DENSE_MONADIC),
    "whole-with-fallbacks": Profile(set()),
}
DELEGATIONS = {"off": set(), "flips": FLIPS, "all": NAMED}
CURRENT_PROFILES = {
    "recorded": Profile(CURRENT_REGULAR, withhold=True),
    "staged-literal": Profile(CURRENT_STAGED, withhold=True, required=tuple(SHARED_TALLY_PAIRS.items())),
    "staged-matched": Profile(CURRENT_STAGED | {CONSTRUCTED_COPY, CONSTRUCTED_MEAN}, withhold=True),
    "checked-with-fallbacks": Profile(DENSE_MONADIC | set(MATCHED_DENOMINATORS)
                                      | set(MATCHED_DENOMINATORS.values())),
    "direct-with-fallbacks": Profile(CERTIFIED_MONADS | DIRECT_DYADS
                                     | set(DIRECT_REFLECTIONS.values())),
    "monadic-rank-with-fallbacks": Profile(CERTIFIED_MONADS),
    "certified-with-fallbacks": Profile(CERTIFIED_MONADS),
    "whole-with-fallbacks": PROFILES["whole-with-fallbacks"],
}
CURRENT_DELEGATIONS = {
    "off": set(),
    "flips-and-conjugate": NAMED,
    "comparisons": set(DIRECT_REFLECTIONS),
    "all": NAMED | DIRECT_REFLECTIONS.keys(),
}


@dataclass(frozen=True)
class Snapshot:
    revision: str
    digest: str
    profiles: dict[str, Profile]
    delegations: dict[str, set[str]]
    regular: set[str]
    matched_denominators: dict[str, str]


SNAPSHOTS = {
    HISTORICAL_SNAPSHOT: Snapshot(LEDGER_REVISION, SOURCE_SHA256, PROFILES, DELEGATIONS,
                                  HISTORICAL_REGULAR, {}),
    CURRENT_SNAPSHOT: Snapshot(CURRENT_REVISION, CURRENT_SHA256, CURRENT_PROFILES, CURRENT_DELEGATIONS,
                               CURRENT_REGULAR, MATCHED_DENOMINATORS),
}


@dataclass(frozen=True)
class Choice:
    name: str
    leaves: frozenset[str]


def require(condition, message):
    if not condition:
        raise ValueError(message)


def indexed(rows):
    result = {row["id"]: row for row in rows}
    require(len(result) == len(rows), "duplicate row IDs")
    return result


def census(data, snapshot):
    targets = indexed(data["targets"])
    recipes = indexed(data["recipes"])
    named = set().union(*snapshot.delegations.values())
    require(set(recipes) == snapshot.regular | named,
            f"unclassified or missing recipes: {sorted(set(recipes) ^ (snapshot.regular | named))}")
    baseline = frozenset(data["baseline_leaves"])
    historical = {
        key for key, row in targets.items()
        if row["baseline"] == RETAINED and row["proposal"] == "bounded-substitution"
    }
    require(len(targets) == data["counts"]["target_rows"], "target count drift")
    require(len(baseline) == len(data["baseline_leaves"]) == data["counts"]["baseline_leaves"],
            "baseline count drift")
    require(len(historical) == data["counts"]["withheld_targets"], "withholding drift")
    by_target = defaultdict(set)
    for recipe in recipes.values():
        body = set(recipe["body_leaves"])
        adapters = set(recipe["adapter_leaves"])
        require(body | adapters == set(recipe["leaves"]), f"leaf drift: {recipe['id']}")
        require(len(body | adapters) == recipe["count"], f"count drift: {recipe['id']}")
        by_target[recipe["target"]].add(recipe["id"])
        require(recipe["target"] in targets, f"unknown recipe target: {recipe['id']}")
    for key, row in targets.items():
        require(set(row["recipes"]) == by_target[key], f"recipe menu drift: {key}")
        if row["baseline"] == SYNTAX_EXPANDED:
            word, valence = key.rsplit("/", 1)
            require(row["leaves"] == data["sugar"][word][valence], f"sugar drift: {key}")
    for mean, tally in MEAN_TALLY.items():
        require(tally in targets[mean]["leaves"], f"mean dependency drift: {mean}")
        tally_leaves = set(recipes[SHARED_TALLY_PAIRS[tally]]["leaves"])
        mean_leaves = set(recipes[SHARED_TALLY_PAIRS[mean]]["leaves"])
        require(tally_leaves <= mean_leaves and tally not in mean_leaves,
                f"inline tally bill drift: {mean}")
    witness_union = set(baseline - historical)
    for name in snapshot.regular:
        witness_union.update(recipes[name]["leaves"])
    require(witness_union == set(data["proposal_leaves"]), "expanded proposal drift")
    require({r["id"] for r in recipes.values() if r.get("conditional")} == named,
            "conditional recipe drift")
    for mean_name, copy_name in snapshot.matched_denominators.items():
        mean, copy = recipes[mean_name], recipes[copy_name]
        require((mean["target"], copy["target"]) == ("mean/D", "TALLY/D")
                and mean["extends"] == copy_name and mean["adapter_leaves"] == copy["adapter_leaves"]
                and set(mean["leaves"]) == set(copy["leaves"]) | {"DIVIDE/D", "modifier/INSERT/D"},
                f"matched denominator drift: {mean_name}")
    for name in named & DIRECT_REFLECTIONS.keys():
        shell, inline = recipes[name], recipes[DIRECT_REFLECTIONS[name]]
        require(shell["conditional"] == "reflected-comparison"
                and shell["reach"] == "named-dyadic-arm" and inline["reach"] == "direct-call"
                and shell["target"] == inline["target"] and shell["leaves"] == inline["leaves"],
                f"reflection classification drift: {name}")
    return targets, recipes, baseline, historical


def menus(targets, recipes, historical, profile, named):
    result = {}
    required = dict(profile.required)
    for key, row in targets.items():
        disposition = row["baseline"]
        options = []
        if disposition == RETAINED:
            if not (profile.withhold and key in historical):
                options.append(Choice(NATIVE, frozenset({key})))
        elif disposition == FREE_WIRING_DISPOSITION:
            options.append(Choice(FREE_WIRING, frozenset()))
        else:
            require(disposition == SYNTAX_EXPANDED, f"unknown baseline disposition for {key}")
            options.append(Choice(RAW_SUGAR, frozenset(row["leaves"])))
        for name in row["recipes"]:
            if recipes[name].get("conditional"):
                allowed = name in named
            else:
                allowed = profile.recipes is None or name in profile.recipes
            if allowed:
                options.append(Choice(name, frozenset(recipes[name]["leaves"])))
        if key in required:
            options = [choice for choice in options if choice.name == required[key]]
        result[key] = options
    return result


class Cycle(ValueError):
    pass


def expand(selection, terminals=None):
    """Expand the remaining choices, resolving edges to pre-billed fixed terminals."""
    if terminals is None:
        terminals = {}
    expanded = {}
    active = []

    def visit(target):
        if target in terminals:
            return terminals[target]
        if target in active:
            loop = active[active.index(target):] + [target]
            raise Cycle(" -> ".join(loop))
        if target not in expanded:
            active.append(target)
            choice = selection[target]
            leaves = set()
            for leaf in sorted(choice.leaves):
                if leaf.startswith(LITERAL_PREFIX) or choice.name == NATIVE:
                    leaves.add(leaf)
                else:
                    leaves.update(visit(leaf))
            expanded[target] = frozenset(leaves)
            active.pop()
        return expanded[target]

    for target in selection:
        visit(target)
    return expanded


def valence_pairs(targets):
    """Pair retained arms by canonical identity, even if two identities share a parser Kind."""
    first = {}
    for target, row in targets.items():
        if row["baseline"] == RETAINED:
            identity = target.rsplit("/", 1)[0]
            if identity in first:
                yield first[identity], target
            else:
                first[identity] = target


def solve(targets, recipes, baseline, historical, profile, named, lock_valences=False,
          matched_denominators=None):
    matched_denominators = matched_denominators or {}
    choices = menus(targets, recipes, historical, profile, named)
    empty = sorted(target for target, options in choices.items() if not options)
    if empty:
        blocked_mean = {
            mean: tally for mean, tally in MEAN_TALLY.items()
            if not profile.graph_only
            and {choice.name for choice in choices[mean]} == {RAW_SUGAR}
            and all(choice.name != NATIVE for choice in choices[tally])
        }
        return {"assignments": 0, "eligible": 0, "no_choice_for": empty,
                "raw_mean_requires_native": blocked_mean, "minimum": None, "optima": []}

    fixed = {target: options[0] for target, options in choices.items() if len(options) == 1}
    variable = sorted(set(choices) - fixed.keys())
    # A fixed native or free arm contributes no literals and has no outgoing
    # edges. Bill it once, even if no other target refers to it. Fixed recipes
    # still need expansion because their dependencies may vary per assignment.
    terminals = {key: choice.leaves for key, choice in fixed.items()
                 if choice.name in (NATIVE, FREE_WIRING)}
    terminal_bill = set().union(*terminals.values())
    derived = {key: choice for key, choice in fixed.items() if key not in terminals}
    locks = tuple(valence_pairs(targets)) if lock_valences else ()
    stats = dict.fromkeys(("assignments", "raw_mean_rejected", "valence_lock_rejected",
                           "cycles", "eligible"), 0)
    if matched_denominators:
        stats["denominator_pair_rejected"] = 0
    minima = []
    minimum = float("inf")
    for picked in product(*(choices[target] for target in variable)):
        stats["assignments"] += 1
        varying = dict(zip(variable, picked))
        selection = fixed | varying
        if not profile.graph_only and any(
            selection[mean].name == RAW_SUGAR and selection[tally].name != NATIVE
            for mean, tally in MEAN_TALLY.items()
        ):
            stats["raw_mean_rejected"] += 1
            continue
        required_copy = matched_denominators.get(selection["mean/D"].name)
        if required_copy and selection["TALLY/D"].name != required_copy:
            stats["denominator_pair_rejected"] += 1
            continue
        if any((selection[left].name == NATIVE) != (selection[right].name == NATIVE)
               for left, right in locks):
            stats["valence_lock_rejected"] += 1
            continue
        try:
            expanded = expand(derived | varying, terminals)
        except Cycle:
            stats["cycles"] += 1
            continue
        stats["eligible"] += 1
        union = terminal_bill.union(*expanded.values())
        if len(union) > minimum:
            continue
        if len(union) < minimum:
            minimum = len(union)
            minima.clear()
        additions = sorted(union - baseline)
        # Include both newly billed and already shared literals.
        literal_users = {
            leaf: sorted(target for target, leaves in expanded.items() if leaf in leaves)
            for leaf in sorted(union) if leaf.startswith(LITERAL_PREFIX)
        }
        minima.append({
            "variable_choices": {key: selection[key].name for key in variable},
            "added": additions,
            "removed": sorted(baseline - union),
            "literal_users": literal_users,
        })
    require(stats["assignments"] == sum(v for k, v in stats.items() if k != "assignments"),
            "enumeration did not reconcile")
    return stats | {
        "minimum": None if not minima else minimum,
        "delta": None if not minima else minimum - len(baseline),
        "fixed_choices": {key: choice.name for key, choice in sorted(fixed.items())},
        "optima": minima,
    }


def check_controls(targets, recipes, baseline, historical):
    native = menus(targets, recipes, historical, PROFILES["whole-with-fallbacks"], set())
    selected = {key: options[0] for key, options in native.items()}
    require(set().union(*expand(selected).values()) == baseline, "native baseline drift")
    loop = {
        "A/M": Choice("derived A", frozenset({"B/D"})),
        "B/D": Choice("derived B", frozenset({"A/M"})),
    }
    try:
        expand(loop)
    except Cycle as error:
        require(str(error) == "A/M -> B/D -> A/M", "wrong cycle trace")
    else:
        raise ValueError("cycle control passed incorrectly")
    loop["B/D"] = Choice(NATIVE, frozenset({"B/D"}))
    require(expand(loop)["A/M"] == {"B/D"}, "native terminal control failed")


def ledger_bytes(path, snapshot):
    if path == "-":
        return sys.stdin.buffer.read(), "stdin"
    if path is not None:
        return Path(path).read_bytes(), path
    root = Path(__file__).resolve().parents[4]
    local = root / LEDGER_PATH
    if local.is_file():
        source = local.read_bytes()
        if sha256(source).hexdigest() == snapshot.digest:
            return source, str(LEDGER_PATH)
    revision_path = f"{snapshot.revision}:{LEDGER_PATH.as_posix()}"
    source = subprocess.check_output(["git", "show", revision_path], cwd=root)
    return source, revision_path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--snapshot", choices=SNAPSHOTS, default=HISTORICAL_SNAPSHOT,
                        help="reviewed recipe menu (default: historical)")
    parser.add_argument("--ledger", metavar="PATH", help="pinned ledger bytes from a file or '-'")
    parser.add_argument("--profile", action="append", metavar="NAME",
                        help="; ".join(f"{name}: {', '.join(menu.profiles)}" for name, menu in SNAPSHOTS.items()))
    parser.add_argument("--delegations", action="append", metavar="MODE",
                        help="; ".join(f"{name}: {', '.join(menu.delegations)}" for name, menu in SNAPSHOTS.items()))
    parser.add_argument("--lock-valences", action="store_true")
    parser.add_argument("--json", action="store_true", help="all optimal selections and their bills")
    args = parser.parse_args()
    snapshot = SNAPSHOTS[args.snapshot]
    profiles = args.profile or snapshot.profiles
    modes = args.delegations or snapshot.delegations
    for label, selected, available in (("profile", profiles, snapshot.profiles),
                                       ("delegations", modes, snapshot.delegations)):
        for name in selected:
            if name not in available:
                parser.error(f"invalid {label} {name!r} for {args.snapshot}; choose from {', '.join(available)}")
    try:
        source, origin = ledger_bytes(args.ledger, snapshot)
    except (OSError, subprocess.CalledProcessError) as error:
        parser.error(f"cannot read the reviewed ledger: {error}")
    digest = sha256(source).hexdigest()
    if digest != snapshot.digest:
        parser.error(f"reviewed ledger expected {snapshot.digest}, got {digest}")
    data = json.loads(source)
    targets, recipes, baseline, historical = census(data, snapshot)
    check_controls(targets, recipes, baseline, historical)
    results = {}
    for profile, mode in product(profiles, modes):
        results[f"{profile}/{mode}"] = solve(
            targets, recipes, baseline, historical, snapshot.profiles[profile],
            snapshot.delegations[mode], args.lock_valences, snapshot.matched_denominators
        )
    is_current = args.snapshot == CURRENT_SNAPSHOT
    if args.json:
        report = {
            "sha256": digest, "ledger_revision": snapshot.revision,
            "targets": len(targets), "baseline": len(baseline),
            "historically_withheld": sorted(historical),
            "historical_whole_gaps": data["unresolved_proposal_targets"],
            "historical_value_gaps": data["unresolved_value_targets"],
            "lock_valences": args.lock_valences, "results": results,
        }
        if is_current:
            report["recipes"] = len(recipes)
        print(json.dumps(report, indent=2))
        return
    print(f"{digest}  {origin}")
    counts = f"{len(targets)} targets"
    if is_current:
        counts += f", {len(recipes)} recipes"
    print(f"{counts}, baseline {len(baseline)}; valence lock {args.lock_valences}")
    label_width = max(39, max(map(len, results)))
    for name, result in results.items():
        if result["minimum"] is None:
            print(f"{name:<{label_width}} infeasible")
            if result.get("no_choice_for"):
                print("  No eligible choice for " + ", ".join(result["no_choice_for"]))
            for mean, tally in result.get("raw_mean_requires_native", {}).items():
                print(f"  No eligible explicit recipe for {mean}; raw sugar requires native {tally}")
            continue
        print(f"{name:<{label_width}} {result['minimum']:3} ({result['delta']:+3})  "
              f"{result['eligible']:5}/{result['assignments']:<5} eligible  "
              f"{len(result['optima']):3} ties  {result['cycles']} cycles")


if __name__ == "__main__":
    main()
