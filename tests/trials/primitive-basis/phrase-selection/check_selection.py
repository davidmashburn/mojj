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


def census(data):
    targets = indexed(data["targets"])
    recipes = indexed(data["recipes"])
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
    historical_union = set(baseline - historical)
    for recipe in recipes.values():
        if recipe["id"] not in NAMED:
            historical_union.update(recipe["leaves"])
    require(historical_union == set(data["proposal_leaves"]), "expanded proposal drift")
    require({r["id"] for r in recipes.values() if r.get("conditional")} == NAMED,
            "conditional recipe drift")
    require(HISTORICAL_STAGED <= recipes.keys(), "reviewed recipe missing")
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
            if name in NAMED:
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


def expand(selection):
    """A native arm is terminal. Every other target edge must reach terminals."""
    expanded = {}
    active = []

    def visit(target):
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


def tied_native_arms(selection, targets):
    """Optional implementation sensitivity for valence-inseparable operation identities."""
    activity = defaultdict(set)
    for target, choice in selection.items():
        if targets[target]["baseline"] == RETAINED:
            # Group the canonical identity, even when separate identities share a parser Kind.
            identity = target.rsplit("/", 1)[0]
            activity[identity].add(choice.name == NATIVE)
    return all(len(values) == 1 for values in activity.values())


def solve(targets, recipes, baseline, historical, profile, delegation, lock_valences=False):
    choices = menus(targets, recipes, historical, profile, DELEGATIONS[delegation])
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
    stats = dict.fromkeys(("assignments", "raw_mean_rejected", "valence_lock_rejected",
                           "cycles", "eligible"), 0)
    minima = []
    minimum = float("inf")
    for picked in product(*(choices[target] for target in variable)):
        stats["assignments"] += 1
        selection = fixed | dict(zip(variable, picked))
        if not profile.graph_only and any(
            selection[mean].name == RAW_SUGAR and selection[tally].name != NATIVE
            for mean, tally in MEAN_TALLY.items()
        ):
            stats["raw_mean_rejected"] += 1
            continue
        if lock_valences and not tied_native_arms(selection, targets):
            stats["valence_lock_rejected"] += 1
            continue
        try:
            expanded = expand(selection)
        except Cycle:
            stats["cycles"] += 1
            continue
        stats["eligible"] += 1
        union = set().union(*expanded.values())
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


def ledger_bytes(path):
    if path == "-":
        return sys.stdin.buffer.read(), "stdin"
    if path is not None:
        return Path(path).read_bytes(), path
    root = Path(__file__).resolve().parents[4]
    local = root / LEDGER_PATH
    if local.is_file():
        source = local.read_bytes()
        if sha256(source).hexdigest() == SOURCE_SHA256:
            return source, str(LEDGER_PATH)
    revision_path = f"{LEDGER_REVISION}:{LEDGER_PATH.as_posix()}"
    source = subprocess.check_output(["git", "show", revision_path], cwd=root)
    return source, revision_path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ledger", metavar="PATH", help="pinned ledger bytes from a file or '-'")
    parser.add_argument("--profile", choices=PROFILES, action="append")
    parser.add_argument("--delegations", choices=DELEGATIONS, action="append")
    parser.add_argument("--lock-valences", action="store_true")
    parser.add_argument("--json", action="store_true", help="all optimal selections and their bills")
    args = parser.parse_args()
    try:
        source, origin = ledger_bytes(args.ledger)
    except (OSError, subprocess.CalledProcessError) as error:
        parser.error(f"cannot read the reviewed ledger: {error}")
    digest = sha256(source).hexdigest()
    if digest != SOURCE_SHA256:
        parser.error(f"reviewed ledger expected {SOURCE_SHA256}, got {digest}")
    data = json.loads(source)
    targets, recipes, baseline, historical = census(data)
    check_controls(targets, recipes, baseline, historical)
    results = {}
    for profile, mode in product(args.profile or PROFILES, args.delegations or DELEGATIONS):
        results[f"{profile}/{mode}"] = solve(
            targets, recipes, baseline, historical, PROFILES[profile], mode, args.lock_valences
        )
    if args.json:
        print(json.dumps({
            "sha256": digest, "ledger_revision": LEDGER_REVISION,
            "targets": len(targets), "baseline": len(baseline),
            "historically_withheld": sorted(historical),
            "historical_whole_gaps": data["unresolved_proposal_targets"],
            "historical_value_gaps": data["unresolved_value_targets"],
            "lock_valences": args.lock_valences, "results": results,
        }, indent=2))
        return
    print(f"{digest}  {origin}")
    print(f"{len(targets)} targets, baseline {len(baseline)}; valence lock {args.lock_valences}")
    for name, result in results.items():
        if result["minimum"] is None:
            print(f"{name:<39} infeasible")
            if result.get("no_choice_for"):
                print("  No eligible choice for " + ", ".join(result["no_choice_for"]))
            for mean, tally in result.get("raw_mean_requires_native", {}).items():
                print(f"  No eligible explicit recipe for {mean}; raw sugar requires native {tally}")
            continue
        print(f"{name:<39} {result['minimum']:3} ({result['delta']:+3})  "
              f"{result['eligible']:5}/{result['assignments']:<5} eligible  "
              f"{len(result['optima']):3} ties  {result['cycles']} cycles")


if __name__ == "__main__":
    main()
