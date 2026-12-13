"""Replay staged copy and mean after replacing one billed literal."""

import argparse
import os
from pathlib import Path
import runpy
import subprocess
import sys
from tempfile import TemporaryDirectory


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path[:0] = [str(ROOT / "bin"), str(HERE / "phrase-ledger")]

from ledger import Leaves, discover, run_probe
from mojj_prompt import expand_verbs


COUNT_ALIAS = "integerCounts is curtail of shape of (ravel reshape (0 0 bind reshape))\n"
COUNT_STAGE = "counts is integerCounts controls\n"
CONSTRUCT_COUNTS = """zeroShape is 0 append 0
emptySeed is zeroShape reshape controls
counts is curtail shape ((ravel controls) reshape emptySeed)
"""
COPY = "copy-checked"
MEAN = "mean-dyad-bounded"


def transformed(source):
    assert source.count(COUNT_ALIAS) == source.count(COUNT_STAGE) == 1
    return source.replace(COUNT_ALIAS, "").replace(COUNT_STAGE, CONSTRUCT_COUNTS)


def assignments(block):
    return [line.split(" is ", 1) for line in block.splitlines()]


def stages(source, trial, include_quotient=False):
    blocks = source.strip().split("\n\n")
    aliases = {}
    for name, phrase in assignments(blocks[0]):
        aliases[name] = expand_verbs(phrase, aliases)
    body = assignments(blocks[2 if trial == COPY else 3])
    if include_quotient:
        body = [*assignments(blocks[2]), *body, ("quotient", blocks[4].splitlines()[0])]
    return [(name, expand_verbs(phrase, aliases)) for name, phrase in body]


def audit(originals, variants):
    bodies = {
        (label, trial): stages(source, trial, include_quotient=trial == MEAN)
        for label, forms in [("original", originals), ("constructed", variants)]
        for trial, source in forms.items()
    }
    requests = {f"{label}:{trial}:{stage}": ("parse", phrase)
                for (label, trial), body in bodies.items() for stage, phrase in body}
    requests.update(
        rank_three=("parse", "right rank _ 1 _"),
        rank_two=("parse", "right rank 1 _"),
        rank_computed=("parse", "right rank (1 append (1 divide 0))"),
        rank_noun=("parse", "1 append (1 divide 0)"),
    )
    asts, _, _ = run_probe(requests)
    kinds, scientific, _, _ = discover()
    leaves = Leaves(kinds, scientific)
    bills = {}
    for (label, trial), body in bodies.items():
        env = {"controls": set(), "source": set()}
        for stage, _ in body:
            env[stage] = leaves.expression(asts[f"{label}:{trial}:{stage}"], environment=env)
        bills[label, trial] = env

    seed = {"RAVEL_APPEND/D", "literal/Bool/scalar/0"}
    vector = {"literal/Bool/vector[2]/0,0"}
    for trial, stage, before, after, added in [
        (COPY, "result", 25, 24, set()),
        (MEAN, "denominator", 23, 23, {"RAVEL_APPEND/D"}),
        (MEAN, "quotient", 25, 25, {"RAVEL_APPEND/D"}),
    ]:
        old, new = (bills[label, trial][stage] for label in ("original", "constructed"))
        assert bills["constructed", trial]["zeroShape"] == seed
        assert (len(old), len(new)) == (before, after)
        assert old - new == vector and new - old == added
        assert new.isdisjoint({"TALLY/M", "TALLY/D"})
        print(f"{trial} {stage}: {before} -> {after}; removed {sorted(vector)}, added {sorted(added)}")

    for label, count in [("original", 27), ("constructed", 26)]:
        mean = bills[label, MEAN]
        quotient = mean["quotient"] - mean["denominator"]
        assert quotient == {"DIVIDE/D", "modifier/INSERT/D"}
        assert len(bills[label, COPY]["result"] | quotient) == count

    rank = {"modifier/RANK/D"}
    infinity_bits = "0x7ff0000000000000"
    one_bits = "0x3ff0000000000000"
    assert leaves.expression(asts["rank_three"], "D") == rank | {
        f"literal/Float64/vector[3]/{infinity_bits},{one_bits},{infinity_bits}"
    }
    assert leaves.expression(asts["rank_two"], "D") == rank | {
        f"literal/Float64/vector[2]/{one_bits},{infinity_bits}"
    }
    assert leaves.expression(asts["rank_noun"]) == seed | {"DIVIDE/D", "literal/Bool/scalar/1"}
    rejected = asts["rank_computed"].error
    assert "rank requires a verb and one to three integer" in rejected, rejected
    print(f"Computed rank control rejected: {rejected}")
    print("Literal rank controls _ 1 _ and 1 _ each bill rank D and one distinct Float64 vector")


def typed(scratch, variants):
    generate = runpy.run_path(str(HERE / (MEAN + ".py")))["generate"]
    copy_body = stages(variants[COPY], COPY)
    for trial, module, definitions in [
        (COPY, "copy_checked_recipe", [("replay_copy_cell", copy_body)]),
        (MEAN, "mean_dyad_recipe", [("legacy_denominator", copy_body),
                                  ("bounded_denominator", stages(variants[MEAN], MEAN))]),
    ]:
        functions = "\n\n".join(generate(name, body) for name, body in definitions)
        (scratch / (module + ".mojo")).write_text(
            "from mojj import Noun\nfrom mojj._session import Session, evaluate\n\n" + functions + "\n"
        )
        subprocess.run(["mojo", "run", "--fp-mode", "contract=off", "-I", "src", "-I", str(scratch),
                        str(HERE / (trial + ".mojo"))], cwd=ROOT, check=True)


def cli(scratch, variants):
    paths = []
    for trial, source in variants.items():
        path = scratch / ("copy-literal-" + trial + ".mojj")
        path.write_text(source)
        paths.append(str(path))
    subprocess.run([sys.executable, str(HERE / "run_mojj.py"), *paths],
                   cwd=ROOT, env=os.environ | {"DERIVED_CHECK": "1"}, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("audit", "typed", "cli"))
    mode = parser.parse_args().mode
    originals = {trial: (HERE / (trial + ".mojj")).read_text() for trial in (COPY, MEAN)}
    variants = {trial: transformed(source) for trial, source in originals.items()}
    if mode == "audit":
        audit(originals, variants)
    else:
        with TemporaryDirectory(prefix="mojj-copy-literal-") as scratch:
            (typed if mode == "typed" else cli)(Path(scratch), variants)


if __name__ == "__main__":
    main()
