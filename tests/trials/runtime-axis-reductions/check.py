"""Compare the library and two candidate policies in a temporary checkout."""
import argparse
from enum import Enum
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]


class Policy(Enum):
    BASELINE = "baseline"
    PERMISSIVE = "permissive"
    STRICT = "strict"


def native(work, policy, flags=()):
    result = subprocess.run(["mojo", "run", "-I", "src", *flags, "trial.mojo", policy.value],
                            cwd=work, check=True, stdout=subprocess.PIPE, text=True)
    rows = [line.split() for line in result.stdout.splitlines() if line.startswith("numpy.")]
    assert len(rows) == len({row[0] for row in rows}) == 18, rows
    if policy is Policy.BASELINE:
        assert all(row[1:] == [policy.value] for row in rows)
        print("18 baseline rejections", flush=True)
        return
    print(policy.value, flags, sum(int(row[1]) for row in rows), "values,",
          sum(int(row[2]) for row in rows), "errors", flush=True)
    return rows


def cli(work, policy, words):
    # Use the same pinned Mojo binary as the native checks without installing
    # another Pixi environment inside the disposable copy.
    mojo = shutil.which("mojo")
    assert mojo
    launcher = work / "pixi"
    launcher.write_text(
        "#!" + sys.executable + "\nimport os,sys\n"
        "assert sys.argv[1:] == ['run', 'mojo', 'repl']\n"
        f"os.execv({mojo!r}, [{mojo!r}, 'repl'])\n"
    )
    launcher.chmod(0o755)
    source = [
        "readings is 2 3 reshape 1.0 2.0 3.0 10.0 14.0 18.0",
        "selected is numpy.sum 1",
    ]
    for word in words:
        source.append(f"(selected {word} readings) match ({word} axis 1 readings)")
    source.extend([
        "selected is tally (0 take readings)",
        "(selected numpy.mean readings) match (numpy.mean axis 0 readings)",
        "selected is _1",
        "(selected numpy.mean readings) match (numpy.mean axis _1 readings)",
        "(0 numpy.mean readings) match (numpy.mean axis 0 readings)",
        "(1 numpy.mean readings) match (numpy.mean axis 1 readings)",
        "selected is numpy.isfinite 2.0",
        "(selected numpy.mean readings) match (numpy.mean axis 1 readings)",
        "0.0 numpy.mean readings",
        "_1 numpy.mean axis _1 readings",
    ])
    script = work / "axes.mojj"
    script.write_text("\n".join(source) + "\n")
    env = dict(os.environ, PATH=str(work) + os.pathsep + os.environ["PATH"])
    with subprocess.Popen([sys.executable, work / "bin/mojj", "run", script], cwd=work,
                          text=True, env=env, start_new_session=True,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE) as proc:
        try:
            output, diagnostics = proc.communicate(timeout=900)
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid, signal.SIGKILL)
            proc.communicate()
            raise
    values, errors = output.splitlines(), diagnostics.splitlines()
    strict = policy is Policy.STRICT
    axis_error = "expected an Int scalar axis" if strict else "expected an Int or Bool scalar axis"
    expected = [axis_error] * (4 if strict else 1) + ["requires one argument"]
    assert proc.returncode == 1 and len(errors) == len(expected), (values, errors)
    assert all(fragment in error for fragment, error in zip(expected, errors)), errors
    assert len(values) == len(words) + (2 if strict else 5), values
    assert all(v.strip() in {"1", "True"} for v in values), values
    print(policy.value, "CLI:", len(values), "matches,", len(errors), "diagnostics", flush=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--cli", action="store_true", help="also replay both policies in the CLI")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        shutil.copytree(ROOT / "src", work / "src")
        shutil.copyfile(HERE / "trial.mojo", work / "trial.mojo")
        if args.cli:
            shutil.copytree(ROOT / "bin", work / "bin", ignore=shutil.ignore_patterns("__pycache__"))
        native(work, Policy.BASELINE)
        expected = None
        for policy, patch in ((Policy.PERMISSIVE, "runtime.patch"), (Policy.STRICT, "strict.patch")):
            subprocess.run(["patch", "--batch", "--fuzz=0", "-p1", "-i", HERE / patch],
                           cwd=work, check=True)
            for flags in ([], ["--fp-mode", "contract=off"]):
                rows = native(work, policy, flags)
                if expected is None:
                    expected = rows
                assert rows == expected, (rows, expected)
            if args.cli:
                cli(work, policy, [row[0] for row in expected])


if __name__ == "__main__":
    main()
