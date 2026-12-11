"""Pinned SciPy shape probes, exact elementary oracle, and native lane replay."""

import argparse
from dataclasses import dataclass
from datetime import datetime, timezone
from enum import Enum
from fractions import Fraction
import hashlib
import json
from pathlib import Path
import platform
import subprocess
import tempfile

import numpy as np
import scipy
from scipy.integrate import _quadrature, cumulative_trapezoid, trapezoid


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
SEED = 181021
SCIPY_SOURCE_SHA256 = "350828fd4e972e0d291ae252ce9fcb6c77dd70dae6989e9a80247be4e03091a0"


class Rule(str, Enum):
    TOTAL = "total"
    PREFIX = "prefix"
    PREFIX_ZERO = "prefix-zero"


class Status(str, Enum):
    OK = "ok"
    ERROR = "error"


class Comparison(str, Enum):
    EXACT = "exact-dyadic"
    ROUNDING = "rounding-witness"


@dataclass
class Case:
    name: str
    y: np.ndarray
    x: np.ndarray
    axis: int
    error: str | None = None
    comparison: Comparison = Comparison.EXACT


def case(name, y, x, axis, **kwargs):
    return Case(name, np.array(y, dtype=np.float64), np.array(x, dtype=np.float64), axis, **kwargs)


def recording():
    y = np.array([
        [[3, 2], [4, 1], [6, 3], [5, 4], [4, 2], [9, 5]],
        [[2, 1], [3, 2], [1, 4], [5, 3], [6, 5], [4, 2]],
    ], dtype=np.float64)
    x = np.array([[0, .125, .5, 1.25, 2, 3], [0, .25, .75, 1.5, 2.25, 3.5]])[..., None]
    return y, x


def fixtures():
    y, x = recording()
    for axis in range(3):
        for signed in (axis, axis - 3):
            yield case(f"recording-axis-{signed}", np.moveaxis(y, 1, axis),
                       np.moveaxis(x, 1, axis), signed)
    yield case("ordinary-shared-vector", y, x[0, :, 0], 1)
    yield case("ordinary-vector-lane", y[0, :, 0], x[0, :, 0], -1)
    yield case("clock-per-channel-shared-recordings", y, np.transpose(x, (2, 1, 0)), 1)
    yield case("clock-per-channel-and-recording", y, x * [1, 2], -2)
    for axis in (1, -1):
        yield case(f"matrix-axis-{axis}", y[:, :, 0], x[:, :, 0], axis)
    for axis in (0, -2):
        yield case(f"matrix-transposed-axis-{axis}", y[:, :, 0].T, x[:, :, 0].T, axis)
    yield case("reverse-both", y[:, ::-1], x[:, ::-1], -2)
    yield case("decreasing-clocks", y, x[:, ::-1], 1)
    repeated = x.copy()
    repeated[:, 2] = repeated[:, 1]
    yield case("repeated-clocks", y, repeated, 1)
    nonmonotone = x.copy()
    nonmonotone[:, 3] = nonmonotone[:, 0]
    yield case("nonmonotone-clocks", y, nonmonotone, -2)

    for dims, axis in (
        ((0,), 0), ((1,), -1), ((2, 0, 3), 1), ((2, 1, 3), -2),
        ((0, 4, 3), 1), ((2, 4, 0), -2), ((0, 0, 3), 1),
        ((0, 1, 3), 1), ((2, 3, 0), -1), ((1, 0, 3), 0),
    ):
        selected = axis % len(dims)
        xd = [1] * len(dims)
        xd[selected] = dims[selected]
        yield case(f"degenerate-{dims}-axis-{axis}", np.ones(dims),
                   np.arange(dims[selected]).reshape(xd), axis)
        yield case(f"degenerate-vector-{dims}-axis-{axis}", np.ones(dims),
                   np.arange(dims[selected]), axis)

    rng = np.random.default_rng(SEED)
    for dims, selected in (((7,), 0), ((3, 9), 1), ((11, 2), 0),
                           ((2, 7, 3), 1), ((5, 2, 3), 0), ((2, 3, 6), 2)):
        for trial in range(4):
            xd = list(dims)
            for d in range(len(xd)):
                if d != selected and rng.integers(2):
                    xd[d] = 1
            # Small dyadic data makes every panel and prefix exactly representable.
            xx = np.cumsum(rng.integers(-4, 9, size=xd), axis=selected) / 8
            yy = rng.integers(-32, 33, size=dims) / 8
            for signed in (selected, selected - len(dims)):
                yield case(f"dyadic-{dims}-{trial}-axis-{signed}", yy, xx, signed)

    for name, yy, xx, axis, error in (
        ("scalar-y", 2, [0], 0, "rank 1 through 3"),
        ("rank-four-y", np.ones((1, 2, 3, 4)), np.ones((1, 2, 3, 4)), 2, "rank 1 through 3"),
        ("axis-high", y, x, 3, "axis out of range"),
        ("axis-low", y, x, -4, "axis out of range"),
        ("axis-int-min", y, x, -(2**63), "axis out of range"),
        ("scalar-x", y, 2, 1, "vector or have the same rank"),
        ("rank-two-x", y, x[0], 1, "vector or have the same rank"),
        ("rank-four-x", y, x[None], 1, "vector or have the same rank"),
        ("two-point-vector", y, [0, 1], 1, "exactly one coordinate"),
        ("short-vector", y, np.arange(5), 1, "exactly one coordinate"),
        ("long-vector", y, np.arange(7), 1, "exactly one coordinate"),
        ("singleton-sample-dimension", y, x[:, :1], 1, "exactly one coordinate"),
        ("short-shaped-x", y, x[:, :-1], 1, "exactly one coordinate"),
        ("channel-mismatch", y, np.ones((2, 6, 3)), 1, "existing y lanes"),
        ("lane-expansion", y[:1], x, 1, "existing y lanes"),
        ("zero-lane-mismatch", y[:0], x, 1, "existing y lanes"),
        ("singleton-empty-x", np.ones((2, 1, 3)), [], 1, "exactly one coordinate"),
        ("empty-extra-coordinate", np.ones((2, 0, 3)), [0], 1, "exactly one coordinate"),
    ):
        yield case(name, yy, xx, axis, error=error)

    # A strided SciPy sum differs from Mojj's contiguous per-lane pairwise sum.
    n = 1025
    yy = np.zeros((1, n, 2))
    yy[:, 2:-1:2] = 2
    yy[:, 0] = 2e16
    yy[:, -1] = -2e16
    yield case("strided-cancellation", yy, np.arange(n).reshape(1, n, 1), 1,
               comparison=Comparison.ROUNDING)


def expected_error(c, rule):
    if c.error:
        return c.error
    if rule is not Rule.TOTAL and c.y.shape[c.axis] == 0:
        return "at least one sample"
    return None


def elementary(c, rule):
    """Exact area of each linear segment, accumulated with rational arithmetic.

    Index coordinates directly, without SciPy, NumPy broadcasting or the native
    gather/scatter code. Fractions represent the actual input binary64 numbers.
    """
    axis = c.axis % c.y.ndim
    samples = c.y.shape[axis]
    shape = list(c.y.shape)
    if rule is Rule.TOTAL:
        del shape[axis]
    else:
        shape[axis] = samples - 1 + (rule is Rule.PREFIX_ZERO)
    result = np.empty(shape, dtype=object)
    lane_shape = c.y.shape[:axis] + c.y.shape[axis + 1:]
    for lane in np.ndindex(lane_shape):
        def reading(i):
            at = lane[:axis] + (i,) + lane[axis:]
            x_at = ((i,) if c.x.ndim == 1 else
                    tuple(0 if n == 1 else j for n, j in zip(c.x.shape, at, strict=True)))
            return Fraction(float(c.x[x_at])), Fraction(float(c.y[at]))

        area = Fraction(0)
        if rule is Rule.PREFIX_ZERO:
            result[lane[:axis] + (0,) + lane[axis:]] = area
        for i in range(1, samples):
            left_x, left_y = reading(i - 1)
            right_x, right_y = reading(i)
            # Integral of linear interpolation: width * left + width * rise / 2.
            width = right_x - left_x
            area += width * left_y + width * (right_y - left_y) / 2
            if rule is not Rule.TOTAL:
                j = i if rule is Rule.PREFIX_ZERO else i - 1
                result[lane[:axis] + (j,) + lane[axis:]] = area
        if rule is Rule.TOTAL:
            result[lane] = area
    return result


def scipy_call(c, rule):
    if rule is Rule.TOTAL:
        return np.asarray(trapezoid(c.y, x=c.x, axis=c.axis))
    return np.asarray(cumulative_trapezoid(
        c.y, x=c.x, axis=c.axis, initial=0 if rule is Rule.PREFIX_ZERO else None))


def scipy_probes():
    """Assert acceptance and complete shapes before adopting the narrower contract."""
    y = np.arange(24, dtype=np.float64).reshape(2, 4, 3)
    probes = [
        ("vector", y, (4,), (2, 3), (2, 3, 3)),
        ("same-rank-singleton-lanes", y, (1, 4, 1), (2, 3), (2, 3, 3)),
        ("distinct-recording-grids", y, (2, 4, 1), (2, 3), (2, 3, 3)),
        ("distinct-channel-grids", y, (1, 4, 3), (2, 3), (2, 3, 3)),
        ("full-grid", y, (2, 4, 3), (2, 3), (2, 3, 3)),
        ("lower-rank", y, (4, 1), (2, 3), None),
        ("higher-rank", y, (1, 2, 4, 3), None, None),
        ("scalar", y, (), (2, 3), None),
        ("sample-dimension-one", y, (2, 1, 3), (2, 3), None),
        ("sample-dimension-two", y, (2, 2, 3), None, None),
        ("two-point-vector", y, (2,), (2, 3), None),
        ("short-vector", y, (3,), None, None),
        ("long-sample-dimension", y, (2, 5, 3), None, None),
        ("bad-nonintegrated-extent", y, (2, 4, 2), None, None),
        ("expand-y-lanes", y[:1], (2, 4, 3), None, (2, 3, 3)),
        ("singleton-empty-vector", np.ones((2, 1, 3)), (0,), (2, 3), (2, 0, 3)),
        ("empty-samples", np.ones((2, 0, 3)), (0,), (2, 3), None),
        ("zero-lanes", y[:0], (1, 4, 1), (0, 3), (0, 3, 3)),
    ]
    observations = []
    for name, yy, xd, total_shape, prefix_shape in probes:
        c = case(name, yy, np.arange(int(np.prod(xd))).reshape(xd), 1)
        row = dict(name=name, y_shape=list(yy.shape), x_shape=list(xd), axis=1)
        for rule, expected in ((Rule.TOTAL, total_shape), (Rule.PREFIX, prefix_shape)):
            try:
                value = scipy_call(c, rule)
            except (ValueError, IndexError) as error:
                assert expected is None, (name, rule, str(error))
                row[rule.value] = dict(status=Status.ERROR.value, error=str(error))
            else:
                assert expected == value.shape, (name, rule, expected, value.shape)
                assert value.dtype == np.float64
                row[rule.value] = dict(status=Status.OK.value, shape=list(value.shape), values=value.tolist())
        observations.append(row)
    return observations


def bits(a):
    return " ".join(map(str, np.ascontiguousarray(a).reshape(-1).view(np.int64).tolist()))


def request(c, rule):
    return "|".join((rule.value, str(c.axis), " ".join(map(str, c.y.shape)), bits(c.y),
                     " ".join(map(str, c.x.shape)), bits(c.x)))


def decode(line, expected_shape):
    status, dtype, rank, shape, values = line.split("|")
    assert Status(status) is Status.OK and dtype == "float64", line
    assert int(rank) == len(expected_shape), (rank, expected_shape)
    assert tuple(map(int, shape.split())) == expected_shape, (shape, expected_shape)
    words = np.array([int(v) for v in values.split()], dtype=np.int64)
    assert len(words) == int(np.prod(expected_shape)), (len(words), expected_shape)
    return words.view(np.float64).reshape(expected_shape)


def run(args, **kwargs):
    return subprocess.run(args, cwd=ROOT, check=True, text=True, capture_output=True, **kwargs)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    assert (np.__version__, scipy.__version__) == ("2.5.5", "1.18.0")
    assert sha(Path(_quadrature.__file__)) == SCIPY_SOURCE_SHA256
    probes = scipy_probes()
    cases = list(fixtures())
    assert len({c.name for c in cases}) == len(cases)
    work = [(c, rule) for c in cases for rule in Rule]
    protocol = "\n".join(request(c, rule) for c, rule in work) + "\n"
    snapshots = [(c.y.tobytes(), c.x.tobytes()) for c in cases]
    expected = {}
    for c, rule in work:
        if not expected_error(c, rule):
            exact = elementary(c, rule)
            reference = scipy_call(c, rule)
            assert reference.dtype == np.float64 and reference.shape == exact.shape
            expected[c.name, rule] = exact, reference

    builds = []
    with tempfile.TemporaryDirectory(prefix="mojj-broadcast-trapezoid-") as scratch:
        for mode, flags in (("strict", ["--fp-mode", "contract=off"]), ("default", [])):
            binary = str(Path(scratch) / mode)
            build = run(["pixi", "run", "--frozen", "mojo", "build", *flags, "-I", "src",
                         str(HERE / "replay.mojo"), "-o", binary])
            demo = run([binary]).stdout.strip()
            lines = run([binary, "--replay"], input=protocol).stdout.splitlines()
            assert len(lines) == len(work), (len(lines), len(work))
            counts = {"exact": 0, "rejected": 0, "rounding": 0}
            caller = []
            rounding = []
            vector_control = None
            for (c, rule), line in zip(work, lines, strict=True):
                error = expected_error(c, rule)
                if error:
                    assert line.startswith(Status.ERROR.value + "|") and error in line, (c.name, rule, line)
                    counts["rejected"] += 1
                    continue
                exact, reference = expected[c.name, rule]
                actual = decode(line, exact.shape)
                assert np.all(np.isfinite(actual)), (c.name, rule)
                rounded_exact = np.array(exact.tolist(), dtype=np.float64).reshape(exact.shape)
                if c.comparison is Comparison.EXACT:
                    np.testing.assert_array_equal(actual, rounded_exact, err_msg=f"{mode} {c.name} {rule} elementary")
                    np.testing.assert_array_equal(actual, reference, err_msg=f"{mode} {c.name} {rule} scipy")
                    # Demand exact rational equality, not merely a rounded-oracle match.
                    assert all(Fraction(float(a)) == e for a, e in zip(actual.flat, exact.flat, strict=True))
                    counts["exact"] += 1
                else:
                    if rule is Rule.TOTAL:
                        np.testing.assert_array_equal(actual, [[1008, 1008]])
                        np.testing.assert_array_equal(reference, [[0, 0]])
                        np.testing.assert_array_equal(rounded_exact, [[1022, 1022]])
                        contiguous = trapezoid(c.y[0, :, 0].copy(), x=c.x[0, :, 0].copy())
                        assert contiguous == 1008
                    else:
                        np.testing.assert_array_equal(actual, reference)
                        np.testing.assert_array_equal(actual[:, -1, :], [[0, 0]])
                        np.testing.assert_array_equal(rounded_exact[:, -1, :], [[1022, 1022]])
                    counts["rounding"] += 1
                    rounding.append(dict(rule=rule.value, shape=list(actual.shape),
                        native_final=(actual if rule is Rule.TOTAL else actual[:, -1, :]).tolist(),
                        scipy_final=(reference if rule is Rule.TOTAL else reference[:, -1, :]).tolist(),
                        exact_final=(rounded_exact if rule is Rule.TOTAL else rounded_exact[:, -1, :]).tolist(),
                        scipy_contiguous_lane_total=float(contiguous) if rule is Rule.TOTAL else None,
                        max_absolute_error=max(abs(float(Fraction(float(a)) - e))
                                               for a, e in zip(actual.flat, exact.flat, strict=True))))
                if c.name == "recording-axis-1":
                    caller.append(dict(rule=rule.value, shape=list(actual.shape), values=actual.tolist(),
                                       exact_rationals=[str(e) for e in exact.flat]))
                if c.name == "ordinary-shared-vector" and rule is Rule.TOTAL:
                    vector_control = dict(shape=list(actual.shape), values=actual.tolist())
            assert vector_control is not None
            builds.append(dict(mode=mode, counts=counts, native_controls=demo,
                               compiler_diagnostics=(build.stdout + build.stderr).strip(),
                               recording=caller, ordinary_vector_control=vector_control,
                               rounding_witness=rounding))
    assert snapshots == [(c.y.tobytes(), c.x.tobytes()) for c in cases]
    # Prove the decoder rejects right values with the wrong complete shape/rank/dtype.
    controls = ["ok|float64|1|4|0 0 0 0", "ok|float64|2|1 4|0 0 0 0", "ok|int64|2|2 2|0 0 0 0"]
    for line in controls:
        try:
            decode(line, (2, 2))
        except AssertionError:
            pass
        else:
            raise AssertionError("shape/dtype control unexpectedly accepted")
    result = dict(captured_at=datetime.now(timezone.utc).isoformat(),
        git_head=run(["git", "rev-parse", "HEAD"]).stdout.strip(),
        planning_head=run(["git", "rev-parse", "origin/project-planning"]).stdout.strip(),
        machine=platform.machine(), platform=platform.platform(), python=platform.python_version(),
        mojo=run(["pixi", "run", "--frozen", "mojo", "--version"]).stdout.strip(),
        numpy=np.__version__, scipy=scipy.__version__, scipy_quadrature_sha256=SCIPY_SOURCE_SHA256,
        sources={str(p.relative_to(ROOT)): sha(p) for p in (
            HERE / "trial.mojo", HERE / "replay.mojo", HERE / "check.py", ROOT / "pixi.toml",
            ROOT / "src/mojj/numpy_trapezoid.mojo", ROOT / "src/mojj/scipy_cumulative_trapezoid.mojo",
            ROOT / "src/mojj/_numpy_layout.mojo", ROOT / "src/mojj/_noun_storage.mojo",
            ROOT / "src/mojj/_pairwise_sum.mojo", ROOT / "src/mojj/scientific.mojo")},
        seed=SEED, cases=len(cases), requests_per_build=len(work), protocol_sha256=hashlib.sha256(protocol.encode()).hexdigest(),
        output_negative_controls=len(controls), scipy_shape_probes=probes, builds=builds,
        case_names=[c.name for c in cases],
        limitations=["Finite dyadic fixtures and one cancellation witness; no general error bound or nonfinite sweep.",
                     "Copied lanes and gathered outputs; no performance or allocation-cost measurement.",
                     "Trial only, rank 1-3, fixed y shape, exact sample counts; no public API, phrase or Python binding change."])
    encoded = json.dumps(result, indent=2, allow_nan=False) + "\n"
    if args.output:
        assert args.output.resolve().parent == HERE, "keep retained evidence in this trial directory"
        args.output.write_text(encoded)
        print(json.dumps(dict(output=str(args.output), cases=len(cases), requests_per_build=len(work),
                              builds=[dict(mode=b["mode"], counts=b["counts"]) for b in builds])))
    else:
        print(encoded, end="")


if __name__ == "__main__":
    main()
