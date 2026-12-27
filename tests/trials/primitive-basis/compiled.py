"""Compile one-line primitive trials in groups and always check every display.

Only .mojj paths inside this directory are supported. This bypasses the REPL.
With --exact, also compare full result nouns within each source block.
"""

from __future__ import annotations

import argparse
import functools
import json
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

from run_mojj import HERE, ROOT, check_derived_file, partition, select

sys.path.insert(0, str(ROOT / "bin"))
from mojj_prompt import expand_verbs
from mojj_worklist import ASSIGN

TARGET_LINES = 280
MARKER = "__MOJJ_TRIAL__"
IMPORTS = "from mojj._session import Session, assign_phrase, evaluate, display, validate_name"


def classify(binary, phrase):
    answer = subprocess.check_output([binary, phrase], text=True).strip()
    if answer not in ("True", "False"):
        raise ValueError(f"unexpected classifier output {answer!r}")
    return answer == "True"


def sentences(path):
    for number, raw in enumerate(path.read_text().splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        # This is a runner for the checked-in examples, not a second CLI.
        if (not line.isascii() or not line.isprintable() or line.startswith(":")
                or line.split()[0] in {"import", "visit", "modifier"}
                or line.count("(") != line.count(")") or "=:" in line):
            raise ValueError(f"{path}:{number}: expected a one-line trial sentence")
        yield number, line


def trial(path, index, is_verb, *, exact=False):
    verbs = {}
    source_line = first = None
    lines = [f"def trial_{index}() raises:", "    var env = Session()"]
    for number, line in sentences(path):
        binding = ASSIGN.fullmatch(line)
        phrase = expand_verbs(binding[2] if binding else line, verbs).strip()
        literal = json.dumps(phrase)
        if not binding:
            if not exact or source_line is None:
                lines.append(f"    display(evaluate[{literal}](env))")
                continue
            result = f"result_{number}"
            lines.extend([
                f"    var {result} = evaluate[{literal}](env)",
                f"    display({result})",
            ])
            if first is None:
                first = number, result
            else:
                label = path.relative_to(ROOT) if path.is_relative_to(ROOT) else path
                message = json.dumps(
                    f"{label}:{number}: exact check failed against line {first[0]} "
                    f"(source block at line {source_line}): "
                )
                lines.extend([
                    "    try:",
                    f"        same({result}, {first[1]})",
                    "    except error:",
                    f"        raise Error({message} + String(error))",
                ])
            continue

        name = binding[1]
        if name == "source":
            source_line, first = number, None
        verb = is_verb(phrase)
        if verb:
            verbs[name] = phrase
        else:
            verbs.pop(name, None)
        # Check the runtime parser's decision against the compiled assignment.
        lines.extend([
            f'    validate_name("{name}")',
            f'    if assign_phrase[{literal}](env, "{name}") != {verb}:',
            f'        raise Error("trial {index} line {number}: binding changed kind")',
        ])
    return "\n".join(lines)


def program(paths, is_verb, *, exact=False):
    functions = [IMPORTS]
    if exact:
        functions.append("from test_reference_expr import same")
    calls = ["def main() raises:"]
    for index, path in enumerate(paths):
        functions.append(trial(path, index, is_verb, exact=exact))
        calls.extend([f'    print("{MARKER}{index}")', f"    trial_{index}()"])
    return "\n\n".join(functions + ["\n".join(calls)]) + "\n"


def results(stdout, count):
    blocks = []
    for line in stdout.splitlines():
        if line.startswith(MARKER):
            if line != f"{MARKER}{len(blocks)}":
                raise ValueError(f"unexpected trial boundary {line!r}")
            blocks.append([])
        elif not blocks:
            raise ValueError(f"unexpected output before first trial {line!r}")
        else:
            blocks[-1].append(line)
    if len(blocks) != count:
        raise ValueError(f"expected {count} trials, got {len(blocks)}")
    return ["\n".join(block) for block in blocks]


def select_trials(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--exact", action="store_true",
                        help="Compare dimensions, dtype and all atoms in source blocks")
    parser.add_argument("--shard", metavar="I/N", help="Run part I of N, numbered from one")
    parser.add_argument("paths", nargs="*")
    args = parser.parse_args(argv)
    forwarded = ["--shard", args.shard] if args.shard is not None else []
    paths, check_boolean = select(forwarded + ["--", *args.paths], description=__doc__)
    return paths, check_boolean, args.exact


def main(argv):
    paths, check_boolean, exact = select_trials(argv)
    if not paths or any(p.parent != HERE or p.suffix != ".mojj" for p in paths):
        raise ValueError("expected primitive-basis .mojj files")
    with TemporaryDirectory() as tmp:
        binary = Path(tmp) / "classify"
        subprocess.run(["mojo", "build", "-I", "src", HERE / "classify.mojo",
                        "-o", binary], cwd=ROOT, check=True)
        is_verb = functools.cache(functools.partial(classify, binary))
        lines = sum(len(path.read_text().splitlines()) for path in paths)
        count = (lines + TARGET_LINES - 1) // TARGET_LINES
        groups = partition(paths, max(1, min(len(paths), count)))
        for index, group in enumerate(groups):
            source = Path(tmp) / f"group_{index}.mojo"
            print(source.stem, *(p.name for p in group), flush=True)
            source.write_text(program(group, is_verb, exact=exact))
            command = ["mojo", "run", "-I", "src"]
            if exact:
                command.extend(["-I", "tests"])
            output = subprocess.check_output([*command, source], cwd=ROOT, text=True)
            for path, block in zip(group, results(output, len(group))):
                print(path.relative_to(ROOT), flush=True)
                print(block, flush=True)
                if check_derived_file(path, block):
                    return 1
    if check_boolean:
        return subprocess.call([sys.executable, HERE / "boolean.py"], cwd=ROOT)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
