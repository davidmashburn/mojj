"""Compare alternative spellings of the pinned example matrices."""
import argparse
import io
import json
from pathlib import Path
import re
import subprocess
import sys
import tarfile
import tempfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from demand import REV, SITE

# Token shape only. The native scanner still owns ranges and conversion.
NUMBER = re.compile(r"_?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][_+-]?\d+)?|__?", re.ASCII)


def lower(text):
    if not text.startswith(";[") or not text.endswith("]") or not text.isascii():
        raise ValueError("expected one introduced matrix")
    if "\n" in text or "\r" in text:
        raise ValueError("expected one line")
    rows = [row.split() for row in text[2:-1].split(";")]
    columns = len(rows[0])
    for i, row in enumerate(rows, 1):
        if not row or len(row) != columns:
            raise ValueError(f"row {i} has width {len(row)}, expected {columns or 'nonzero'}")
        if not all(NUMBER.fullmatch(token) for token in row):
            raise ValueError(f"non-numeric token in row {i}")
    return f"{len(rows)} {columns} reshape " + " ".join(" ".join(row) for row in rows)


def examples(git):
    data = git("archive", REV, "examples/*.mojj")
    with tarfile.open(fileobj=io.BytesIO(data)) as archive:
        for entry in archive:
            if not entry.isfile():
                continue
            for i, line in enumerate(archive.extractfile(entry).read().decode().splitlines(), 1):
                for m in SITE.finditer(line):
                    height, width = map(int, m[1].split())
                    data = m[2].split()
                    assert len(data) == height * width > 0
                    rows = [data[j:j + width] for j in range(0, len(data), width)]
                    strands = ";[" + "; ".join(" ".join(row) for row in rows) + "]"
                    # Only for these ten examples. Underscore signs become minus for JSON.
                    nested = ";[" + ",".join(
                        "[" + ",".join(row).replace("_", "-") + "]" for row in rows
                    ) + "]"
                    assert len(json.loads(nested[1:])) == height
                    assert lower(strands).split() == m[0].split()
                    yield f"{entry.name}:{i}", m[0], strands, nested


def native(git, root, phrases):
    source = '''from mojj._session import Session, evaluate, display
from mojj._syntax import parse


def read[source: StringLiteral]() raises:
    comptime ast = parse(String(source), True)
    var label = String(source) + " => "
    comptime if ast.error != "":
        print(label + ast.error)
    else:
        var env = Session()
        display(evaluate[source, False](env), label)


def main() raises:
'''
    for phrase in dict.fromkeys(phrases):
        source += f'    read[{json.dumps(phrase)}]()\n'
    with tempfile.TemporaryDirectory(dir=HERE) as tmp:
        subprocess.run(["tar", "-xf", "-"], cwd=tmp, check=True, input=git("archive", REV, "src"))
        path = Path(tmp) / "rows.mojo"
        path.write_text(source)
        return subprocess.check_output(
            ["pixi", "run", "--frozen", "--no-install", "mojo", "run", "-I",
             str(Path(tmp) / "src"), str(path)], cwd=root, text=True
        )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path)
    parser.add_argument("--native", action="store_true")
    args = parser.parse_args()

    def git(*params):
        return subprocess.check_output(["git", *params], cwd=args.mojj)

    candidates = list(examples(git))
    assert len(candidates) == 10
    print("Characters: original, normalized $, tight $, strands, tight strands, compact JSON")
    lengths = []
    phrases = []
    silent = []
    boundaries = 0
    for path, original, strands, nested in candidates:
        dollars = lower(strands).replace("reshape", "$")
        tight = dollars.replace(" $ ", "$")
        short = strands.replace("; ", ";")
        assert lower(short) == lower(strands)
        lengths.append(tuple(map(len, (original, dollars, tight, strands, short, nested))))
        print(path, lengths[-1], strands, nested)
        phrases.extend((lower(strands), tight))
        for split in re.finditer(r"; ", strands):
            boundaries += 1
            edited = strands[:split.start()] + strands[split.start()+1:]
            try:
                silent.append((path, lower(edited)))
            except ValueError:
                pass
        for comma in re.finditer(r"\],\[", nested):
            try:
                json.loads(nested[1:comma.start()+1] + nested[comma.end()-1:])
            except json.JSONDecodeError:
                continue
            raise AssertionError("accepted adjacent rows")
    print("Deleted one row separator", boundaries, "trials, still accepted", silent)
    print("Totals", *map(sum, zip(*lengths)))
    for bad in (";[]", ";[1 2;]", ";[1 2; 3]", ";[1; ; 3]", ";[1,2]", ";[[1],[2]]",
                ";[1 -2]", ";[1 foo]", ";[1 2;\n3 4]", ";[7] 9", "[1 2]"):
        try:
            lower(bad)
        except ValueError as error:
            print(repr(bad), error)
        else:
            raise AssertionError(bad)
    for text in (";[7]", ";[1; 2]", ";[1 2 3 4]", ";[1 23 4]", ";[.5 1e_2; _0.0 1.]",
                 ";[1e309 2]"):
        print(text, "=>", lower(text))
        phrases.append(lower(text))
    if args.native:
        phrases.extend([";[1 2; 3 4]", "[1 2; 3 4]", "[1 2] 9",
                        "2 2 reshape 1 2 3", "2 2 reshape 1 2 3 4 5"])
        observed = native(git, args.mojj, phrases)
        print(observed, end="")
        if observed != (HERE / "native.txt").read_text():
            raise ValueError("native output changed")


if __name__ == "__main__":
    main()
