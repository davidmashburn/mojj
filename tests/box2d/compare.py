"""Opt-in comparison. Run from a Mojj checkout with Python 3.10+."""

import hashlib
import math
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
VERSION = "3.2.0"
URL = f"https://codeload.github.com/erincatto/box2d/tar.gz/refs/tags/v{VERSION}"
SHA256 = "ffec747b27a2267016f8d0240d658c82d187fb2271fa0f69fcbe53fbc067180d"
FIELDS = ("depth", "speed", "spin", "end_y", "begins", "ends")
FIXTURE = dict(boxes=10, ratio=0, substeps=4, sweeps=2, warm=1)


def run(*args):
    result = subprocess.run(args, cwd=ROOT, text=True, capture_output=True)
    if result.returncode:
        raise RuntimeError(f"{args[0]} failed\n{result.stdout[-1500:]}\n{result.stderr[-1500:]}")
    return result.stdout.splitlines()


def reference(tmp):
    archive = tmp / "box2d.tgz"
    build = tmp / "build"
    run("curl", "-qfsSL", "--proto", "=https", "--max-filesize", "8000000",
        "--max-time", "45", "-o", archive, URL)
    if hashlib.sha256(archive.read_bytes()).hexdigest() != SHA256:
        raise ValueError("Box2D archive digest changed")
    run("tar", "-xzf", archive, "-C", tmp)
    run("cmake", "-S", HERE, "-B", build, f"-DBOX2D_SOURCE={tmp}/box2d-{VERSION}",
        "-DCMAKE_BUILD_TYPE=Release", "-DBUILD_SHARED_LIBS=OFF")
    run("cmake", "--build", build, "--config", "Release", "--parallel", "2")
    executable = build / "reference"
    lines = run(executable)
    if run(executable) != lines:
        raise ValueError("Box2D printed metrics changed on replay")
    return lines


def mojj(example):
    return run("pixi", "run", "mojo", "run", "--fp-mode", "contract=off",
               "-I", "src", f"examples/{example}.mojo")


def workload(lines):
    header, *rows = lines
    columns = header.split()
    matches = []
    for row in rows:
        data = dict(zip(columns, row.split(), strict=True))
        if all(int(data[key]) == value for key, value in FIXTURE.items()):
            matches.append([data[key] for key in FIELDS])
    result, = matches
    return result


def report(engine, lines, stack):
    hits = [line.split() for line in lines if line.startswith("approach ")]
    for u, hit in zip(range(1, 4), hits, strict=True):
        label, speed, rebound, v, impulse, j = hit
        if (label, speed, rebound, impulse) != ("approach", str(u), "rebound", "impulse"):
            raise ValueError(f"unexpected impact row {hit}")
        if not math.isclose(float(v), u / 2, abs_tol=1e-6) or not math.isclose(
            float(j), 0.75 * u, abs_tol=1e-6
        ):
            raise ValueError(f"{engine} impact mismatch {hit}")
        print(engine, *hit)
    for key, value in zip(FIELDS, stack, strict=True):
        if not math.isfinite(float(value)) or (key != "end_y" and float(value) < 0):
            raise ValueError(f"invalid {engine} {key} {value}")
    print(engine, "stack", *stack)


if __name__ == "__main__":
    with TemporaryDirectory(prefix="mojj-box2d-") as scratch:
        box2d = reference(Path(scratch))
    stack_row, = [line.split()[1:] for line in box2d if line.startswith("stack ")]
    print("engine stack", *FIELDS)
    report(f"Box2D-{VERSION}", box2d, stack_row)
    report("Mojj", mojj("impacts"), workload(mojj("dynamics/workloads")))
