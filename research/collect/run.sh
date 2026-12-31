#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "${1:?pass a Mojj checkout}" && pwd)
shift
cd "$(dirname "$0")"
rev=b10ad79758a3a8ef7c6ed7e4b42bfe2f834b1b93
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
envroot="$repo/.pixi/envs/default"
export PATH="$envroot/bin:$PATH" MODULAR_HOME="$envroot/share/max"
git -C "$repo" archive "$rev" src | tar -xf - -C "$work"
git -C "$work" apply "$PWD/collect.patch"
source=trial.mojo
if (( $# )); then
    source="$work/example.mojo"
    python3 - "$work" "$@" <<'PY'
from pathlib import Path
import json
import sys

root = Path(sys.argv[1])
sentences = sys.argv[2:]
if sentences[0] == "--ordinary":
    sentences.pop(0)
    dispatch = root / "src/mojj/strings.mojo"
    text = dispatch.read_text()
    for checked, ordinary in [("_CollectJoin[False]", "Laminate"),
                              ("_CollectJoin[True]", "RavelAppend")]:
        assert text.count(checked) == 1
        text = text.replace(checked, ordinary)
    dispatch.write_text(text)
if not sentences:
    sys.exit("pass at least one noun sentence after --ordinary")
with (root / "example.mojo").open("w") as file:
    print("from mojj._session import Session, evaluate, display", file=file)
    print("def main() raises:\n    var env = Session()", file=file)
    for line in sentences:
        if not line.isascii() or not line.isprintable() or not line.strip():
            sys.exit("expected a nonempty, printable ASCII sentence")
        print(f"    display(evaluate[{json.dumps(line)}](env))", file=file)
PY
fi
if ! "$envroot/bin/mojo" build -O 1 -I "$work/src" "$source" -o "$work/trial" > "$work/build.log" 2>&1; then
    cat "$work/build.log" >&2
    exit 1
fi
"$work/trial"
