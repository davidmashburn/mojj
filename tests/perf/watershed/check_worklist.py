"""Compile the standalone worklist example once and compare its label images to Mahotas."""
import json
import subprocess
import sys
from pathlib import Path
from textwrap import indent

import mahotas
import numpy as np

from check import OUT, ROOT, arguments, cases, invoke

sys.path.insert(0, str(ROOT / "bin"))
from mojj_worklist import ASSIGN, lower_visit

HERE = Path(__file__).resolve().parent
EXAMPLE = ROOT / "examples/algorithms/worklist-watershed.mojj"


def binding(line):
    match = ASSIGN.fullmatch(line)
    if not match:
        raise ValueError(f"expected a binding in the watershed example: {line}")
    name, expression = match.groups()
    return name, expression.strip()


def build(program, executable):
    # Supply the two images from the existing trial driver. Compile every
    # algorithm statement and the output expression directly from the example.
    lines = [line for line in program.splitlines() if line.strip()]
    input_names = [binding(line)[0] for line in lines[:2]]
    if input_names != ["surface", "markers"]:
        raise ValueError("expected surface and markers as example inputs")
    visit = next(i for i, line in enumerate(lines) if line.startswith("visit "))
    source = """from mojj import Noun
from mojj._session import Session, assign_phrase, evaluate, validate_name
from mojj._site_worklist import SiteWorklist

comptime Height = Int

def flood(heights: List[Int], seeds: List[Int], width: Int) raises -> List[Int]:
    var env = Session()
    var dims = List[Int]([len(heights) // width, width])
    env.assign("surface", Noun(heights).with_shape(dims))
    env.assign("markers", Noun(seeds).with_shape(dims))
"""
    for line in lines[2:visit]:
        name, expression = binding(line)
        source += f"    _ = assign_phrase[{json.dumps(expression)}](env, {json.dumps(name)})\n"
    source += indent(lower_visit(lines[visit], lines[visit + 1:-1], {}), "    ") + "\n"
    source += f"    var result = evaluate[{json.dumps(lines[-1])}](env)\n"
    source += """    if result.dims() != dims or not result.is_int():
        raise Error("worklist example must produce an integer image of the input shape")
    return result.as_ints()
"""
    OUT.mkdir(parents=True, exist_ok=True)
    generated = OUT / f"{executable}.mojo"
    generated.write_text(source + "\n" + (HERE / "driver.mojo.in").read_text())
    subprocess.run(["pixi", "run", "--locked", "mojo", "build", "-I", "src", str(generated),
                    "-o", str(OUT / executable)], cwd=ROOT, check=True)


def main():
    if (mahotas.__version__, np.__version__) != ("1.4.19", "2.5.5"):
        raise SystemExit("install mahotas==1.4.19 and numpy==2.5.5")
    program = EXAMPLE.read_text()
    four_neighbors = "adjacent is 1 equal vertical plus horizontal"
    eight_neighbors = "adjacent is (vertical less 2) and horizontal less 2"
    if program.count(four_neighbors) != 1:
        raise ValueError("expected one four-neighbor rule in the watershed example")
    build(program, "worklist")
    build(program.replace(four_neighbors, eight_neighbors), "worklist-eight")
    count = pixels = changed = 0
    for surface, markers in cases():
        expected = mahotas.cwatershed(surface, markers)
        diagonal = mahotas.cwatershed(surface, markers, Bc=np.ones((3, 3), dtype=bool))
        observed = invoke("worklist", arguments(surface, markers))
        if observed != expected.ravel().tolist():
            raise AssertionError((surface, markers, observed, expected))
        observed = invoke("worklist-eight", arguments(surface, markers))
        if observed != diagonal.ravel().tolist():
            raise AssertionError((surface, markers, observed, diagonal))
        changed += int(np.any(expected != diagonal))
        count += 1
        pixels += surface.size
    if not changed:
        raise AssertionError("the corpus must distinguish the two connectivity rules")
    print(f"Each connectivity rule matched Mahotas on {pixels} labels across {count} images."
          f" Connectivity changed the result on {changed} images.")


if __name__ == "__main__":
    main()
