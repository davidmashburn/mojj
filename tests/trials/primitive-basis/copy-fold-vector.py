"""Audit the staged copy-fold phrase or run its native checks."""
import argparse
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE / "phrase-ledger"))
from ledger import Leaves, Valence, discover, run_probe, trial_source


def audit(aliases):
    kinds, scientific, _, _ = discover()
    valences = {
        "records": Valence.DYAD,
        "foldRuns": Valence.MONAD,
        "suffixAtoms": Valence.MONAD,
        "bitRows": Valence.MONAD,
        "decode": Valence.MONAD,
    }
    requests = {name: ("parse", aliases[name]) for name in valences}
    combined = f"({aliases['suffixAtoms']}) of ({aliases['foldRuns']}) of ({aliases['records']})"
    requests["combined"] = ("parse", combined)
    expressions, _, _ = run_probe(requests)
    bill = Leaves(kinds, scientific)
    by_stage = {}
    for name, valence in valences.items():
        ast = expressions[name]
        if ast.error:
            raise ValueError(f"{name}: {ast.error}")
        by_stage[name] = bill.expression(ast, valence=valence)
        print(f"{name}: {len(ast.nodes)} parser nodes, {len(by_stage[name])} leaves")
    union = by_stage["records"] | by_stage["foldRuns"] | by_stage["suffixAtoms"]
    combined = expressions["combined"]
    if combined.error:
        print(f"Combined callable: {combined.error}")
    else:
        combined_bill = bill.expression(combined, valence=Valence.DYAD)
        assert combined_bill == union
        print(f"Combined callable: {len(combined.nodes)} parser nodes")
    assert not union.intersection({"COPY/D", "TALLY/D"})
    print(f"{len(union)} staged leaves")
    print(*sorted(union), sep="\n")


def replay(aliases, host_witness):
    exports = {
        "RECORDS": "records",
        "FOLD_RUNS": "foldRuns",
        "SUFFIX_ATOMS": "suffixAtoms",
        "BIT_ROWS": "bitRows",
        "DECODE": "decode",
    }
    module = [f"comptime HOST_WITNESS = {host_witness}"]
    module.extend(
        f"comptime {name} = {json.dumps(aliases[source])}"
        for name, source in exports.items()
    )
    with TemporaryDirectory(prefix="mojj-copy-fold-") as directory:
        (Path(directory) / "copy_fold_vector_phrase.mojo").write_text("\n".join(module) + "\n")
        subprocess.run(
            [
                "mojo", "run", "--no-optimization", "--fp-mode", "contract=off",
                "-I", "src", "-I", directory, str(HERE / "copy-fold-vector.mojo"),
            ],
            check=True,
            cwd=ROOT,
        )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--audit", action="store_true", help="parse and bill the three stages")
    mode.add_argument(
        "--host-witness", action="store_true", help="exercise retained verbs with host count arithmetic"
    )
    options = parser.parse_args()
    aliases, _, _ = trial_source("copy-fold-vector.mojj")
    if options.audit:
        audit(aliases)
    else:
        replay(aliases, options.host_witness)
