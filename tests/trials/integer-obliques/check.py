"""Integer anti-diagonal sums and polynomial products versus pinned J and loops."""

import argparse
from dataclasses import dataclass
from datetime import datetime, timezone
from itertools import product
import json
from pathlib import Path
import platform
import sys
from tempfile import TemporaryDirectory
from time import perf_counter

# Do not create bytecode beside the shared, read-only harness imports.
sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path[:0] = [str(ROOT / "tests/reference"), str(ROOT / "bin")]
import compare
from mojj_prompt import expand_verbs

MATRIX_OPERATIONS = ("labels", "ids", "groups", "sums")
POLYNOMIAL_OPERATIONS = ("outer", "staged", "convolve")
LO, HI = compare.INT64_MIN, compare.INT64_MAX


@dataclass(frozen=True)
class Matrix:
    name: str
    rows: int
    columns: int
    values: list[int]


@dataclass(frozen=True)
class Polynomial:
    name: str
    a: list[int]
    b: list[int]


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def noun(values, shape, dtype=compare.DType.INT):
    return dict(dtype=dtype, rank=len(shape), shape=shape, values=values)


def result(values, shape, dtype=compare.DType.INT):
    return dict(status=compare.Status.VALUE, **noun(values, shape, dtype))


def oblique_count(rows, columns):
    return rows + columns - 1 if rows and columns else 0


def matrix_cases():
    # Every 0..6 shape, with distinguishable magnitudes and alternating signs.
    for rows, columns in product(range(7), repeat=2):
        yield Matrix(f"shape-{rows}-{columns}", rows, columns,
                     [(-1)**(r + c) * (100 * (r + 1) + c + 1)
                      for r in range(rows) for c in range(columns)])
    for rows, columns in ((2, 3), (3, 2), (3, 4), (4, 3)):
        yield Matrix(f"positions-{rows}-{columns}", rows, columns,
                     [10 * (r + 1) + c + 1 for r in range(rows) for c in range(columns)])
    yield Matrix("all-zero", 3, 5, [0] * 15)
    yield Matrix("binary-integers", 2, 3, [1, 0, 1, 0, 1, 0])
    for rows, columns in ((1, 4), (4, 1)):
        yield Matrix(f"endpoint-axis-{rows}-{columns}", rows, columns,
                     [HI, LO, 2**53 + 1, -(2**53 + 1)])
    yield Matrix("endpoint-rectangle", 2, 3, [HI, LO, 1, HI, -1, LO])
    yield Matrix("endpoint-transpose", 3, 2, [HI, HI, LO, -1, 1, LO])
    yield Matrix("endpoint-cancellation", 3, 3,
                 [HI, HI, HI, -HI, -HI, -HI, 0, 0, 0])
    yield Matrix("min-plus-max", 2, 2, [0, LO, HI, 0])
    for index, values in enumerate(product((-1, 0, 2), repeat=4)):
        yield Matrix(f"exhaustive-2x2-{index}", 2, 2, list(values))


def polynomial_cases():
    yield Polynomial("example", [2, -3, 1], [-1, 4, 2, -1])
    a, b = [3, -5, 0, 12, -7, 2, 0, -1, 4], [-2, 6, 1, 0, -3, 2]
    yield Polynomial("unequal-9x6", a, b)
    yield Polynomial("unequal-6x9", b, a)
    yield Polynomial("identity", [1], a)
    yield Polynomial("zero-polynomial", [0], b)
    yield Polynomial("trailing-zero-coefficients", [2, -3, 0, 0], [0, 4, 0])
    yield Polynomial("interior-cancellation", [1, -1, 1, -1, 1], [1, 1, 1])
    yield Polynomial("binary-integers", [0, 1, 1], [1, 0, 1, 0])
    yield Polynomial("int64-min", [LO], [1])
    yield Polynomial("int64-max", [HI], [1])
    yield Polynomial("min-with-zero", [LO, HI], [1, 0])
    yield Polynomial("max-cancellation", [HI, -HI], [1, 1])
    yield Polynomial("min-plus-max", [LO, HI], [1, 1])
    yield Polynomial("beyond-float-exactness", [2**53 + 1, -(2**53 + 1)], [1, 1])
    yield Polynomial("near-max-product", [3037000499, 1], [3037000499, -1, 0])
    yield Polynomial("exact-min-product", [-(2**62), 1], [2, -1])
    for m, n in product(range(7), repeat=2):
        yield Polynomial(f"lengths-{m}-{n}",
                         [(-1)**i * (3 * i + 2) for i in range(m)],
                         [(-1)**(j + 1) * (2 * j + 3) for j in range(n)])
    vectors = [list(v) for length in (1, 2) for v in product((-1, 0, 2), repeat=length)]
    for index, (a, b) in enumerate(product(vectors, repeat=2)):
        yield Polynomial(f"exhaustive-short-{index}", a, b)


def exact_accumulate(terms, count):
    """Python integers; bound every product, partial sum and every subset sum."""
    sums, positive, negative = [0] * count, [0] * count, [0] * count
    for diagonal, value in terms:
        require(type(value) is int and LO <= value <= HI, "Input/product outside Int64")
        sums[diagonal] += value
        positive[diagonal] += max(0, value)
        negative[diagonal] += min(0, value)
        require(LO <= sums[diagonal] <= HI, "Partial sum outside Int64")
    # Stronger than checking the final sum: any summation order fits Int64.
    require(all(x <= HI for x in positive) and all(x >= LO for x in negative),
            "A summation order could overflow Int64")
    return sums


def matrix_expected(case):
    rows, columns = case.rows, case.columns
    require(len(case.values) == rows * columns, case.name)
    count = oblique_count(rows, columns)
    labels = [r + c for r in range(rows) for c in range(columns)]
    # No grouping mask or dot product in this independent oracle.
    sums = exact_accumulate(((r + c, case.values[r * columns + c])
                             for r in range(rows) for c in range(columns)), count)
    return dict(labels=result(labels, [rows * columns]),
                ids=result(list(range(count)), [count]),
                groups=result([int(d == key) for d in range(count) for key in labels],
                              [count, rows * columns], compare.DType.BOOL),
                sums=result(sums, [count]))


def polynomial_expected(case):
    count = oblique_count(len(case.a), len(case.b))
    # Direct coefficient multiplication/accumulation, without constructing a matrix.
    sums = exact_accumulate(((i + j, x * y) for i, x in enumerate(case.a)
                             for j, y in enumerate(case.b)), count)
    outer = [x * y for x in case.a for y in case.b]
    return dict(outer=result(outer, [len(case.a), len(case.b)]),
                staged=result(sums, [count]), convolve=result(sums, [count]))


def phrases():
    verbs = {}
    for line in (HERE / "obliques.mojj").read_text().splitlines():
        if line.strip():
            name, body = line.split(" is ", 1)
            require(name not in verbs, f"Duplicate word: {name}")
            verbs[name] = expand_verbs(body, verbs)
    return verbs


def example_source(verbs):
    """Replay the example's actual noun sentences through the CLI's Session API."""
    qualified = {f"obliques.{name}": body for name, body in verbs.items()}
    source, displays = ["def emit_example() raises:", "    var env = Session()"], 0
    lines = [line.strip() for line in (HERE / "example.mojj").read_text().splitlines() if line.strip()]
    require(lines and lines[0] == "import obliques", "Expected the example to import its module first")
    for line in lines[1:]:
        if " is " in line:
            name, body = line.split(" is ", 1)
            source.append(f'    _ = assign_phrase[{json.dumps(expand_verbs(body, qualified))}](env, {json.dumps(name)})')
        else:
            source.append(f'    emit("example/{displays}", evaluate[{json.dumps(expand_verbs(line, qualified))}](env))')
            displays += 1
    require(displays == 7, "Example display count changed; update its independent expectations")
    return source


def sources(matrices, polynomials, probes):
    verbs = phrases()
    mojo = [compare.MOJO_HEADER,
            "from mojj._session import Session, assign_phrase, evaluate\n",
            "def emit_matrix(id: String, matrix: Noun) raises:"]
    for operation in MATRIX_OPERATIONS:
        mojo.append(f'    emit(id + "/{operation}", Expr[{json.dumps(verbs[operation])}].monad(matrix))')
    mojo += ["\ndef emit_poly(id: String, a: Noun, b: Noun) raises:",
             '    var outer = Expr["times insert"].dyad(a, b)',
             '    emit(id + "/outer", outer)',
             f'    emit(id + "/staged", Expr[{json.dumps(verbs["sums"])}].monad(outer))',
             f'    emit(id + "/convolve", Expr[{json.dumps(verbs["convolve"])}].dyad(a, b))',
             *example_source(verbs), "\ndef main() raises:", "    emit_example()"]
    j = [compare.J_HEADER]
    for case in matrices:
        value = noun(case.values, [case.rows, case.columns])
        mojo.append(f'    emit_matrix("matrix/{case.name}", {compare.mojo_noun(value)})')
        j += [f"m=: {compare.j_noun(value)}",
              f"labels=: , (i. {case.rows}) +/ (i. {case.columns})",
              f"ids=: i. {oblique_count(case.rows, case.columns)}"]
        for operation, phrase in (("labels", "labels"), ("ids", "ids"),
                                  ("groups", "ids =/ labels"), ("sums", "+//. m")):
            j.append(f"'matrix/{case.name}/{operation}' emit {phrase}")
    for case in polynomials:
        a, b = noun(case.a, [len(case.a)]), noun(case.b, [len(case.b)])
        mojo.append(f'    emit_poly("polynomial/{case.name}", {compare.mojo_noun(a)}, {compare.mojo_noun(b)})')
        j += [f"a=: {compare.j_noun(a)}", f"b=: {compare.j_noun(b)}", "m=: a */ b"]
        for operation, phrase in (("outer", "m"), ("staged", "+//. m"),
                                  ("convolve", "+//. a */ b")):
            j.append(f"'polynomial/{case.name}/{operation}' emit {phrase}")
    # These are J-only witnesses. The Mojj phrase implements sums, not ordered u/.
    for case in probes:
        j.append(f"m=: {compare.j_noun(noun(case.values, [case.rows, case.columns]))}")
        j += [f"'order/{case.name}/code' emit (100&#.)/. m",
              f"'order/{case.name}/subtract' emit -//. m"]
    return "\n".join(mojo) + "\n", "\n".join(j) + "\noutput 'DONE'\n2!:55''\n"


def order_expected(case):
    codes, differences = [], []
    for diagonal in range(oblique_count(case.rows, case.columns)):
        items = [case.values[r * case.columns + c] for r in range(case.rows)
                 for c in range(case.columns) if r + c == diagonal]
        code = 0
        for value in items:
            code = 100 * code + value
        difference = items[-1]
        for value in reversed(items[:-1]):
            difference = value - difference
        codes.append(code)
        differences.append(difference)
    return dict(code=result(codes, [len(codes)]),
                subtract=result(differences, [len(differences)]))


def parse(output, is_j):
    ids = [line.split("|", 2)[1] for line in output.splitlines() if line.startswith("RESULT|")]
    require(len(ids) == len(set(ids)), "Duplicate emitted result ID")
    values = compare.parse_results(output, is_j)
    require(len(values) == len(ids), "Unexpected error result")
    return values


def check_outputs(jr, mr, matrices, polynomials, probes):
    expected = {}
    for category, cases, oracle in (("matrix", matrices, matrix_expected),
                                    ("polynomial", polynomials, polynomial_expected)):
        require(len({case.name for case in cases}) == len(cases), f"Duplicate {category} case")
        for case in cases:
            expected.update({f"{category}/{case.name}/{op}": value for op, value in oracle(case).items()})
    order = {f"order/{case.name}/{op}": value for case in probes
             for op, value in order_expected(case).items()}
    demo = polynomial_expected(polynomials[0])
    require(demo["convolve"]["values"] == [-2, 11, -9, -4, 5, -1], "Example oracle")
    example = [demo["outer"], demo["staged"], demo["convolve"],
               result([11, 33, 66, 69, 57, 34], [6]),
               result([], [0]), result([], [0]), result([], [0])]
    extra = {f"example/{index}": value for index, value in enumerate(example)}
    require(set(jr) == expected.keys() | order.keys(), "Missing/extra J results")
    require(set(mr) == expected.keys() | extra.keys(), "Missing/extra Mojj results")
    for runtime, observed, target in (("J", jr, expected | order),
                                      ("Mojj", mr, expected | extra)):
        for name, wanted in target.items():
            require(observed[name] == wanted,
                    f"{runtime} {name}: wanted {wanted}, observed {observed[name]}")
    return expected, order, extra


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--jconsole", type=Path, help="Existing checksum-matching J; never downloaded")
    parser.add_argument("--mojo", default="mojo", help="Activated pinned Mojo compiler")
    parser.add_argument("--compile-timeout-seconds", type=int, default=180)
    parser.add_argument("--output", type=Path, help="Write JSON evidence to this path")
    args = parser.parse_args()
    start = perf_counter()
    jconsole, pin = compare.runtime(False, args.jconsole)
    version = compare.run([args.mojo, "--version"]).strip()
    require(version.startswith("Mojo 1.1.0 "), f"Unexpected pinned toolchain: {version}")
    matrices, polynomials = list(matrix_cases()), list(polynomial_cases())
    # Reject unsafe fixtures before either fixed-width runtime sees them.
    for case in matrices:
        matrix_expected(case)
    for case in polynomials:
        polynomial_expected(case)
    probes = [case for case in matrices if case.name in ("positions-3-4", "positions-4-3")]
    mojo, j = sources(matrices, polynomials, probes)
    with TemporaryDirectory(prefix=".scratch-", dir=HERE) as directory:
        scratch = Path(directory)
        j_file, source, binary = scratch / "check.ijs", scratch / "check.mojo", scratch / "check"
        j_file.write_text(j)
        source.write_text(mojo)
        before = perf_counter()
        escaped = str(j_file).replace("'", "''")
        jo = compare.run([str(jconsole), "-jprofile", "/dev/null"], input=f"0!:0 <'{escaped}'\n")
        j_seconds = perf_counter() - before
        require("DONE" in jo.splitlines(), jo[-4000:])
        require("VERSION|" + pin["version"] in jo.splitlines(), "Unexpected J version")
        before = perf_counter()
        compare.run([args.mojo, "build", "--fp-mode", "contract=off", "-I", str(ROOT / "src"),
                     str(source), "-o", str(binary)], timeout=args.compile_timeout_seconds)
        compile_seconds = perf_counter() - before
        before = perf_counter()
        mo = compare.run([str(binary)])
        mojj_seconds = perf_counter() - before
    jr, mr = parse(jo, True), parse(mo, False)
    expected, order, example = check_outputs(jr, mr, matrices, polynomials, probes)
    shapes = [(c.rows, c.columns) for c in matrices] + [(len(c.a), len(c.b)) for c in polynomials]
    if args.output:
        source_files = sorted((ROOT / "src/mojj").rglob("*.mojo"))
        tracked = [HERE / "check.py", HERE / "obliques.mojj", HERE / "example.mojj",
                   ROOT / "tests/reference/compare.py", ROOT / "tests/reference/runtime.json",
                   ROOT / "bin/mojj_prompt.py", ROOT / "pixi.toml", ROOT / "pixi.lock"]
        report = dict(timestamp_utc=datetime.now(timezone.utc).isoformat(),
                      revision=compare.run(["git", "rev-parse", "HEAD"]).strip(),
                      planning_revision=compare.run(["git", "rev-parse", "origin/project-planning"]).strip(),
                      platform=f"{platform.system()}-{platform.machine()}",
                      python=platform.python_version(), mojo=version, j_runtime=pin,
                      source_files=len(source_files),
                      source_tree_sha256=compare.sha("\n".join(
                          f"{p.relative_to(ROOT)} {compare.sha(p.read_bytes())}" for p in source_files).encode()),
                      file_sha256={str(p.relative_to(ROOT)): compare.sha(p.read_bytes()) for p in tracked},
                      counts=dict(matrices=len(matrices), polynomials=len(polynomials),
                                  three_way_results=len(expected), j_order_probes=len(order),
                                  example_results=len(example),
                                  max_matrix_atoms=max(r * c for r, c in shapes),
                                  max_group_mask_cells=max(oblique_count(r, c) * r * c for r, c in shapes)),
                      seconds=dict(j=j_seconds, compile=compile_seconds, mojj=mojj_seconds,
                                   total=perf_counter() - start),
                      matrices=[vars(case) for case in matrices],
                      polynomials=[vars(case) for case in polynomials],
                      # Identical typed rows are retained once after all three agree.
                      verified_results={name: mr[name] for name in expected},
                      j_order_results={name: jr[name] for name in order},
                      example_results={name: mr[name] for name in example})
        args.output.write_text(json.dumps(report, indent=2) + "\n")
    print(f"{len(matrices)} matrices, {len(polynomials)} polynomial pairs: {len(expected)} results agree exactly with pinned J and integer loops (values, dtype, rank, shape)")
    print(f"{len(example)} example displays pass; {len(order)} J-only ordering/fold probes pass")
    print(f"J {j_seconds:.3f}s; Mojo compile {compile_seconds:.3f}s; Mojj execution {mojj_seconds:.3f}s (whole batches, not benchmarks)")
    print(f"J: {pin['version']}")


if __name__ == "__main__":
    main()
