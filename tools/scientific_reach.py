"""Reconcile upstream names, the port-fit census and Mojj's public spellings."""

import argparse
import ast
from collections import Counter, defaultdict
import csv
from enum import StrEnum
import hashlib
from importlib.metadata import distribution
import inspect
import json
from pathlib import Path
import platform
import re
import warnings

from inventory_scientific import discover, np, scipy

ROOT = Path(__file__).resolve().parents[1]
INVENTORY = ROOT / "docs/inventory"
SRC = ROOT / "src/mojj"
REGISTRY = SRC / "_scientific_names.mojo"
PUBLIC = SRC / "__init__.mojo"
FIT = INVENTORY / "scientific.csv"
MAPPING = INVENTORY / "qualified-words.csv"
PINS = {"numpy": "2.5.5", "scipy": "1.18.0"}
SENTINELS = {
    "numpy.ndarray", "numpy.ndarray.shape", "numpy.ndarray.dtype",
    "numpy.ndarray.sum", "numpy.ufunc.reduce", "numpy.random.Generator.uniform",
    "scipy.sparse.csr_matrix", "scipy.linalg.blas.dgemm",
    "scipy.linalg.lapack.dgesv", "scipy.stats.norm",
}
# Three original host utilities predate the namespaced API.
UTILITIES = {f"numpy.{name}": name for name in ("packbits", "unpackbits", "binary_repr")}


class Route(StrEnum):
    PHRASE = "phrase"
    TYPED = "typed-only"
    ABSENT = "unmapped"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def indexed(path, key):
    with path.open(newline="") as stream:
        rows = list(csv.DictReader(stream))
    result = {row[key]: row for row in rows}
    if len(result) != len(rows) or "" in result:
        raise ValueError(f"empty or duplicate {key} in {path.name}")
    return result


def bindings():
    # This Mojo file consists of a docstring and Python-compatible imports.
    tree = ast.parse(PUBLIC.read_text())
    public = {alias.asname or alias.name for node in tree.body
              if isinstance(node, ast.ImportFrom) for alias in node.names}
    pairs = re.findall(r'_ScientificName\("([^"]+)", "([^"]+)"\)', REGISTRY.read_text())
    phrases = dict(pairs)
    mapping = indexed(MAPPING, "flat")
    expected = {r["qualified"]: flat for flat, r in mapping.items()
                if r["family"] != "typed_only"}
    if len(pairs) != len(phrases) or phrases != expected:
        raise ValueError("live phrase registry differs from qualified mapping")
    if missing := (mapping.keys() | set(UTILITIES.values())) - public:
        raise ValueError(f"missing public imports: {sorted(missing)}")
    if extra := {name for name in public if name.startswith(("numpy_", "scipy_"))} - mapping.keys():
        raise ValueError(f"unmapped public imports: {sorted(extra)}")
    typed = {r["qualified"]: flat for flat, r in mapping.items()
             if r["family"] == "typed_only" and r["qualified"]}
    adapters = sorted(flat for flat, r in mapping.items() if not r["qualified"])
    if len(phrases | typed | UTILITIES) + len(adapters) != len(mapping) + len(UTILITIES):
        raise ValueError("duplicate upstream binding")
    return phrases, typed | UTILITIES, adapters


def reconcile(fit, roles, exports, phrases, typed):
    names = roles.keys() | exports.keys()
    if missing := (fit.keys() | phrases.keys() | typed.keys()) - names:
        raise ValueError(f"undiscovered names: {sorted(missing)}")
    # Keep objects alive and compare identity only within this interpreter.
    groups = defaultdict(list)
    for name, obj in sorted(exports.items()):
        groups[id(obj)].append(name)
    for name in sorted(names):
        obj = exports.get(name)
        aliases = groups[id(obj)] if name in exports else ()
        route = Route.PHRASE if name in phrases else Route.TYPED if name in typed else Route.ABSENT
        yield {
            "api": name,
            "sphinx": roles.get(name, ""),
            "export": ("class" if inspect.isclass(obj) else "callable") if name in exports else "",
            "fit": fit.get(name, {}).get("fit", ""),
            "route": route,
            "mojo": phrases.get(name, typed.get(name, "")),
            "same_object": " ".join(other for other in aliases if other != name),
        }


def phrase_aliases(rows):
    """Record every unmapped name that shares one specific phrase object."""
    phrases = {row["api"] for row in rows if row["route"] == Route.PHRASE}
    for row in rows:
        if row["route"] != Route.ABSENT:
            continue
        matches = phrases.intersection(row["same_object"].split())
        if len(matches) > 1:
            raise ValueError(f"ambiguous phrase aliases for {row['api']}: {sorted(matches)}")
        if matches:
            yield row["api"], matches.pop()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inventory_dir", type=Path)
    parser.add_argument("output_dir", type=Path)
    args = parser.parse_args()
    fit = indexed(FIT, "api")
    phrases, typed, adapters = bindings()
    roles, exports, packages = {}, {}, {}
    for package in (np, scipy):
        name = package.__name__
        if package.__version__ != PINS[name]:
            raise ValueError(f"requires {name}=={PINS[name]}")
        path = args.inventory_dir / f"{name}.inv"
        doc, runtime = discover(path, package)
        roles.update(doc)
        exports.update(runtime)
        wheel = distribution(name).read_text("WHEEL")
        packages[name] = {
            "version": package.__version__, "inventory_sha256": digest(path),
            "wheel_tags": [s[5:] for s in wheel.splitlines() if s.startswith("Tag: ")],
        }
    rows = list(reconcile(fit, roles, exports, phrases, typed))
    if missing := SENTINELS - {r["api"] for r in rows}:
        raise ValueError(f"missing sentinels: {sorted(missing)}")
    args.output_dir.mkdir(exist_ok=True, parents=True)
    report = args.output_dir / "reach.csv"
    with report.open("w", newline="") as stream:
        writer = csv.DictWriter(stream, rows[0].keys(), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)
    aliases = list(phrase_aliases(rows))
    with (args.output_dir / "phrase-aliases.csv").open("w", newline="") as stream:
        table = csv.writer(stream, lineterminator="\n")
        table.writerow(("api", "phrase"))
        table.writerows(aliases)
    summary = {
        "python": platform.python_version(), "system": platform.system(),
        "machine": platform.machine(), "packages": packages,
        "inputs": {str(p.relative_to(ROOT)): digest(p) for p in (FIT, MAPPING, REGISTRY, PUBLIC)},
        "reach_sha256": digest(report), "names": len(rows), "fit_names": len(fit),
        "routes": Counter(r["route"] for r in rows),
        "unmapped_with_phrase_alias": len(aliases),
        "adapters_without_exact_name": adapters,
    }
    (args.output_dir / "summary.json").write_text(json.dumps(summary, indent=2, sort_keys=True) + "\n")


if __name__ == "__main__":
    with warnings.catch_warnings():
        warnings.simplefilter("ignore", DeprecationWarning)
        main()
