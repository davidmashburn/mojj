"""Compile one-line primitive trials in groups and always check every display.

Only .mojj paths inside this directory are supported. This bypasses the REPL.
With --exact, also compare full result nouns within each source block.
With --reference, compare every display and noun assignment to its
unoptimized evaluation.
"""

from __future__ import annotations

import argparse
import functools
import json
import re
import subprocess
import sys
from dataclasses import dataclass
from enum import Enum, auto
from pathlib import Path
from tempfile import TemporaryDirectory

from run_mojj import HERE, ROOT, check_derived_file, partition, select, trial_classifier

sys.path.insert(0, str(ROOT / "bin"))
from mojj_prompt import expand_verbs, with_modifiers
from mojj_worklist import ASSIGN, NAME

TARGET_LINES = 280
MARKER = "__MOJJ_TRIAL__"
IMPORTS = "from mojj._session import Session, assign_phrase, evaluate, display, validate_name, validate_modifier"
MODIFIER = re.compile(rf"modifier[ \t]+({NAME})[ \t]+({NAME})[ \t]+is[ \t]+(.+)")


def classify(binary, phrase):
    answer = subprocess.check_output([binary, phrase], text=True).strip()
    if answer not in ("True", "False"):
        raise ValueError(f"unexpected classifier output {answer!r}")
    return answer == "True"


def sentences(path):
    modifiers = set()
    leading = True
    for number, raw in enumerate(path.read_text().splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        # This is a runner for the checked-in examples, not a second CLI.
        if (not line.isascii() or not line.isprintable() or line.startswith(":")
                or line.split()[0] in {"import", "visit"}
                or line.count("(") != line.count(")") or "=:" in line):
            raise ValueError(f"{path}:{number}: expected a one-line trial sentence")
        if line.split()[0] == "modifier":
            # Native validate_modifier checks the body and reserved names.
            declaration = MODIFIER.fullmatch(line)
            if not leading or declaration is None:
                raise ValueError(f"{path}:{number}: expected a leading modifier declaration")
            name = declaration[1]
            if name in modifiers:
                raise ValueError(f"{path}:{number}: name already bound as modifier: {name}")
            modifiers.add(name)
        else:
            leading = False
            binding = ASSIGN.fullmatch(line)
            if binding and binding[1] in modifiers:
                raise ValueError(f"{path}:{number}: name already bound as modifier: {binding[1]}")
        yield number, line


def comparison(actual, expected, message):
    yield "    try:"
    yield f"        same({actual}, {expected})"
    yield "    except error:"
    yield f"        raise Error({json.dumps(message)} + String(error))"


class Kind(Enum):
    MODIFIER = auto()
    VERB = auto()
    NOUN = auto()
    DISPLAY = auto()


@dataclass(frozen=True)
class Statement:
    number: int
    line: str
    source: str
    kind: Kind
    name: str = ""


def expanded(path, is_verb):
    """Resolve trial aliases once for code generation and recipe inspection."""
    verbs = {}
    modifiers = {}
    for number, line in sentences(path):
        declaration = MODIFIER.fullmatch(line)
        if declaration:
            name = declaration[1]
            modifiers[name] = line
            yield Statement(number, line, line + "\nidentity " + name, Kind.MODIFIER, name)
            continue
        binding = ASSIGN.fullmatch(line)
        phrase = expand_verbs(binding[2] if binding else line, verbs).strip()
        source = with_modifiers(phrase, modifiers)
        if not binding:
            yield Statement(number, line, source, Kind.DISPLAY)
            continue
        name = binding[1]
        if is_verb(source):
            verbs[name] = phrase
            yield Statement(number, line, source, Kind.VERB, name)
        else:
            verbs.pop(name, None)
            yield Statement(number, line, source, Kind.NOUN, name)


def trial(path, index, is_verb, *, exact=False, reference=False):
    source_line = first = None
    label = path.relative_to(ROOT) if path.is_relative_to(ROOT) else path
    lines = [f"def trial_{index}() raises:", "    var env = Session()"]
    for statement in expanded(path, is_verb):
        name, number = statement.name, statement.number
        literal = json.dumps(statement.source)
        if statement.kind == Kind.MODIFIER:
            lines.append(f'    validate_modifier[{literal}](env, "{name}")')
            continue
        if statement.kind == Kind.DISPLAY:
            if not reference and (not exact or source_line is None):
                lines.append(f"    display(evaluate[{literal}](env))")
                continue
            result = f"result_{number}"
            lines.extend([
                f"    var {result} = evaluate[{literal}](env)",
                f"    display({result})",
            ])
            if reference:
                lines.extend(comparison(
                    result, f"evaluate[{literal}, optimize=False](env)",
                    f"{label}:{number}: reference check failed: ",
                ))
            if exact and source_line is not None:
                if first is None:
                    first = number, result
                else:
                    lines.extend(comparison(
                        result, first[1],
                        f"{label}:{number}: exact check failed against line {first[0]} "
                        f"(source block at line {source_line}): ",
                    ))
            continue

        if name == "source":
            source_line, first = number, None
        verb = statement.kind == Kind.VERB
        lines.append(f'    validate_name("{name}")')
        if reference and not verb:
            lines.append(f"    var reference_{number} = evaluate[{literal}, optimize=False](env)")
        # Check the runtime parser's decision against the compiled assignment.
        lines.extend([
            f'    if assign_phrase[{literal}](env, "{name}") != {verb}:',
            f'        raise Error("trial {index} line {number}: binding changed kind")',
        ])
        if reference and not verb:
            lines.extend(comparison(
                f'env.borrow("{name}")', f"reference_{number}",
                f"{label}:{number}: reference check failed: ",
            ))
    return "\n".join(lines)


def program(paths, is_verb, *, exact=False, reference=False):
    functions = [IMPORTS]
    if exact or reference:
        functions.append("from test_reference_expr import same")
    calls = ["def main() raises:"]
    for index, path in enumerate(paths):
        functions.append(trial(path, index, is_verb, exact=exact, reference=reference))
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
    parser.add_argument("--reference", action="store_true",
                        help="Compare displays and noun assignments to unoptimized evaluation")
    parser.add_argument("--shard", metavar="I/N", help="Run part I of N, numbered from one")
    parser.add_argument("paths", nargs="*")
    args = parser.parse_args(argv)
    forwarded = ["--shard", args.shard] if args.shard is not None else []
    paths, check_boolean = select(forwarded + ["--", *args.paths], description=__doc__)
    return paths, check_boolean, args.exact, args.reference


def main(argv):
    paths, check_boolean, exact, reference = select_trials(argv)
    if not paths or any(p.parent != HERE or p.suffix != ".mojj" for p in paths):
        raise ValueError("expected primitive-basis .mojj files")
    with TemporaryDirectory() as tmp:
        is_verb = functools.cache(functools.partial(classify, trial_classifier()))
        lines = sum(len(path.read_text().splitlines()) for path in paths)
        count = (lines + TARGET_LINES - 1) // TARGET_LINES
        groups = partition(paths, max(1, min(len(paths), count)))
        for index, group in enumerate(groups):
            source = Path(tmp) / f"group_{index}.mojo"
            print(source.stem, *(p.name for p in group), flush=True)
            source.write_text(program(group, is_verb, exact=exact, reference=reference))
            command = ["mojo", "run", "-I", "src"]
            if exact or reference:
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
