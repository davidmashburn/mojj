"""Test a trial-only mean dyad against the retained runtime-axis caller.

No installs or live source edits. Temporary src/bin copies run the prototype;
the production tree must stay byte-for-byte unchanged. Requires Mojo 1.1.0.
"""
from __future__ import annotations

import argparse
import ast
from datetime import datetime, timezone
from enum import Enum
import hashlib
import json
import math
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
RETAINED = HERE.parent / "dynamic-axis-centering"
sys.path.insert(0, str(RETAINED))
import check as oracle


class Probe(str, Enum):
    TYPED_MEAN = "typed-mean"
    DIRECT_MEAN = "direct-mean"
    TYPED_CENTER = "typed-center"
    DIRECT_CENTER = "direct-center"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def source_hashes():
    return {str(p.relative_to(ROOT)): digest(p)
            for directory in (ROOT / "src", ROOT / "bin")
            for p in sorted(directory.rglob("*"))
            if p.is_file() and "__pycache__" not in p.parts}


def definitions():
    expanded, sizes = {}, {}
    for line in (HERE / "phrases.mojj").read_text().splitlines():
        name, rhs = line.split(" is ")
        expanded[name] = oracle.expand_verbs(rhs, expanded)
        sizes[name] = {"rhs_bytes": len(rhs), "expanded_bytes": len(expanded[name])}
        assert len(expanded[name]) <= 512
    return expanded, sizes


def records(output):
    found = {}
    for line in output.splitlines():
        if line.startswith("RESULT|"):
            _, name, wire_path, shape, bits = line.split("|")
            path = Probe(wire_path)
            assert (name, path) not in found
            found[name, path] = (tuple(ast.literal_eval(shape)), ast.literal_eval(bits))
    return found


def check_records(cases, output):
    found = records(output)
    expected = set()
    outcomes = []
    for case in cases:
        for axis in case.axes:
            name = f"{case.name}/{axis}"
            for path in Probe:
                expected.add((name, path))
            m, c = found[name, Probe.DIRECT_MEAN], found[name, Probe.DIRECT_CENTER]
            assert oracle.same(m, found[name, Probe.TYPED_MEAN]), name
            assert oracle.same(c, found[name, Probe.TYPED_CENTER]), name
            numerical = oracle.verify(case, axis, m, c)
            for paired in case.axes:
                if paired != axis and paired % len(case.shape) == axis % len(case.shape):
                    assert oracle.same(m, found[f"{case.name}/{paired}", Probe.DIRECT_MEAN])
                    assert oracle.same(c, found[f"{case.name}/{paired}", Probe.DIRECT_CENTER])
            outcomes.append({"name": name, "mean_shape": m[0], "center_shape": c[0],
                             "bitwise_equal_to_direct": True, "independent_oracle": numerical})
    assert set(found) == expected, "missing or unexpected output"
    assert "BOUNDARIES|PASS" in output
    assert "CANCELLATION|direct preserved; transposed control differs" in output
    description, = [s.removeprefix("DESCRIPTION|") for s in output.splitlines()
                    if s.startswith("DESCRIPTION|")]
    assert "numpy.mean" in description and "reshape" in description
    assert "numpy.subtract" in description and "transpose" not in description
    # Check the checker: even a one-bit regression or a retained-shape mistake
    # must fail. These are exact comparisons, not all-close value checks.
    case = next(c for c in cases if c.name == "rectangle")
    m, c = found["rectangle/1", Probe.DIRECT_MEAN], found["rectangle/1", Probe.DIRECT_CENTER]
    for bad_m, bad_c in [((m[0], [m[1][0] ^ 1] + m[1][1:]), c),
                          (m, (c[0], [c[1][0] ^ 1] + c[1][1:])),
                          (((len(m[1]),), m[1]), c)]:
        try:
            oracle.verify(case, 1, bad_m, bad_c)
        except AssertionError:
            continue
        raise AssertionError("oracle accepted a deliberate corruption")
    witness = {path.value: {"shape": found["cancellation/0", path][0],
                      "bits_hex": [f"0x{b:016x}" for b in found["cancellation/0", path][1]]}
               for path in (Probe.DIRECT_MEAN, Probe.DIRECT_CENTER)}
    return outcomes, description, witness


def cli_script():
    lines = ["import phrases", "source is 2 3 reshape 1.0 2.0 3.0 10.0 14.0 18.0",
             # Caller bindings must not capture the imported word's helpers.
             "axes is 99 99", "selected is 77", "keptShape is 42", "keptMean is 9.0",
             "center is numpy.negative"]
    for axis, expected_mean, expected_center in [
        ("0", "1 3 reshape 5.5 8.0 10.5", "2 3 reshape _4.5 _6.0 _7.5 4.5 6.0 7.5"),
        ("_1", "2 1 reshape 2.0 14.0", "2 3 reshape _1.0 0.0 1.0 _4.0 0.0 4.0"),
        ("1", "2 1 reshape 2.0 14.0", "2 3 reshape _1.0 0.0 1.0 _4.0 0.0 4.0"),
    ]:
        lines += [f"recordingAxis is {axis}",
                  "actualMean is recordingAxis phrases.keptMean source",
                  "actualCenter is recordingAxis phrases.center source",
                  f"((times insert ravel numpy.isfinite actualMean) times (times insert ravel numpy.isfinite actualCenter)) times ((actualMean match ({expected_mean})) times (actualCenter match ({expected_center})))"]
    lines += ["2 phrases.center source", "_3 phrases.center source",
              "0.0 numpy.mean source", "0 numpy.mean axis _1 source",
              "numpy.mean axis recordingAxis source", "numpy.mean keepdims source"]
    assert all(len(line) <= 512 for line in lines)
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mojo", default=shutil.which("mojo"), required=not shutil.which("mojo"))
    parser.add_argument("--cli-timeout", type=int, default=600,
                        help="seconds allowed for the CLI replay (default: 600)")
    parser.add_argument("--evidence-dir", type=Path,
                        help="create a new directory for the log and result instead of updating this trial")
    args = parser.parse_args()
    if args.cli_timeout <= 0:
        parser.error("--cli-timeout must be positive")
    mojo = Path(args.mojo).resolve()
    env = os.environ.copy()
    env.update(MODULAR_HOME=str(mojo.parent.parent / "share/max"),
               PATH=str(mojo.parent) + os.pathsep + env["PATH"],
               PYTHONDONTWRITEBYTECODE="1", PYTHONUNBUFFERED="1")
    before = source_hashes()
    expanded, sizes = definitions()
    cases = (*oracle.CASES,
             oracle.Case("pairwise-tail", (2, 129), (0, 1, -2, -1),
                         (1e16, 1., -1e16, 1., 3., -2., .125, 0.), oracle.Contract.BOUNDED))
    summary = {"captured_utc": datetime.now(timezone.utc).isoformat(),
               "revision": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
               "planning_revision": subprocess.check_output(["git", "rev-parse", "project-planning"], cwd=ROOT, text=True).strip(),
               "python": sys.version.split()[0], "platform": sys.platform,
               "source_sha256": {p.name: digest(p) for p in sorted(HERE.iterdir())
                                 if p.suffix in {".py", ".mojo", ".mojj", ".patch"}},
               "retained_sha256": {name: digest(RETAINED / name) for name in ("check.py", "trial.mojo")},
               "production_sha256": before, "phrase_sizes": sizes,
               "contract": "Float64 shapes and all finite bits equal the direct typed reducer; NaN classification only"}
    summary["cli_timeout_seconds"] = args.cli_timeout
    evidence = args.evidence_dir or HERE
    if args.evidence_dir is not None:
        try:
            evidence.mkdir(parents=True)
        except FileExistsError:
            parser.error("--evidence-dir must be a new directory")
    else:
        (HERE / "result.json").unlink(missing_ok=True)
    with (evidence / "verification.log").open("w") as log, tempfile.TemporaryDirectory(prefix=".scratch-", dir=HERE) as temp:
        scratch = Path(temp)
        summary["mojo"] = oracle.run([mojo, "--version"], env, log).strip()
        assert summary["mojo"].startswith("Mojo 1.1.0 ")
        # The shipped rejection is part of the evidence, not an implied public API.
        baseline = scratch / "baseline.mojo"
        baseline.write_text('from std.testing import assert_raises\nimport mojj as jj\n'
                            'def main() raises:\n'
                            '    with assert_raises(contains="requires one argument"):\n'
                            '        _ = jj.Expr["numpy.mean"].dyad(jj.Noun(0), jj.Noun(1.))\n')
        oracle.run([mojo, "run", "-I", ROOT / "src", baseline], env, log)
        overlay = scratch / "prototype"
        shutil.copytree(ROOT / "src", overlay / "src")
        shutil.copytree(ROOT / "bin", overlay / "bin", ignore=shutil.ignore_patterns("__pycache__"))
        oracle.run(["patch", "--batch", "--fuzz=0", "-p1", "-d", overlay,
                    "-i", HERE / "mean-dyad.patch"], env, log)
        changed = [str(p.relative_to(overlay)) for p in sorted((overlay / "src").rglob("*.mojo"))
                   if digest(p) != before[str(p.relative_to(overlay))]]
        assert changed == ["src/mojj/_numpy_verbs.mojo"]
        summary["overlay_changed"] = changed
        summary["overlay_mean_sha256"] = digest(overlay / changed[0])
        source = ["from direct import probe, invalid, boundaries, cancellation",
                  "from trial import noun", f"comptime MEAN = {json.dumps(expanded['keptMean'])}",
                  f"comptime CENTER = {json.dumps(expanded['center'])}", "def main() raises:",
                  "    boundaries[MEAN, CENTER]()", "    cancellation[MEAN, CENTER]()"]
        for case in cases:
            data = ", ".join(hex(oracle.bits(v)) for v in case.values)
            for axis in case.axes:
                source.append(f'    probe[MEAN, CENTER]("{case.name}/{axis}", noun([{data}], {list(case.shape)}), {axis})')
        rejected = 0
        for name, shape, axes in [("scalar", [], [0, -1]), ("vector", [3], [1, -2]),
                                  ("matrix", [2, 3], [2, -3, 9223372036854775807, -9223372036854775808]),
                                  ("rank-three", [2, 3, 4], [3, -4])]:
            data = ", ".join([hex(oracle.bits(4.))] * math.prod(shape))
            for axis in axes:
                source.append(f'    invalid[MEAN, CENTER]("{name}", noun([{data}], {shape}), {axis})')
                rejected += 1
        native = scratch / "replay.mojo"
        native.write_text("\n".join(source) + "\n")
        summary["native"] = []
        for mode in (["--fp-mode", "contract=off"], []):
            output = oracle.run([mojo, "run", *mode, "-I", overlay / "src", "-I", HERE,
                                 "-I", RETAINED, native], env, log, compact=True)
            outcomes, description, witness = check_records(cases, output)
            rejections = [line for line in output.splitlines() if line.startswith("REJECT|")]
            assert len(rejections) == rejected and len(set(rejections)) == rejected
            summary["native"].append({"mode": mode or ["default"], "cases": outcomes,
                                      "rejected_axes": rejections, "description": description,
                                      "cancellation": witness, "oracle_mutations_rejected": 3,
                                      "axis_dtype_shape_and_scope_boundaries": "PASS"})
            log.write(f"PASS: {len(outcomes)} axis cases, {rejected} invalid axes; boundaries and cancellation; {mode or 'default'}.\n")
            log.flush()
        # Use the unchanged real CLI and module loader against the patched copy.
        (scratch / "caller.mojj").write_text(cli_script())
        (scratch / "pixi").write_text("#!" + sys.executable + "\nimport os,sys\n"
            "assert sys.argv[1:] == ['run','mojo','repl'], sys.argv\n"
            f"os.execv({str(mojo)!r}, [{str(mojo)!r}, 'repl'])\n")
        (scratch / "pixi").chmod(0o755)
        env["PATH"] = str(scratch) + os.pathsep + env["PATH"]
        output = oracle.run([sys.executable, overlay / "bin/mojj", "--source-root", HERE,
                             "run", scratch / "caller.mojj"], env, log,
                            timeout=args.cli_timeout, expected_exit=1)
        lines = [line.strip() for line in output.splitlines() if line.strip()]
        assert len(lines) == 9 and all(s in {"1", "True"} for s in lines[:3]), lines
        expected = ["axis out of range", "axis out of range", "axis argument must be an Int or Bool scalar",
                    "requires one argument", "axis requires an integer literal", "incomplete or unsupported J phrase"]
        assert all(fragment in actual for fragment, actual in zip(expected, lines[3:])), lines
        summary["cli"] = {"signed_axis_rebindings": [0, -1, 1], "caller_helper_shadowing": "PASS",
                          "shape_and_values": lines[:3], "expected_diagnostics": lines[3:], "expected_exit": 1}
        assert source_hashes() == before, "production sources changed"
        summary["production_unchanged"] = True
        log.write("PASS: 3 real CLI calls with caller shadowing/rebinding; 6 expected diagnostics.\n")
        (evidence / "result.json").write_text(json.dumps(summary, indent=2, allow_nan=False) + "\n")
    assert not scratch.exists(), "scratch leaked"
    print(f"PASS: {len(cases)} fixtures / {sum(len(c.axes) for c in cases)} signed-axis cases in two FP modes; {rejected} invalid axes; CLI scope/rebinding + 6 diagnostics; production unchanged")


if __name__ == "__main__":
    main()
