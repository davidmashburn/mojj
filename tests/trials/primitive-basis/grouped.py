"""Run checked-in one-line trials through the CLI in bounded Mojo REPL cells."""

import functools
import runpy
import subprocess
import sys
from pathlib import Path
from textwrap import indent

from compiled import classify, sentences
from run_mojj import HERE, MOJJ

CLI = runpy.run_path(str(MOJJ))
BOUNDARY = "__MOJJ_TRIAL_LINE__"
GROUP_SIZE = 24


def run_group(proc, actions, exchange):
    # Each display needs a local value with a shared env. A runtime "if True"
    # warns on every statement and can split a result on the merged REPL stream.
    body = ["try:"]
    expected = []
    for action, verb in actions:
        body += [f'    print("{BOUNDARY}")', "    comptime if True:", indent(action, "        ")]
        expected.append(BOUNDARY)
        if verb:
            expected.append(CLI["VERB"])
    body += ["except e:", f'    print("{CLI["ERROR"]}", e, sep="")']
    lines = exchange(proc, "\n".join(body))
    if [line for line in lines if line in (BOUNDARY, CLI["VERB"])] != expected:
        raise ValueError("grouped REPL binding or statement count changed")


def grouped(proc, source, modules, is_verb):
    pending = []

    def emit(action, phrase):
        # Predict only the binding needed to expand subsequent lines. Verify
        # every prediction against assign_phrase in the actual REPL cell.
        verb = phrase is not None and is_verb(phrase)
        pending.append((action, verb))
        return [CLI["VERB"]] if verb else []

    for _, sentence in source:
        CLI["submit"](proc, sentence, modules, modules.main, emit=emit)
        if len(pending) == GROUP_SIZE:
            run_group(proc, pending, CLI["exchange"])
            pending.clear()
    if pending:
        run_group(proc, pending, CLI["exchange"])
    return 0


def main(path, binary):
    if path.parent != HERE or path.suffix != ".mojj":
        raise ValueError("expected a primitive-basis .mojj file")
    source = list(sentences(path))
    is_verb = functools.cache(functools.partial(classify, binary))
    return CLI["run"](source, path.parent, driver=functools.partial(grouped, is_verb=is_verb))


if __name__ == "__main__":
    try:
        sys.exit(main(Path(sys.argv[1]).resolve(), sys.argv[2]))
    except (OSError, RuntimeError, ValueError, subprocess.CalledProcessError) as exc:
        sys.exit(str(exc))
