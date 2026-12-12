"""Public native scalar rule checks, including rejected unpaired operations."""

import argparse
import shutil
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mojj-root", type=Path, default=ROOT / "src")
    args = parser.parse_args()
    mojo = shutil.which("mojo")
    if not mojo:
        raise SystemExit("Run in the pinned Pixi environment (mojo must be on PATH)")
    include = args.mojj_root.resolve()

    def run(name, command, diagnostic=None):
        completed = subprocess.run(
            command, cwd=ROOT, text=True, stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT, timeout=180,
        )
        output = completed.stdout
        passed = (
            completed.returncode != 0 and diagnostic in output
            if diagnostic else
            completed.returncode == 0 and "PASS wrapped-scalar-derivative" in output
        )
        if not passed:
            raise SystemExit(f"{name}: FAIL\n{output[-5000:]}")
        print(f"{name}: PASS")
        if diagnostic is None:
            print(output, end="")

    run(
        "functional",
        [mojo, "run", "--fp-mode", "contract=off", "-I", str(include),
         str(ROOT / "tests/trials/wrapped-scalar-derivative/trial.mojo")],
    )
    cases = [
        ("unpaired-outer", "jj.Chain[jj.Log1p, jj.Rule[jj.Square, jj.Scale[2]]]",
         "'Chain' parameter 'Outer'"),
        ("unpaired-inner", "jj.Chain[jj.Rule[jj.Log1p, jj.Identity], jj.Square]",
         "'Chain' parameter 'Inner'"),
        ("invalid-value", "jj.Rule[Float64, jj.Identity]", "'Rule' parameter 'Op'"),
        ("invalid-slope", "jj.Rule[jj.Log1p, Float64]", "'Rule' parameter 'SlopeOp'"),
    ]
    with tempfile.TemporaryDirectory(prefix="mojj-scalar-rules-") as scratch:
        scratch = Path(scratch)
        for name, expression, diagnostic in cases:
            path = scratch / (name + ".mojo")
            path.write_text(
                "import mojj as jj\n\ndef main():\n"
                f"    comptime Invalid = {expression}\n"
                "    print(Invalid.Slope.apply(1.0))\n"
            )
            run(
                name, [mojo, "build", "-I", str(include), str(path),
                       "-o", str(scratch / name)], diagnostic=diagnostic,
            )


if __name__ == "__main__":
    main()
