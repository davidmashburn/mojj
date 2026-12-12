"""Offline, stdlib-only native/real-CLI experiment; no installs or broad gates.

Run with an existing Mojo 1.1.0 via --mojo. Scratch is task-local and removed
on success or failure. result.json and verification.log retain bounded evidence.
"""
from __future__ import annotations

import argparse
import ast
from dataclasses import dataclass
from datetime import datetime, timezone
from enum import Enum
from fractions import Fraction as F
import hashlib
import itertools
import json
import math
import os
from pathlib import Path
import shlex
import shutil
import signal
import struct
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "bin"))
from mojj_prompt import expand_verbs  # Same alias grouping as the real CLI.


class Contract(str, Enum):
    EXACT_SUM = "exact-sum"
    BOUNDED = "bounded"


class Probe(str, Enum):
    TYPED_MEAN = "typed-mean"
    HOST_CENTER = "host-center"
    PHRASE_MEAN = "phrase-mean"
    PHRASE_CENTER = "phrase-center"
    UNKEPT_CENTER = "unkept-center"


class Unkept(str, Enum):
    ERROR = "error"
    SAME = "same"
    WRONG_SHAPE = "wrong-shape"
    WRONG_VALUES = "wrong-values"


@dataclass(frozen=True)
class Case:
    name: str
    shape: tuple[int, ...]
    axes: tuple[int, ...]
    pattern: tuple[float, ...] = (1., 2., 4., 8., -2., -5.)
    contract: Contract = Contract.EXACT_SUM

    @property
    def values(self):
        return [self.pattern[i % len(self.pattern)] for i in range(math.prod(self.shape))]


CANCELLATION = tuple(v for x in (1e16, 1., -1e16, 1., 3., -2., .125, 0.)
                     for v in (x, 2 * x))
CASES = (
    Case("vector", (4,), (0, -1)),
    Case("empty-vector", (0,), (0, -1)),
    Case("rectangle", (2, 3), (0, 1, -2, -1)),
    Case("tall", (3, 2), (0, -1)),
    Case("square-trap", (2, 2), (-1,), (1., 3., 10., 14.)),
    Case("one-sample-trap", (3, 1), (-1,), (2., 5., 11.)),
    Case("one-recording", (1, 4), (0, -1)),
    Case("one-cell", (1, 1), (0, -1), (-0.,)),
    Case("empty-leading", (0, 3), (0, 1)),
    Case("empty-trailing", (2, 0), (0, -1)),
    Case("empty-both", (0, 0), (0, -1)),
    Case("cube", (2, 3, 4), (0, 1, 2, -3, -2, -1)),
    Case("cube-square-trap", (2, 2, 3), (1,),
         (1., 3., 5., 9., 11., 13., 20., 24., 28., 30., 34., 38.)),
    Case("cube-singleton", (2, 1, 3), (1, -1)),
    Case("cube-empty", (2, 0, 3), (1, 2)),
    Case("rank-four", (2, 1, 3, 2), (0, 2, -2, -1)),
    Case("signed-zero", (2, 3), (0, -1), (-0., -0., -0., 0., -0., 0.)),
    Case("cancellation", (8, 2), (0, -2), CANCELLATION, Contract.BOUNDED),
    Case("near-unit", (2, 17), (0, -1),
         (1. + 2.**-52, 1. - 2.**-43, -1.001, -.999, 1.01), Contract.BOUNDED),
)


def bits(x):
    return struct.unpack("<Q", struct.pack("<d", x))[0]


def unbits(x):
    return struct.unpack("<d", struct.pack("<Q", x))[0]


def coordinates(shape):
    return itertools.product(*(range(d) for d in shape))


def offset(coords, shape):
    index = 0
    for c, d in zip(coords, shape):
        index = index * d + c
    return index


def oracle(case, axis):
    """Exact rational lanes; neither Mojj nor NumPy supplies expectations."""
    selected = axis if axis >= 0 else axis + len(case.shape)
    kept = list(case.shape)
    kept[selected] = 1
    lanes, mapping = [], {}
    for c in coordinates(kept):
        indices = []
        for k in range(case.shape[selected]):
            point = list(c)
            point[selected] = k
            index = offset(point, case.shape)
            mapping[index] = len(lanes)
            indices.append(index)
        lane = [F.from_float(case.values[i]) for i in indices]
        lanes.append((lane, sum(lane, F()) / len(lane) if lane else None))
    return tuple(kept), lanes, mapping


def same(a, b):
    return a[0] == b[0] and len(a[1]) == len(b[1]) and all(
        x == y or (math.isnan(unbits(x)) and math.isnan(unbits(y)))
        for x, y in zip(a[1], b[1]))


def verify(case, axis, mean, center):
    shape, lanes, mapping = oracle(case, axis)
    assert mean[0] == shape and len(mean[1]) == math.prod(shape), (case.name, axis, "mean shape")
    assert center[0] == case.shape and len(center[1]) == len(case.values), (case.name, axis, "center shape")
    unit = F(1, 2**53)
    errors, bounds = [], []
    exact_mean = []
    for (lane, target), raw in zip(lanes, mean[1]):
        actual = unbits(raw)
        if target is None:
            assert math.isnan(actual), (case.name, axis, "empty mean")
            errors.append(F())
            bounds.append(F())
            exact_mean.append(None)
            continue
        assert math.isfinite(actual)
        # n additions is conservative for sequential and pairwise groupings.
        n = len(lane)
        gamma = n * unit / (1 - n * unit)
        sum_bound = gamma * sum(map(abs, lane), F()) / n
        bound = sum_bound + unit * (abs(target) + sum_bound)
        error = abs(F.from_float(actual) - target)
        assert error <= bound, (case.name, axis, "mean bound", actual, target)
        if case.contract is Contract.EXACT_SUM:
            assert raw == bits(float(target)), (case.name, axis, "independent mean bits")
        errors.append(error)
        bounds.append(bound)
        exact_mean.append(str(target))
    max_center_error = F()
    for i, (x, raw) in enumerate(zip(case.values, center[1])):
        j = mapping[i]
        target = lanes[j][1]
        actual = unbits(raw)
        assert target is not None and math.isfinite(actual)
        # Independently verify IEEE subtraction using the observed rounded
        # mean, AND its distance from the exact real centered value.
        assert raw == bits(x - unbits(mean[1][j])), (case.name, axis, "subtraction bits")
        exact_center = F.from_float(x) - target
        error = abs(F.from_float(actual) - exact_center)
        bound = bounds[j] + unit * (abs(exact_center) + bounds[j])
        assert error <= bound, (case.name, axis, "center bound")
        if case.contract is Contract.EXACT_SUM:
            assert raw == bits(x - float(target)), (case.name, axis, "independent center bits")
        max_center_error = max(max_center_error, error)
    return {"max_mean_error": float(max(errors, default=F())),
            "max_center_error": float(max_center_error),
            "max_mean_bound": float(max(bounds, default=F())),
            "exact_mean_sample": exact_mean[:4]}


def definitions():
    expanded, spellings = {}, {}
    for line in (HERE / "phrases.mojj").read_text().splitlines():
        name, phrase = line.split(" is ")
        spellings[name] = phrase
        expanded[name] = expand_verbs(phrase, expanded)
        assert len(expanded[name]) <= 512, (name, "parser limit")
    return expanded, spellings


def run(command, env, log, timeout=300, expected_exit=0, compact=False):
    # Paths in retained evidence are relative/tool basenames for portability.
    rendered = shlex.join(map(str, command)).replace(str(ROOT) + "/", "")
    rendered = rendered.replace(str(Path(command[0]).parent) + "/", "")
    log.write("$ " + rendered + "\n")
    log.flush()
    with subprocess.Popen(command, cwd=ROOT, env=env, text=True,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                          start_new_session=True) as process:
        try:
            output, _ = process.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGTERM)
            try:
                output, _ = process.communicate(timeout=5)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                output, _ = process.communicate()
            log.write(output[-6000:] + f"\nTIMEOUT={timeout}s\n")
            raise RuntimeError("timed out; see verification.log") from None
    if compact and process.returncode == expected_exit:
        log.write("Native stdout omitted here; decoded and checked below before PASS.\n")
        log.write("sha256=" + hashlib.sha256(output.encode()).hexdigest() + "\n")
        log.write("\n".join(line for line in output.splitlines()
                            if line.startswith(("SHAPE|", "REJECT|"))) + "\n")
    else:
        log.write(output[-16000:])
    log.write(f"\nEXIT={process.returncode}\n")
    log.flush()
    assert process.returncode == expected_exit, ("command failed", process.returncode, "see verification.log")
    return output


def parse_records(output):
    records, errors, rejected, shapes = {}, {}, [], {}
    for line in output.splitlines():
        if line.startswith(("RESULT|", "ERROR|")):
            kind, name, path, *rest = line.split("|")
            key = (name, Probe(path))
            assert key not in records and key not in errors, ("duplicate", key)
            if kind == "RESULT":
                shape, values = map(ast.literal_eval, rest)
                records[key] = (tuple(shape), values)
            else:
                errors[key] = "|".join(rest)
        elif line.startswith("REJECT|"):
            rejected.append(line)
        elif line.startswith("SHAPE|"):
            _, name, shape = line.split("|")
            shapes[name] = ast.literal_eval(shape)
    return records, errors, rejected, shapes


def atom(x):
    return repr(float(x)).replace("-", "_")


def literal(shape, values):
    data = " ".join(map(atom, values)) or "0.0"
    return f"({' '.join(map(str, shape))} reshape {data})" if shape else data


def cli_script(records):
    # Same function, different runtime axis, including changing only the axis
    # for the same non-square tensor. Independent native oracles check these
    # expected values before they are used as CLI presentation expectations.
    chosen = [("vector", -1), ("rectangle", 0), ("rectangle", -1),
              ("cube", -2), ("rank-four", 2), ("one-sample-trap", -1),
              ("empty-trailing", -1), ("cancellation", 0)]
    lines = ["import phrases"]
    for name, axis in chosen:
        case = next(c for c in CASES if c.name == name)
        key = f"{name}/{axis}"
        mean = records[key, Probe.PHRASE_MEAN]
        center = records[key, Probe.PHRASE_CENTER]
        values = [unbits(b) for b in mean[1]]
        mean_test = "(numpy.isnan actualMean) match (2 1 reshape 1 1)" if name == "empty-trailing" else f"actualMean match {literal(mean[0], values)}"
        lines += [f"source is {literal(case.shape, case.values)}",
                  f"recordingAxis is {str(axis).replace('-', '_')}",
                  "actualMean is recordingAxis phrases.keptMean source",
                  "actualCenter is recordingAxis phrases.center source"]
        # J-style match is tolerant and accepts unordered NaN comparisons.
        # Check NaN classification explicitly above for an empty mean;
        # require finite values everywhere else before trusting match.
        finite = "times insert ravel numpy.isfinite actualCenter"
        if name != "empty-trailing":
            finite = f"({finite}) times (times insert ravel numpy.isfinite actualMean)"
        lines.append("finite is " + finite)
        expected_center = literal(center[0], [unbits(b) for b in center[1]])
        # match checks extents as well as values, including a rank-1 [1]
        # mean. Comparing its shape with literal 1 would compare a vector
        # with a scalar and falsely reject the correct singleton result.
        lines.append(f"finite times (({mean_test}) times (actualCenter match {expected_center}))")
    lines += ["source is 2 3 reshape 1.0 2.0 3.0 10.0 14.0 18.0",
              "recordingAxis is _1",
              "numpy.mean axis recordingAxis source",
              "recordingAxis numpy.mean source",
              "numpy.mean axis _1 keepdims True source",
              "2 phrases.center source", "_3 phrases.center source"]
    assert all(len(line) <= 512 for line in lines), "CLI parser limit"
    return "\n".join(lines) + "\n", chosen


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mojo", default=shutil.which("mojo"), required=not shutil.which("mojo"))
    args = parser.parse_args()
    mojo = Path(args.mojo).resolve()
    env = os.environ.copy()
    env.update(MODULAR_HOME=str(mojo.parent.parent / "share/max"),
               PATH=str(mojo.parent) + os.pathsep + env["PATH"],
               PYTHONDONTWRITEBYTECODE="1", PYTHONUNBUFFERED="1")
    expanded, spellings = definitions()
    summary = {"captured_utc": datetime.now(timezone.utc).isoformat(),
               "revision": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
               "planning_revision": subprocess.check_output(["git", "rev-parse", "origin/project-planning"], cwd=ROOT, text=True).strip(),
               "python": sys.version.split()[0], "oracle": "stdlib Fraction + IEEE binary64 subtraction",
               "source_sha256": {n: hashlib.sha256((HERE / n).read_bytes()).hexdigest()
                                 for n in ("check.py", "trial.mojo", "phrases.mojj")},
               "phrase_sizes": {n: {"rhs_bytes": len(s), "rhs_chunks": len(s.split()),
                                     "expanded_bytes": len(expanded[n])} for n, s in spellings.items()},
               "cases": []}
    # A failed rerun must not leave an older result claiming success.
    (HERE / "result.json").unlink(missing_ok=True)
    with (HERE / "verification.log").open("w") as log, tempfile.TemporaryDirectory(prefix=".scratch-", dir=HERE) as temp:
        scratch = Path(temp)
        summary["mojo"] = run([mojo, "--version"], env, log).strip()
        assert summary["mojo"].startswith("Mojo 1.1.0 ")
        source = ["from trial import noun, probe, invalid", "",
                  f"comptime MEAN = {json.dumps(expanded['keptMean'])}",
                  f"comptime CENTER = {json.dumps(expanded['center'])}",
                  f"comptime SHAPE = {json.dumps(expanded['keptShape'])}", "", "def main() raises:"]
        expected_keys = set()
        for case in CASES:
            data = ", ".join(hex(bits(v)) for v in case.values)
            for axis in case.axes:
                name = f"{case.name}/{axis}"
                native_name = "cube-interior" if (case.name, axis) == ("cube", 1) else name
                source.append(f'    probe[MEAN, CENTER, SHAPE]("{native_name}", noun([{data}], {list(case.shape)}), {axis})')
                for path in Probe:
                    expected_keys.add((native_name, path))
        invalids = [("scalar", [], [0, -1]), ("vector", [3], [1, -2]),
                    ("matrix", [2, 3], [2, -3]), ("rank-three", [2, 3, 4], [3, -4])]
        for name, shape, axes in invalids:
            data = ", ".join([hex(bits(4.))] * math.prod(shape))
            for axis in axes:
                source.append(f'    invalid[MEAN, CENTER]("{name}", noun([{data}], {shape}), {axis})')
        native = scratch / "replay.mojo"
        native.write_text("\n".join(source) + "\n")
        output = run([mojo, "run", "--fp-mode", "contract=off", "-I", ROOT / "src", "-I", HERE, native],
                     env, log, compact=True)
        records, errors, rejected, shapes = parse_records(output)
        assert set(records) | set(errors) == expected_keys, "missing/extra native probe"
        assert len(rejected) == 8 and len(set(rejected)) == 8
        assert shapes == {"no-ravel": [2, 1, 4, 4]}, shapes
        # Give the special shape control its normal lookup name after parsing.
        for key in list(records):
            if key[0] == "cube-interior":
                records["cube/1", key[1]] = records.pop(key)
        for key in list(errors):
            if key[0] == "cube-interior":
                errors["cube/1", key[1]] = errors.pop(key)
        equivalent = {}
        trap_counts = dict.fromkeys(Unkept, 0)
        traps = {}
        for case in CASES:
            for axis in case.axes:
                name = f"{case.name}/{axis}"
                direct = verify(case, axis, records[name, Probe.TYPED_MEAN], records[name, Probe.HOST_CENTER])
                moved = verify(case, axis, records[name, Probe.PHRASE_MEAN], records[name, Probe.PHRASE_CENTER])
                equivalent_key = (case.name, axis % len(case.shape))
                outputs = [records[name, p] for p in (Probe.TYPED_MEAN, Probe.HOST_CENTER, Probe.PHRASE_MEAN, Probe.PHRASE_CENTER)]
                if equivalent_key in equivalent:
                    assert all(same(a, b) for a, b in zip(outputs, equivalent[equivalent_key]))
                equivalent[equivalent_key] = outputs
                if (name, Probe.UNKEPT_CENTER) in errors:
                    assert errors[name, Probe.UNKEPT_CENTER] == "numpy broadcast shape mismatch"
                    trap = Unkept.ERROR
                else:
                    got, want = records[name, Probe.UNKEPT_CENTER], records[name, Probe.HOST_CENTER]
                    trap = Unkept.SAME if same(got, want) else Unkept.WRONG_SHAPE if got[0] != want[0] else Unkept.WRONG_VALUES
                trap_counts[trap] += 1
                summary["cases"].append({"name": case.name, "axis": axis, "shape": list(case.shape),
                                         "mean_shape": list(outputs[0][0]), "contract": case.contract.value,
                                         "phrase_equals_typed": all(same(a, b) for a, b in zip(outputs[:2], outputs[2:])),
                                         "unkept": trap.value, "typed": direct, "phrase": moved})
                if case.name in {"square-trap", "one-sample-trap", "cube-square-trap"}:
                    assert trap is (Unkept.WRONG_SHAPE if case.name == "one-sample-trap" else Unkept.WRONG_VALUES)
                    traps[name] = {"unkept_shape": list(got[0]), "correct_shape": list(want[0]),
                                   "unkept_values": [unbits(b) for b in got[1]],
                                   "correct_values": [unbits(b) for b in want[1]]}
        witness = {}
        for path in (Probe.TYPED_MEAN, Probe.PHRASE_MEAN, Probe.HOST_CENTER, Probe.PHRASE_CENTER):
            shape, raw = records["cancellation/0", path]
            witness[path] = {"shape": list(shape), "values": [unbits(b) for b in raw],
                             "bits_hex": [hex(b) for b in raw]}
        assert witness[Probe.TYPED_MEAN]["values"] == [.265625, .53125]
        assert witness[Probe.PHRASE_MEAN]["values"] == [.140625, .28125]
        assert not same(records["cancellation/0", Probe.HOST_CENTER], records["cancellation/0", Probe.PHRASE_CENTER])
        summary.update(native_axis_cases=len(summary["cases"]), rejected_axis_cases=len(rejected),
                       no_ravel_shape=shapes["no-ravel"], unkept_counts=trap_counts,
                       shape_traps=traps, cancellation=witness)
        # These controls establish that shape and bit corruption go red at the
        # independent oracle, rather than merely checking agreement of paths.
        case = next(c for c in CASES if c.name == "rectangle")
        mean, center = records["rectangle/1", Probe.TYPED_MEAN], records["rectangle/1", Probe.HOST_CENTER]
        bad_mean = (mean[0], [bits(unbits(mean[1][0]) + 1)] + mean[1][1:])
        bad_center = (center[0], [bits(unbits(center[1][0]) + 1)] + center[1][1:])
        controls = [("mean-shape", ((2,), mean[1]), center),
                    ("mean-bit", bad_mean, center), ("center-bit", mean, bad_center)]
        for label, m, c in controls:
            try:
                verify(case, 1, m, c)
            except AssertionError:
                continue
            raise AssertionError("oracle failed to reject " + label)
        summary["oracle_mutations_rejected"] = [label for label, _, _ in controls]
        cli, chosen = cli_script(records)
        (scratch / "caller.mojj").write_text(cli)
        # The production CLI hardcodes pixi. Dispatch ONLY its REPL launch to
        # the already-installed pinned compiler, preserving cwd=this src.
        (scratch / "pixi").write_text("#!" + sys.executable + "\nimport os,sys\n"
            "assert sys.argv[1:] == ['run','mojo','repl'], sys.argv\n"
            f"os.execv({str(mojo)!r}, [{str(mojo)!r}, 'repl'])\n")
        (scratch / "pixi").chmod(0o755)
        env["PATH"] = str(scratch) + os.pathsep + env["PATH"]
        cli_output = run([sys.executable, ROOT / "bin/mojj", "--source-root", HERE,
                          "run", scratch / "caller.mojj"], env, log, timeout=1200, expected_exit=1)
        lines = [l.strip() for l in cli_output.splitlines() if l.strip()]
        assert len(lines) >= len(chosen) and all(l in {"1", "True"} for l in lines[:len(chosen)]), ("CLI value/shape checks", lines)
        diagnostics = lines[len(chosen):]
        expected = ["axis requires an integer literal", "numpy_mean requires one argument",
                    "incomplete or unsupported J phrase", "transpose axes must be distinct and in range",
                    "transpose axes must be distinct and in range"]
        assert len(diagnostics) == len(expected), diagnostics
        assert all(e in d for e, d in zip(expected, diagnostics)), diagnostics
        summary["cli"] = {"checked": [{"name": n, "axis": a} for n, a in chosen],
                          "outputs": lines[:len(chosen)], "diagnostics": diagnostics, "expected_exit": 1}
        log.write(f"PASS: {len(summary['cases'])} native axis cases, 8 invalid axes, {len(chosen)} CLI cases, 5 CLI diagnostics.\n")
        (HERE / "result.json").write_text(json.dumps(summary, indent=2, allow_nan=False) + "\n")
    assert not list(HERE.glob(".scratch-*")), "scratch leaked"
    print(f"PASS: {summary['native_axis_cases']} native axis cases; 8 invalid; {len(chosen)} CLI cases; 5 diagnostics")


if __name__ == "__main__":
    main()
