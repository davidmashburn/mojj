"""Build and inspect noun sentences from a fixed local Mojj snapshot."""
from pathlib import Path
import re
import runpy
import subprocess
import tempfile


REVISION = "a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e"


def extract(mojj, work, files):
    with tempfile.TemporaryFile() as archive:
        subprocess.run(["git", "archive", REVISION, "src/mojj", "bin/mojj_prompt.py",
                        *files],
                       stdout=archive, cwd=mojj, check=True)
        archive.seek(0)
        subprocess.run(["tar", "-xf", "-"], stdin=archive, cwd=work, check=True)
    return runpy.run_path(str(work / "bin/mojj_prompt.py"))


def build(mojj, work):
    inspector = Path(__file__).with_name("inspector.mojo")
    (work / "inspector.mojo").write_bytes(inspector.read_bytes())
    subprocess.run(["pixi", "run", "--no-install", "--frozen", "mojo", "build",
                    "--fp-mode", "contract=off", "-I", work / "src", work / "probe.mojo",
                    "-o", work / "probe"], cwd=mojj, check=True)
    text = (work / "src/mojj/_syntax.mojo").read_text()
    block = text.split("struct Kind(", 1)[1].split("    def is_statistic", 1)[0]
    kinds = {int(code): name for name, code in re.findall(
        r"comptime (\w+) = Self\((\d+)\)", block)}
    return kinds


def parse(probe, programs, kinds):
    phrases = list(dict.fromkeys(rhs for steps in programs.values() for _, rhs in steps))
    lines = subprocess.check_output([probe, *phrases], text=True).splitlines()
    trees = []
    for line in lines:
        tag, *fields = line.split()
        if tag == "root":
            nodes = {}
            trees.append((int(fields[0]), nodes))
        else:
            assert tag == "node"
            j, code, a, b, c = map(int, fields[:5])
            nodes[j] = (kinds[code], a, b, c, fields[5])
    trees = dict(zip(phrases, trees, strict=True))
    return {name: [(target, trees[rhs]) for target, rhs in steps]
            for name, steps in programs.items()}
