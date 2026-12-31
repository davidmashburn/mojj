"""Compile checked-in assignments and interpret the same parser nodes."""
from pathlib import Path
import argparse
import json
import re
import subprocess
import tempfile
import sys

sys.dont_write_bytecode = True
from native import build, extract, parse


BASIS = "tests/trials/primitive-basis"


def prepare(mojj, work):
    files = ["diagonal-gather.mojj", "diagonal-gather.mojo", "reverse-2d.mojj",
             "reverse-leading.mojj", "transpose.mojj"]
    expand = extract(mojj, work, [f"{BASIS}/{name}" for name in files])["expand_verbs"]

    def program(file):
        aliases, steps = {}, []
        for line in (work / BASIS / file).read_text().splitlines():
            if not line:
                continue
            if " is " not in line:
                if len(steps) == 1:
                    steps.append(("derived", expand(line, aliases)))
                break
            name, rhs = line.split(" is ", 1)
            if name == "source":
                steps.append(("source", None))
            elif steps:
                steps.append((name, expand(rhs, aliases)))
            else:
                aliases[name] = expand(rhs, aliases)
        assert steps.pop(0) == ("source", None)
        assert steps[-1][0] == "derived"
        return steps

    programs = {
        "diag": program("diagonal-gather.mojj"),
        "flip": program("reverse-2d.mojj"),
        "swap": program("transpose.mojj"),
        "signed": program("reverse-leading.mojj"),
    }
    compiled = (work / BASIS / "diagonal-gather.mojo").read_text()
    eager = re.search(r'comptime EAGER_STRIDE = "([^"]+)"', compiled)[1]
    programs["eager"] = [("derived", f"({eager}) source")]
    definitions = []
    for name, steps in programs.items():
        lines = [f"def {name}(matrix: Noun) raises -> Noun:",
                 "    var env = Session()", '    env.assign("source", matrix.copy())']
        for target, rhs in steps:
            lines.append(f'    env.assign("{target}", evaluate[{json.dumps(rhs)}, False](env))')
        lines.append('    return env.lookup("derived")')
        definitions.append("\n".join(lines))
    template = Path(__file__).with_name("probe.mojo").read_text()
    (work / "probe.mojo").write_text(template.replace("# PROGRAMS", "\n\n\n".join(definitions)))
    return programs, build(mojj, work)


def references(rows, cols):
    matrix = [[10 * i + j + 1 for j in range(cols)] for i in range(rows)]
    diag = [item for i, row in enumerate(matrix) for j, item in enumerate(row) if i == j]
    backwards = list(reversed(matrix))
    return [
        ((len(diag),), diag),
        ((rows, cols), [v for row in backwards for v in row]),
        ((cols, rows), [v for col in zip(*matrix) for v in col]),
        ((cols, rows), [v for col in zip(*backwards) for v in col]),
        ((rows, cols), [v for row in backwards for v in row]),
    ]


def verify(probe, programs):
    from model import interpret, Unknown, display
    diag, flip, swap = (interpret(programs[name]) for name in ("diag", "flip", "swap"))
    signed = interpret(programs["signed"])
    assert signed.data == flip.data
    predictions = [diag, flip, swap, interpret(programs["swap"], flip), signed]
    for prediction in predictions:
        print(display(prediction.data))
    native = iter(subprocess.check_output([probe], text=True).splitlines())
    cases = atoms = 0
    for r in range(7):
        for c in range(7):
            labels = [10 * i + j + 1 for i in range(r) for j in range(c)]
            for expected, prediction in zip(references(r, c), predictions, strict=True):
                dims, offsets = prediction.specialize(r, c)
                assert (dims, [labels[j] for j in offsets]) == expected
                line = next(native)
                match = re.fullmatch(r"(\d+) (\d+) (\[.*?\]) (\[.*\])", line)
                assert match and (int(match[1]), int(match[2])) == (r, c), line
                assert (tuple(json.loads(match[3])), json.loads(match[4])) == expected
                cases += 1
                atoms += len(offsets)
    assert list(native) == ["extremes passed"]
    assert (cases, atoms) == (245, 1855)
    print(cases, "native/model/reference matches,", atoms, "offsets")
    for key in ("data", "derived_data"):
        try:
            interpret(programs[key])
        except Unknown as error:
            assert str(error) == "data-dependent gather"
        else:
            raise AssertionError("accepted data-dependent indices")
    maximum = 2**63 - 1
    for invalid in [(-1, 2), (0, maximum + 1), (maximum, 2), (1.5, 2)]:
        try:
            diag.specialize(*invalid)
        except Unknown as error:
            assert str(error) == "invalid dimensions"
        else:
            raise AssertionError("invalid shape passed")
    eager = interpret(programs["eager"])
    for dims in [(0, maximum), (maximum, 0)]:
        assert diag.specialize(*dims) == ((0,), [])
    try:
        eager.specialize(0, maximum)
    except OverflowError as error:
        print("eager scalar overflow", error)
    else:
        raise AssertionError("lost overflow on empty shape")
    print("two unknown gathers, empty diagonals and eager overflow checked")


def main():
    if not __debug__:
        raise SystemExit("This experiment requires Python assertions")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        programs, kinds = prepare(args.mojj.resolve(), work)
        programs["data"] = [("derived", "(ravel gather ravel) source")]
        programs["derived_data"] = [("derived", "((1 plus ravel) gather ravel) source")]
        probe = work / "probe"
        verify(probe, parse(probe, programs, kinds))


if __name__ == "__main__":
    main()
