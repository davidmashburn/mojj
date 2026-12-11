"""Native supplied-rule checks, including independent compile-fail specializations."""

import argparse
import json
import shutil
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DEFAULT_SOURCE = "numpy_sum scipy_special_logsumexp axis 1 x"


def fixture(source, *, supplied=True, bad_signature=False):
    rule = "bad_signature" if bad_signature else "backward"
    arguments = json.dumps(source)
    if supplied:
        arguments += f", logsumexp_axis1_backward={rule}"
    return f'''import mojj as jj

def backward(x: jj.Noun, seed: jj.Noun) raises -> jj.Noun:
    return jj.Expr["times"].dyad(jj.scipy_special_softmax(x, 1), seed)

def bad_signature(x: jj.Noun, seed: jj.Noun) raises -> Float64:
    return 0.0

def main() raises:
    var env = jj.Bindings()
    env.assign("x", jj.Expr["2 3 reshape 1.0 2 3 4 5 6"].value())
    # A valid supplied specialization in this same module must not enable others.
    _ = jj.ArrayGrad[{json.dumps(DEFAULT_SOURCE)}, logsumexp_axis1_backward=backward].gradient(env)
    _ = jj.ArrayGrad[{arguments}].gradient(env)
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mojj-root", type=Path, default=ROOT / "src")
    parser.add_argument("--evidence-dir", type=Path)
    args = parser.parse_args()
    mojo = shutil.which("mojo")
    if not mojo:
        raise SystemExit("Run in the pinned Pixi environment (mojo must be on PATH)")
    include = args.mojj_root.resolve()
    if args.evidence_dir:
        args.evidence_dir.mkdir(parents=True, exist_ok=True)

    def run(name, command, diagnostic=None, marker=None):
        completed = subprocess.run(
            command, cwd=ROOT, text=True, stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT, timeout=180,
        )
        output = completed.stdout
        if args.evidence_dir:
            (args.evidence_dir / (name + ".log")).write_text(output)
        passed = (
            completed.returncode != 0 and diagnostic in output
            if diagnostic else
            completed.returncode == 0 and (marker is None or marker in output)
        )
        if not passed:
            raise SystemExit(f"{name}: FAIL\n{output[-5000:]}")
        print(f"{name}: PASS")

    run(
        "functional",
        [mojo, "run", "--fp-mode", "contract=off", "-I", str(include),
         str(ROOT / "tests/test_array_grad_rule.mojo")],
        marker="supplied array backward rule: PASS",
    )
    cases = [
        ("unsupplied", DEFAULT_SOURCE, False),
        ("other-axis", "numpy_sum scipy_special_logsumexp axis 0 x", True),
        ("implicit-axis", "scipy_special_logsumexp x", True),
        ("negative-axis", "numpy_sum scipy_special_logsumexp axis _1 x", True),
        ("other-operation", "numpy_sum scipy_special_softmax axis 1 x", True),
        ("retained-default", "numpy_sum numpy_sin x", False),
    ]
    # Compiler artifacts and generated fixtures are disposable and isolated.
    with tempfile.TemporaryDirectory(prefix="mojj-array-grad-rule-") as scratch:
        scratch = Path(scratch)
        for name, source, supplied in cases:
            path = scratch / (name + ".mojo")
            path.write_text(fixture(source, supplied=supplied))
            run(
                name, [mojo, "build", "-I", str(include), str(path),
                       "-o", str(scratch / name)],
                diagnostic="no array gradient rule for monad at byte",
            )
        path = scratch / "signature.mojo"
        path.write_text(fixture(DEFAULT_SOURCE, bad_signature=True))
        run(
            "signature", [mojo, "build", "-I", str(include), str(path),
                          "-o", str(scratch / "signature")],
            diagnostic="'ArrayGrad' parameter 'logsumexp_axis1_backward' has",
        )


if __name__ == "__main__":
    main()
