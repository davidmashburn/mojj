"""Run the difference trial with the example and prompt from the pinned tree."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
here = Path(__file__).resolve().parent
sys.path.insert(0, str(here.parent / "index-maps"))
from native import build, extract

example = "examples/algorithms/neighbor-measures.mojj"
mojj = Path(sys.argv[1]).resolve()
with tempfile.TemporaryDirectory() as tmp:
    work = Path(tmp)
    prompt = extract(mojj, work, [example])
    lines = (work / example).read_text().splitlines()
    definitions = dict(line.split(" is ", 1) for line in lines if " is " in line)
    verbs = {"steps": definitions["steps"], "restore": "(sum prefix) of append",
             "fromLeft": "((sum of reverse) prefix) of append"}
    programs = []
    for name, phrase in {
        "SAMPLES": definitions["samples"],
        "STEPS": "steps samples",
        "SHIFTED": "7.0 restore steps samples",
        "ROUND": "(head restore steps) samples",
        "FROM_LEFT": "(head fromLeft steps) samples",
        "RESTORE": "start restore deltas",
        "BACK": "start (steps of restore) deltas",
    }.items():
        expanded = prompt["expand_verbs"](phrase, verbs)
        source = prompt["with_modifiers"](expanded, {"betweenNeighbors": lines[0]})
        programs.append(f"comptime {name} = {json.dumps(source)}")
    probe = (here / "probe.mojo").read_text().replace("# PROGRAMS", "\n".join(programs))
    (work / "probe.mojo").write_text(probe)
    build(mojj, work)
    subprocess.run([work / "probe"], check=True)
