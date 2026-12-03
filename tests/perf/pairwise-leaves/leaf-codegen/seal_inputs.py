#!/usr/bin/env python3
"""Seal INPUTS.json for the flat scratch layout used on native Linux build/check."""
import argparse
import shutil
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parents[3]
PAIR = ROOT.parent
PROV = json.loads((ROOT / "PROVENANCE.json").read_text())
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()

HARNESS = sorted(
    p
    for p in ROOT.iterdir()
    if p.is_file() and p.suffix in (".py", ".mojo", ".c", ".md", ".json") and p.name != "INPUTS.json"
)
EXPERIMENT = [
    PAIR / name
    for name in (
        "README.md",
        "candidates.mojo",
        "counted_candidates.mojo",
        "counter.c",
        "counts.mojo",
        "historical-probe.mojo",
        "matrix.mojo",
        "minimal.mojo",
        "native_trial.py",
        "summarize.py",
    )
]
SRC = sorted((REPO / "src").rglob("*.mojo"))

manifest = {p.name: sha(p) for p in HARNESS}
for p in EXPERIMENT:
    manifest[p.name] = sha(p)
for p in SRC:
    manifest[str(p.relative_to(REPO))] = sha(p)

for name, expected in PROV["source_sha256"].items():
    if name not in manifest:
        raise SystemExit(f"missing provenance file: {name}")
    if manifest[name] != expected:
        raise SystemExit(f"hash drift {name}: {manifest[name]} != {expected}")

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--seal", action="store_true", help="regenerate the checked-in manifest")
parser.add_argument("--stage", type=Path, help="copy verified files to a new scratch tree")
args = parser.parse_args()
seal = ROOT / "INPUTS.json"
if args.seal:
    seal.write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
if manifest != json.loads(seal.read_text()):
    raise SystemExit("inputs differ from the sealed manifest")
if args.stage:
    args.stage.mkdir(parents=True, exist_ok=False)
    for source in [*HARNESS, *EXPERIMENT, *SRC, seal]:
        name = source.relative_to(REPO) if source in SRC else Path(source.name)
        dest = args.stage / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, dest)
print("Verified", len(manifest), "input files")
