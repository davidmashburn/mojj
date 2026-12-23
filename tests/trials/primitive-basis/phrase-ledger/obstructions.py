"""Run the fixed inline obstruction checks in smaller compiler invocations."""
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

from inline_basis import HERE, ROOT, arms

LIMIT = 48


def split(source, menu):
    """Keep every census call once and run the trailing controls in the last part."""
    rows = [f'    {valence.name.lower()}["{word}"](matrix)\n' for valence, word in menu]
    prefix, body, suffix = source.partition("".join(rows))
    if not body or not suffix:
        raise ValueError("expected one contiguous census followed by controls")
    for start in range(0, len(rows), LIMIT):
        stop = min(start + LIMIT, len(rows))
        yield prefix + "".join(rows[start:stop]) + (suffix if stop == len(rows) else "")


def main():
    source = (HERE.parent / "primitive-obstructions.mojo").read_text()
    menu, _ = arms()
    parts = list(split(source, menu))
    with TemporaryDirectory() as tmp:
        for mode, flags in (("default", []), ("off", ["--fp-mode", "contract=off"])):
            for index, part in enumerate(parts, 1):
                path = Path(tmp) / f"part{index}.mojo"
                path.write_text(part)
                subprocess.run(["mojo", "run", *flags, "-I", "src", "-I", HERE.parent, path],
                               cwd=ROOT, check=True)
            print(f"{mode}: {len(menu)} arms in {len(parts)} parts passed", flush=True)


if __name__ == "__main__":
    main()
