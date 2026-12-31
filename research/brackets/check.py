"""Probe pinned native syntax and scan tracked .mojj bytes at the same revision."""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
REV = "a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e"


LITERALS = (";[]", ";[7]", ";[1, 2, 3]", ";[[1,2],[3,4]]", ";[[-3],[4]]", ";[[],[]]")


def lower(text):
    """Restricted experiment on complete, small JSON integer arrays."""
    if not text.startswith(";[") or len(text) > 100:
        raise ValueError("expected a short, introduced array")
    body = json.loads(text[1:])
    if all(type(x) is int for x in body):
        shape, items = [len(body)], body
    elif all(type(row) is list and len(row) == len(body[0]) for row in body):
        shape, items = [len(body), len(body[0])], sum(body, [])
    else:
        raise ValueError("expected a rectangular vector or matrix")
    if any(type(x) is not int or abs(x) > 999 for x in items):
        raise ValueError("expected small integers")
    values = " ".join(str(x).replace("-", "_") for x in items)
    return " ".join(map(str, shape)) + " reshape " + (values or "(iota 0)")


def scan(root, paths):
    files = [(root / p.decode()).read_bytes() for p in paths]
    lines = [line for data in files for line in data.splitlines()]
    summary = [f"{len(files)} tracked .mojj files, {len(lines)} physical lines"]
    for token in (b"[", b"]", b";[", b","):
        hits = [line for line in lines if token in line]
        count = sum(token in data for data in files)
        non_hash = sum(not line.lstrip().startswith(b"#") for line in hits)
        summary.append(f"{token.decode()} {count} files, {len(hits)} lines, "
                       f"{non_hash} lines without leading #")
    return "\n".join(summary) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path)
    args = parser.parse_args()
    mojj = args.mojj.resolve()

    def git(*args):
        return subprocess.check_output(["git", *args], cwd=mojj)

    with tempfile.TemporaryDirectory(dir=HERE) as tmp:
        paths = [p for p in git("ls-tree", "-r", "--name-only", "-z", REV).split(b"\0")
                 if p.endswith(b".mojj")]
        archive = git("archive", REV, "src", *paths)
        subprocess.run(["tar", "-xf", "-"], cwd=tmp, input=archive, check=True)
        trial = Path(tmp) / "reading.mojo"
        summary = scan(Path(tmp), paths)
        for invalid in ("[1,2]", ";[1,[2]]", ";[[1],[2,3]]", ";[true]", ";[1.5]",
                        ";[square, double]", ";[1,2] 9"):
            try:
                lower(invalid)
            except ValueError:
                continue
            raise ValueError(f"unexpectedly accepted {invalid}")
        native = (HERE / trial.name).read_text()
        for text in LITERALS:
            native += f'    read[{json.dumps(lower(text))}]()\n'
        trial.write_text(native)
        mojo = ["pixi", "run", "--frozen", "--no-install", "mojo"]
        result = subprocess.check_output(
            [*mojo, "run", "-I", str(Path(tmp) / "src"), str(trial)],
            cwd=mojj, text=True,
        )
        output = summary + result
        print(output, end="")
        if output != (HERE / "readings.txt").read_text():
            raise ValueError("native output or corpus counts differ from readings.txt")


if __name__ == "__main__":
    main()
