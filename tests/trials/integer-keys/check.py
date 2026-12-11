"""Bounded integer-key phrases versus checksum-pinned J; floats are witnesses."""

import argparse
from dataclasses import dataclass
from itertools import permutations, product
import json
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path[:0] = [str(ROOT / "tests/reference"), str(ROOT / "bin")]
import compare
from mojj_prompt import expand_verbs


@dataclass(frozen=True)
class Case:
    name: str
    keys: list
    values: list[int]
    queries: list
    dtype: compare.DType = compare.DType.INT


def noun(values, dtype):
    return {"dtype": dtype, "rank": 1, "shape": [len(values)], "values": values}


def integer_cases():
    lo, hi = compare.INT64_MIN, compare.INT64_MAX
    yield Case("empty", [], [], [])
    yield Case("missing-from-empty", [], [], [7, -2, 7])
    yield Case("singleton", [7], [12], [7, 1, 7])
    yield Case("all-equal", [4, 4, 4], [3, -2, 9], [4, 6, 4])
    yield Case("nonadjacent", [3, -2, 3, 7, -2, 3], [10, 20, -4, 8, 5, 1],
               [7, 99, -2, 3, 99])
    yield Case("all-distinct", [9, -3, 2, 0], [1, 2, 3, 4], [-3, 4, 9])
    yield Case("empty-queries", [3, 1, 3], [4, 5, 6], [])
    yield Case("binary-integers", [0, 1, 0, 1], [10, 2, -3, 4], [0, 1, 2])
    yield Case("beyond-float-exactness", [2**53, 2**53 + 1, 2**53, -(2**53 + 1)],
               [2, 3, 5, 7], [2**53 + 1, 2**53 + 2, -(2**53 + 1)])
    yield Case("int64-key-limits", [lo, hi, lo, hi, lo + 1], [1, 2, 3, 4, 5],
               [lo, hi - 1, hi, lo + 1])
    yield Case("int64-value-limits", [5, 8, 5, 8], [hi, lo, 0, 0], [8, 5, 9])
    yield Case("cancellation", [2, -1, 2, -1, 2], [hi, -3, -hi, 3, 7], [2, -1, 0])
    # Every short ordering over three integer keys, with position-dependent sums.
    for length in range(5):
        for i, keys in enumerate(product((-1, 0, 2), repeat=length)):
            yield Case(f"sweep-{length}-{i}", list(keys),
                       [(-1)**j * (j + 1) for j in range(length)], [2, 7, -1, 0, 7])


def float_cases():
    # Adjacent pairs compare equal at J's default 2^-44 tolerance; endpoints do not.
    triple = [1.0, 1.0 + 0.75 * 2**-44, 1.0 + 1.5 * 2**-44]
    queries = triple + [1.0 - 0.75 * 2**-44, 1.0 + 2.25 * 2**-44,
                        1.0 + 3 * 2**-44]
    for i, keys in enumerate(permutations(triple)):
        yield Case(f"float-{i}", list(keys), [10, 20, 30], queries,
                   compare.DType.FLOAT)


def invalid_cases():
    yield Case("mismatch-short", [1, 2, 1], [5, 6], [])
    yield Case("mismatch-long", [1, 2], [5, 6, 7], [])
    yield Case("mismatch-no-values", [1, 2], [], [])
    yield Case("mismatch-no-keys", [], [7], [])


def phrases():
    verbs = {}
    for line in (HERE / "keys.mojj").read_text().splitlines():
        if line.strip():
            name, body = line.split(" is ", 1)
            verbs[name] = expand_verbs(body, verbs)
    return verbs


# An ID, Mojj phrase, valence, and independent J spelling for each result.
OPERATIONS = (
    ("mask", "firstSeen", compare.Mode.MONAD, "~: k"),
    ("duplicates", "duplicates", compare.Mode.MONAD, "-. ~: k"),
    ("unique", "unique", compare.Mode.MONAD, "~. k"),
    ("member", "member", compare.Mode.DYAD, "q e. k"),
    ("sums", "sums", compare.Mode.DYAD, "k +//. v"),
    ("groups", "groups", compare.Mode.MONAD, "(~. k) =/ k"),
    ("pairs", "same", compare.Mode.MONAD, "k =/ k"),
)


def sources(cases, invalid):
    verbs = phrases()
    mojo = [compare.MOJO_HEADER, "def emit_case(id: String, k: Noun, v: Noun, q: Noun) raises:"]
    for label, name, mode, _ in OPERATIONS:
        arguments = "k" if mode == compare.Mode.MONAD else (
            "q, k" if name == "member" else "k, v")
        mojo.append(f'    emit(id + "/{label}", Expr[{json.dumps(verbs[name])}].{mode}({arguments}))')
    mojo.extend(["\ndef emit_invalid(id: String, k: Noun, v: Noun) raises:",
                 "    try:",
                 f'        emit(id, Expr[{json.dumps(verbs["sums"])}].dyad(k, v))',
                 "    except:", '        print("ERROR|" + id)',
                 "\ndef main() raises:"])
    j = [compare.J_HEADER, "'tolerance' emit 9!:18''"]
    for case in cases:
        nouns = [noun(case.keys, case.dtype), noun(case.values, compare.DType.INT),
                 noun(case.queries, case.dtype)]
        mojo.append(f'    emit_case("{case.name}", {", ".join(map(compare.mojo_noun, nouns))})')
        j.extend(f"{name} =: {compare.j_noun(value)}" for name, value in zip(("k", "v", "q"), nouns))
        j.extend(f"'{case.name}/{label}' emit {expression}" for label, _, _, expression in OPERATIONS)
        if case.dtype == compare.DType.FLOAT:
            j.append(f"'{case.name}/exact-mask' emit ~:!.0 k")
            j.append(f"'{case.name}/exact-member' emit q e.!.0 k")
    j.append("invalidcases=: 3 : 0")
    for case in invalid:
        nouns = [noun(case.keys, case.dtype), noun(case.values, compare.DType.INT)]
        mojo.append(f'    emit_invalid("{case.name}", {", ".join(map(compare.mojo_noun, nouns))})')
        j.extend([" try.",
                  f"  '{case.name}' emit {compare.j_noun(nouns[0])} +//. {compare.j_noun(nouns[1])}",
                  " catch.", f"  output 'ERROR|{case.name}'", " end."])
    j.extend([
        ")", "invalidcases''",
    ])
    return "\n".join(mojo), "\n".join(j)


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def check(j_results, mojj_results, integers, floats, invalid):
    expected_ids = {f"{case.name}/{op[0]}" for case in integers + floats for op in OPERATIONS}
    expected_ids |= {case.name for case in invalid}
    j_extra = {"tolerance"} | {f"{case.name}/{op}" for case in floats
                              for op in ("exact-mask", "exact-member")}
    require(set(mojj_results) == expected_ids, "Missing/extra Mojj results")
    require(set(j_results) == expected_ids | j_extra, "Missing/extra J results")
    for case in integers:
        for label, *_ in OPERATIONS:
            name = f"{case.name}/{label}"
            jr, mr = j_results[name], mojj_results[name]
            require(jr["status"] == mr["status"] == compare.Status.VALUE, name)
            require(jr["shape"] == mr["shape"] and jr["rank"] == mr["rank"]
                    and jr["values"] == mr["values"], f"{name}: J {jr}, Mojj {mr}")
            require(jr["dtype"] == mr["dtype"], f"{name}: dtype J {jr}, Mojj {mr}")
    require(j_results["tolerance"]["values"] == [2**-44], "Unexpected J tolerance")
    for case in invalid:
        require(j_results[case.name]["status"] == mojj_results[case.name]["status"]
                == compare.Status.ERROR, f"Expected length mismatch: {case.name}")
    differences = []
    # Positions of the middle value in the nontransitive equality chain
    # determine both the selected representatives and the two possible sums.
    sum_witnesses = {
        "float-0": ([30, 30], [30]), "float-5": ([30, 30], [30]),
        "float-1": ([40, 20], [40, 50]), "float-4": ([40, 20], [40, 50]),
        "float-2": ([60], [60]), "float-3": ([60], [60]),
    }
    expected_differences = {
        f"float-{i}/{label}" for i in (0, 5)
        for label in ("mask", "duplicates", "unique", "groups", "sums")
    } | {"float-1/sums", "float-4/sums"}
    for case in floats:
        j_sums, mojj_sums = sum_witnesses[case.name]
        require(j_results[f"{case.name}/sums"]["values"] == j_sums, case.name)
        require(mojj_results[f"{case.name}/sums"]["values"] == mojj_sums, case.name)
        # Pairwise equality/membership stay correct even when uniqueness is wrong.
        for label in ("pairs", "member"):
            name = f"{case.name}/{label}"
            require(j_results[name] == mojj_results[name], f"Float witness {name}")
        require(j_results[f"{case.name}/exact-mask"]["values"] == [1, 1, 1], case.name)
        require(j_results[f"{case.name}/member"]["values"] == [1, 1, 1, 1, 1, 0], case.name)
        require(j_results[f"{case.name}/exact-member"]["values"] == [1, 1, 1, 0, 0, 0], case.name)
        for label, *_ in OPERATIONS:
            name = f"{case.name}/{label}"
            # Exact comparison is essential: compare.equal_values' float tolerance
            # is broader than the separation of the witness keys.
            if j_results[name] != mojj_results[name]:
                differences.append(name)
    require(j_results["float-0/mask"]["values"] == [1, 0, 1], "J representative witness changed")
    require(mojj_results["float-0/mask"]["values"] == [1, 0, 0], "Expected float counterexample disappeared")
    require(set(differences) == expected_differences, f"Unexpected float differences: {differences}")
    return differences


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, help="Optional full evidence JSON")
    parser.add_argument("--compile-timeout-seconds", type=int, default=600)
    args = parser.parse_args()
    jconsole, pin = compare.runtime(False, None)
    integers, floats, invalid = list(integer_cases()), list(float_cases()), list(invalid_cases())
    mojo, j = sources(integers + floats, invalid)
    with TemporaryDirectory(prefix="mojj-integer-keys-") as directory:
        scratch = Path(directory)
        j_file = scratch / "oracle.ijs"
        j_file.write_text(j + "\noutput 'DONE'\n2!:55''\n")
        j_path = str(j_file).replace("'", "''")
        j_output = compare.run([str(jconsole), "-jprofile", "/dev/null"],
                               input=f"0!:0 <'{j_path}'\n")
        require("DONE" in j_output.splitlines(), j_output[-4000:])
        require("VERSION|" + pin["version"] in j_output.splitlines(), "Unexpected J version")
        source, binary = scratch / "check.mojo", scratch / "check"
        source.write_text(mojo)
        compare.run(["pixi", "run", "mojo", "build", "--fp-mode", "contract=off", "-I",
                     str(ROOT / "src"), str(source), "-o", str(binary)],
                    timeout=args.compile_timeout_seconds)
        mojj_output = compare.run([str(binary)])
    jr = compare.parse_results(j_output, True)
    mr = compare.parse_results(mojj_output, False)
    differences = check(jr, mr, integers, floats, invalid)
    if args.output:
        args.output.write_text(json.dumps({"j_runtime": pin, "integer_cases": len(integers),
            "operations_per_case": len(OPERATIONS), "float_cases": len(floats),
            "length_mismatch_cases": len(invalid),
            "float_differences": differences, "j": jr, "mojj": mr}, indent=2) + "\n")
    print(f"{len(integers)} integer cases / {len(integers) * len(OPERATIONS)} values, shapes and dtypes agree with pinned J")
    print(f"{len(invalid)} mismatched key/value lengths rejected by both runtimes")
    print(f"{len(floats)} tolerance-sensitive Float64 permutations: {len(differences)} deliberate differences; integer-only contract retained")
    print(f"J: {pin['version']}")


if __name__ == "__main__":
    main()
