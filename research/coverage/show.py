"""Show named calls for closed one-line Mojj verbs. X is the entire input."""
import argparse
import importlib.util
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile

import trial

# Only these reviewed prefixes contain nothing but verb and modifier definitions.
EXAMPLES = {
    "adam": ("algorithms/adam", "w is "),
    "neighbor-measures": ("algorithms/neighbor-measures", "samples is "),
    "layers": ("algorithms/xor/layers", None),
    "measures": ("declarative/measures", None),
}


def prepare(work, mojj):
    spec = importlib.util.spec_from_file_location("notation_probe", trial.NOTATION / "trial.py")
    probe = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = probe
    spec.loader.exec_module(probe)
    probe.MOJJ = trial.REV
    # Keep the coverage probe's token links, but handle open or invalid input.
    wire = trial.CLASSIFY.split('        if args[i].startswith("class:")')[0]
    start = wire.index("            assert_equal")
    end = wire.index('            print("root"')
    wire = wire[:start] + '''            if ast.error != "":
                print("error", ast.error)
                continue
            if ast.part != Part.VERB or ast.nodes[ast.root].bad_monad:
                print("error expected a verb callable with one argument")
                continue
''' + wire[end:]
    (work / "show.mojo").write_text("""from std.sys import argv
from mojj._syntax import Part, parse

def main() raises:
    var args = argv()
    for i in range(1, len(args)):
""" + wire)
    kinds = probe.prepare(work, mojj, None, "show.mojo")
    return probe, kinds


def definitions(work, mojj, example):
    def archived(path):
        return subprocess.check_output(["git", "show", f"{trial.REV}:{path}"], cwd=mojj, text=True)

    script = work / "mojj_prompt.py"
    script.write_text(archived("bin/mojj_prompt.py"))
    prompt = runpy.run_path(str(script))
    path, stop = EXAMPLES[example]
    verbs, modifiers, entries = {}, {}, {}
    for line in archived(f"examples/{path}.mojj").splitlines():
        if stop and line.startswith(stop):
            break
        if not line:
            continue
        if match := trial.MODIFIER.fullmatch(line):
            modifiers[match[1]] = line
            continue
        name, rhs = trial.ASSIGN.fullmatch(line).groups()
        verbs[name] = prompt["expand_verbs"](rhs, verbs)
        entries[name] = line, prompt["with_modifiers"](verbs[name], modifiers)
    return entries


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path)
    parser.add_argument("--example", choices=EXAMPLES, help="select definitions by name, or show all")
    parser.add_argument("--expanded", action="store_true", help="also print the resolved example source")
    parser.add_argument("phrases", nargs="*", help="quoted verb phrases or example names")
    args = parser.parse_intermixed_args()
    if args.expanded and not args.example:
        parser.error("--expanded needs --example")
    if not args.phrases and not args.example:
        parser.error("give a quoted verb or choose --example")
    mojj = args.mojj.resolve()
    failed = False
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        entries = definitions(work, mojj, args.example) if args.example else {}
        probe, kinds = prepare(work, mojj)
        for key in args.phrases or entries:
            if not key.isascii() or not key.isprintable() or not key.strip() or len(key) > 512:
                print("Skipped input. Use one printable ASCII line of 1 to 512 bytes.")
                failed = True
                continue
            if args.example and key not in entries:
                print(f"Unknown definition {key!r}. Choose from", ", ".join(entries))
                failed = True
                continue
            title, body = entries.get(key, (key, key))
            print(title)
            if args.expanded:
                print("  resolved", body.replace("\n", "\n           "))
            tree, = probe.read(work / "probe", kinds, ["wire:" + body])
            label, diagram = ("error", tree.error) if tree.error else trial.named(tree, insert=True)
            if label == "declined" and diagram == "limit":
                print("  Diagram exceeds the display budget.")
            elif label == "declined":
                print(f"  Cannot draw this phrase. Stopped at {diagram}.")
            else:
                print(" ", label, diagram)
            failed |= label in {"error", "declined"}
    return int(failed)


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable Python assertions")
    raise SystemExit(main())
