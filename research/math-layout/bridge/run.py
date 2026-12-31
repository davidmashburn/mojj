"""Build the pinned archives in scratch and draw a phrase and its selected member."""
import argparse
from contextlib import chdir
from pathlib import Path
import os
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent.parent / "try-math"))
from run import exact

MOJJ = "a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e"
MOXI = "f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f"


def build(mojj, moxi):
    for repo, rev, paths in [
        (mojj, MOJJ, ["src/mojj"]),
        (moxi, MOXI, ["src", "native", "assets/math"]),
    ]:
        data = subprocess.check_output(["git", "archive", rev, *paths], cwd=repo)
        subprocess.run(["tar", "-xf", "-"], input=data, check=True)
    shutil.copy(HERE.parent.parent / "native-families/deferred.mojo", ".")
    shutil.copy(HERE.parent.parent / "family-demo/demo.mojo", ".")
    subprocess.run(["git", "apply", "--unidiff-zero", HERE / "terms.patch"], check=True)
    shutil.copy(HERE / "bridge.mojo", ".")
    env = moxi / ".pixi/envs/default"
    os.environ["PATH"] = f"{env}/bin:" + os.environ["PATH"]
    os.environ["MODULAR_HOME"] = str(env / "share/max")
    hb = Path(os.environ.get("MOXI_HARFBUZZ_PREFIX", "/opt/homebrew/opt/harfbuzz"))
    clang = ["clang", "-O2", "-fobjc-arc", "-fmodules", "-c"]
    subprocess.run([*clang, "native/macos_window.m", "-o", "window.o"], check=True)
    subprocess.run([*clang, "-I.", "-I", hb / "include/harfbuzz", HERE.parent / "sheet/sheet.m",
                    "-o", "sheet.o"], check=True)
    link = ["window.o", "sheet.o", hb / "lib/libharfbuzz.dylib", "-framework", "Cocoa",
            "-framework", "CoreText"]
    subprocess.run([env / "bin/mojo", "build", "-O", "1", "-I", "src", "bridge.mojo",
                    *(v for flag in link for v in ("-Xlinker", flag)), "-o", "bridge"], check=True)


def render(phrase, through):
    values = [part for value in through.split() for part in exact(value)]
    depth = len(values) // 2 - 1
    if not 1 <= depth <= 3:
        raise ValueError("supply a point, value and up to two derivatives")
    return subprocess.check_output(["./bridge", phrase, str(depth), *values], text=True).splitlines()


def check():
    # Hand-entered notation is only an oracle. The renderer never reads it.
    lead = "row(frac(scripts(x, ?, 5, ?, ?), 60), +, frac(scripts(x, ?, 3, ?, ?), 2), +, "
    cases = [
        ("identity", "0 0", "row(frac(scripts(x, ?, 2, ?, ?), 2), +, C)",
         "frac(scripts(x, ?, 2, ?, ?), 2)"),
        ("identity", "6 42 19",
         "row(frac(scripts(x, ?, 3, ?, ?), 6), +, scripts(C, 1, ?, ?, ?), x, +, scripts(C, 2, ?, ?, ?))",
         "row(frac(scripts(x, ?, 3, ?, ?), 6), +, x)"),
        ("0", "0 0", "C", "0"),
        ("minus", "0 -1/2", "row(−, frac(scripts(x, ?, 2, ?, ?), 2), +, C)",
         "row(−, frac(scripts(x, ?, 2, ?, ?), 2), −, frac(1, 2))"),
        ("3 plus square", "-1 209/60 -41/12 -1/3",
         lead + "frac(row(scripts(C, 1, ?, ?, ?), scripts(x, ?, 2, ?, ?)), 2), +, "
                "scripts(C, 2, ?, ?, ?), x, +, scripts(C, 3, ?, ?, ?))",
         lead + "frac(row(3, scripts(x, ?, 2, ?, ?)), 2), −, 2, x, +, frac(1, 2))"),
    ]
    for phrase, through, free, chosen in cases:
        _, family, _, member = render(phrase, through)
        if (free, chosen) != (family, member):
            raise AssertionError((phrase, family, member))
    print(f"Checked {len(cases)} family/member pairs")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path)
    parser.add_argument("moxi", type=Path)
    parser.add_argument("png", type=Path)
    parser.add_argument("phrase", nargs="?", default="3 plus square")
    parser.add_argument("--through", default="-1 209/60 -41/12 -1/3")
    args = parser.parse_args()
    mojj, moxi, out = (p.resolve() for p in (args.mojj, args.moxi, args.png))
    with tempfile.TemporaryDirectory() as work, chdir(work):
        build(mojj, moxi)
        check()
        print(*render(args.phrase, args.through), sep="\n")
        shutil.copyfile("sheet.png", out)


if __name__ == "__main__":
    main()
