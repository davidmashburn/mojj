#!/usr/bin/env python3
"""Regenerate the bounded NumPy oracle corpus and its offline Mojo replay."""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from enum import Enum
import json
import math
from pathlib import Path
import struct

import numpy as np


NUMPY_VERSION = "2.5.5"
FIXTURE_DIR = Path(__file__).resolve().parent
PIPELINE_SOURCE = "numpy_sum axis 1 numpy_diff axis 1 (2 3 reshape 1.0 2.0 4.0 3.0 5.0 8.0) numpy_add 10.0 20.0 30.0"
PIPELINE_DESCRIPTION = "monad(numpy_sum axis 1, monad(numpy_diff axis 1, dyad(numpy_add, dyad(shape-reshape, 2 3, 1.0 2.0 4.0 3.0 5.0 8.0), 10.0 20.0 30.0)))"


class Operation(str, Enum):
    ADD = "numpy.add"
    SUBTRACT = "numpy.subtract"
    MULTIPLY = "numpy.multiply"
    DIVIDE = "numpy.divide"
    DIFF = "numpy.diff"
    SUM = "numpy.sum"


BROADCAST_UFUNCS = {
    Operation.ADD: np.add,
    Operation.SUBTRACT: np.subtract,
    Operation.MULTIPLY: np.multiply,
    Operation.DIVIDE: np.divide,
}


class Rejection(str, Enum):
    BROADCAST = "numpy broadcast shape mismatch"
    AXIS = "numpy axis out of range"
    SCALAR_DIFF = "numpy_diff requires an array"


@dataclass(frozen=True)
class Case:
    name: str
    operation: Operation
    y: np.ndarray
    x: np.ndarray | None = None
    axis: int | None = None
    input_from: str | None = None
    note: str = ""
    rejection: Rejection | None = None

    def evaluate(self) -> np.ndarray:
        with np.errstate(all="ignore"):
            if self.operation in BROADCAST_UFUNCS:
                return np.asarray(BROADCAST_UFUNCS[self.operation](self.x, self.y))
            if self.operation is Operation.DIFF:
                if self.axis is None:
                    return np.diff(self.y)
                return np.diff(self.y, axis=self.axis)
            if self.operation is Operation.SUM:
                return np.asarray(np.sum(self.y, axis=self.axis))
        raise AssertionError(self.operation)


def array(values: object, shape: tuple[int, ...] | None = None) -> np.ndarray:
    result = np.array(values, dtype=np.float64)
    return result.reshape(shape) if shape is not None else result


def corpus() -> tuple[list[Case], list[Case]]:
    matrix = array([[1.0, 2.0, 4.0], [8.0, 16.0, 32.0]])
    transpose = array(np.arange(12).reshape(3, 4)).T
    reverse = matrix[::-1, ::-1]
    cube = array(np.arange(24).reshape(2, 3, 4)) / 7.0
    tiny = np.nextafter(np.float64(0.0), np.float64(1.0))
    largest = np.finfo(np.float64).max
    zeros = array([-0.0, 0.0, -0.0, -0.0])
    empty = array([], (2, 0, 3))
    logical_note = "NumPy view is serialized in logical C order; Mojo receives owned contiguous data."
    successes = [
        Case("add_scalar_zeros", Operation.ADD, array(-0.0), array(-0.0)),
        Case("add_scalar_matrix", Operation.ADD, matrix, array(0.25)),
        Case("add_row_broadcast", Operation.ADD, array([0.1, -0.2, 0.3]), matrix),
        Case("add_column_row_broadcast", Operation.ADD, array([[1.0, 2.0, 3.0]]), array([[10.0], [20.0]])),
        Case("add_rank3_broadcast", Operation.ADD, array([1.0, 2.0, 3.0, 4.0], (1, 4, 1)), array([1.0, 2.0, 3.0, 4.0, 5.0, 6.0], (2, 1, 3))),
        Case("add_empty_broadcast", Operation.ADD, array([1.0, 2.0, 3.0], (1, 1, 3)), empty),
        Case("add_materialized_transpose", Operation.ADD, array([0.5, 1.5, 2.5]), transpose, note=logical_note),
        Case("add_materialized_reverse", Operation.ADD, array([0.5, 1.5, 2.5]), reverse, note=logical_note),
        Case("add_special_values", Operation.ADD, array([-0.0, -0.0, 1.0, -np.inf, -np.inf, largest, tiny]), array([-0.0, 0.0, np.nan, np.inf, -np.inf, largest, tiny])),
        Case("diff_vector_default", Operation.DIFF, array([1.0, 3.0, -2.0, 4.0])),
        Case("diff_matrix_axis0", Operation.DIFF, matrix, axis=0),
        Case("diff_matrix_axis_negative2", Operation.DIFF, matrix, axis=-2),
        Case("diff_matrix_default_last", Operation.DIFF, matrix),
        Case("diff_rank3_axis1", Operation.DIFF, cube, axis=1),
        Case("diff_empty_reduced_axis", Operation.DIFF, array([], (0, 3)), axis=0),
        Case("diff_empty_other_axis", Operation.DIFF, empty, axis=2),
        Case("diff_singleton_axis", Operation.DIFF, array([1.0, 2.0], (2, 1)), axis=1),
        Case("diff_materialized_transpose", Operation.DIFF, transpose, axis=0, note=logical_note),
        Case("diff_materialized_reverse", Operation.DIFF, reverse, axis=-1, note=logical_note),
        Case("diff_special_values", Operation.DIFF, array([-0.0, 0.0, -0.0, -0.0, np.nan, np.inf, -np.inf, tiny, 0.0, largest, -largest])),
        Case("sum_scalar_all", Operation.SUM, array(-0.0)),
        Case("sum_scalar_axis0", Operation.SUM, array(-0.0), axis=0),
        Case("sum_scalar_axis_negative1", Operation.SUM, array(-0.0), axis=-1),
        Case("sum_vector_cancellation", Operation.SUM, array([1e16, 1.0, -1e16, 3.0, 0.1, -0.1, 4.0])),
        Case("sum_vector_decimal", Operation.SUM, (array(np.arange(33)) - 16.0) / 7.0),
        Case("sum_matrix_axis0", Operation.SUM, matrix / 7.0, axis=0),
        Case("sum_matrix_axis_negative1", Operation.SUM, matrix / 7.0, axis=-1),
        Case("sum_rank3_axis1", Operation.SUM, cube, axis=1),
        Case("sum_materialized_transpose", Operation.SUM, transpose / 7.0, axis=0, note=logical_note),
        Case("sum_materialized_reverse", Operation.SUM, reverse / 7.0, axis=-1, note=logical_note),
        Case("sum_empty_all", Operation.SUM, empty),
        Case("sum_empty_axis", Operation.SUM, empty, axis=1),
        Case("sum_zero_signs", Operation.SUM, zeros),
        Case("sum_special_columns", Operation.SUM, array([[np.inf, -np.inf, np.nan, tiny], [1.0, -2.0, 3.0, tiny]]), axis=0),
        Case("sum_opposite_infinities", Operation.SUM, array([np.inf, -np.inf])),
    ]

    for operation in (Operation.SUBTRACT, Operation.MULTIPLY, Operation.DIVIDE):
        prefix = operation.name.lower()
        row = array([-0.5, 2.0, -3.0])
        for suffix, x, y in (
            ("scalars", array(-7.0), array(3.0)),
            ("scalar_left", array(-2.0), matrix),
            ("scalar_right", matrix, array(-2.0)),
            ("row_left", row, matrix),
            ("row_right", matrix, row),
            ("rank3", matrix.reshape(2, 1, 3), array([[[-2.0], [3.0]]])),
            ("empty", empty, row),
            ("special", array([-1., 1., 0., -0., -np.inf, np.inf, tiny, largest, np.nan]),
             array([0., -0., -0., 2., np.inf, 0., 2., -2., 1.])),
        ):
            successes.append(Case(f"{prefix}_{suffix}", operation, y=y, x=x))

    source = array([[1.0, 2.0, 4.0], [3.0, 5.0, 8.0]])
    offset = array([10.0, 20.0, 30.0])
    added = np.add(source, offset)
    differences = np.diff(added, axis=1)
    successes += [
        Case("pipeline_add", Operation.ADD, source, offset),
        Case("pipeline_diff_axis1", Operation.DIFF, added, axis=1, input_from="pipeline_add"),
        Case("pipeline_sum_axis1", Operation.SUM, differences, axis=1, input_from="pipeline_diff_axis1"),
    ]

    failures = [
        Case("add_incompatible_trailing_axis", Operation.ADD, array([1.0, 2.0]), matrix, rejection=Rejection.BROADCAST),
        Case("add_incompatible_leading_axis", Operation.ADD, array([1.0, 2.0, 3.0], (3, 1)), matrix, rejection=Rejection.BROADCAST),
        Case("diff_axis_too_high", Operation.DIFF, matrix, axis=2, rejection=Rejection.AXIS),
        Case("diff_axis_too_negative", Operation.DIFF, matrix, axis=-3, rejection=Rejection.AXIS),
        Case("diff_scalar", Operation.DIFF, array(1.0), rejection=Rejection.SCALAR_DIFF),
        Case("sum_axis_too_high", Operation.SUM, matrix, axis=2, rejection=Rejection.AXIS),
        Case("sum_axis_too_negative", Operation.SUM, matrix, axis=-3, rejection=Rejection.AXIS),
        Case("sum_scalar_bad_axis", Operation.SUM, array(1.0), axis=1, rejection=Rejection.AXIS),
    ]
    for operation in (Operation.SUBTRACT, Operation.MULTIPLY, Operation.DIVIDE):
        failures.append(Case(f"{operation.name.lower()}_incompatible", operation,
                             y=array([1., 2.]), x=matrix, rejection=Rejection.BROADCAST))
    return successes, failures


def bits(value: float) -> str:
    return f"0x{struct.unpack('>Q', struct.pack('>d', float(value)))[0]:016x}"


def encoded(value: np.ndarray) -> dict[str, object]:
    return {
        "dtype": str(value.dtype),
        "shape": list(value.shape),
        "bits": [bits(item) for item in value.ravel(order="C")],
    }


def reduction_bounds(case: Case, result: np.ndarray) -> list[float]:
    if case.operation is not Operation.SUM:
        return [0.0] * result.size
    source = case.y
    if source.ndim == 0:
        return [0.0]
    if case.axis is None:
        cells = [source.ravel(order="C")]
    else:
        cells = np.moveaxis(source, case.axis, -1)
        size = source.shape[case.axis]
        cells = cells.reshape((result.size, size))
    bounds = []
    for cell in cells:
        n = len(cell)
        if n < 2 or not np.all(np.isfinite(cell)):
            bounds.append(0.0)
            continue
        magnitude = math.fsum(abs(float(item)) for item in cell)
        if magnitude == 0.0:
            bounds.append(0.0)
            continue
        # Each reduction performs at most n roundings. Four gamma_n terms
        # cover both results and rounding of the bound itself, independent
        # of whether NumPy chooses a pairwise or input-order reduction.
        epsilon = float(np.finfo(np.float64).eps)
        gamma_n = n * epsilon / (1.0 - n * epsilon)
        bounds.append(4.0 * gamma_n * magnitude + 2 * n * math.ulp(0.0))
    return bounds


def record(case: Case) -> dict[str, object]:
    item: dict[str, object] = {
        "name": case.name,
        "operation": case.operation.value,
        "y": encoded(case.y),
    }
    if case.x is not None:
        item["x"] = encoded(case.x)
    if case.axis is not None:
        item["axis"] = case.axis
    if case.input_from is not None:
        item["input_from"] = case.input_from
    if case.note:
        item["note"] = case.note
    return item


def mojo_noun(value: dict[str, object]) -> str:
    patterns = ", ".join(f"UInt64({pattern})" for pattern in value["bits"])
    shape = ", ".join(str(dimension) for dimension in value["shape"])
    pattern_list = f"List[UInt64]([{patterns}])" if patterns else "List[UInt64]()"
    shape_list = f"List[Int]([{shape}])" if shape else "List[Int]()"
    return f"noun({pattern_list}, {shape_list})"


def mojo_call(case: dict[str, object]) -> str:
    phrase = case["operation"].replace(".", "_")
    if "axis" in case:
        axis = str(case["axis"]).replace("-", "_")
        phrase += f" axis {axis}"
    y = case.get("input_from") or mojo_noun(case["y"])
    if "x" in case:
        return f'Expr["{phrase}"].dyad({mojo_noun(case["x"])}, {y})'
    return f'Expr["{phrase}"].monad({y})'


def mojo_bounds(bounds: list[float]) -> str:
    return f"List[Float64]({bounds!r})" if bounds else "List[Float64]()"


def render_replay(successes: list[dict[str, object]], failures: list[dict[str, object]]) -> str:
    lines = [
        '"""Generated by tests/numpy/generate.py; replay needs no NumPy or Python."""',
        "",
        "from std.collections import List",
        "from std.testing import assert_equal, assert_raises",
        "from mojj import Expr",
        "from _checks import check, check_oracle_controls, noun",
        "",
        "",
        "def main() raises:",
        "    check_oracle_controls()",
    ]
    for case in successes:
        lines += [
            f'    # {case["name"]}',
            f'    var {case["name"]} = {mojo_call(case)}',
            f'    check("{case["name"]}", {case["name"]},',
            f'          {mojo_noun(case["expected"])},',
            f'          {mojo_bounds(case["absolute_bounds"])})',
            "",
        ]
    for case in failures:
        lines += [
            f'    # {case["name"]}: NumPy raises {case["error_type"]}.',
            f'    with assert_raises(contains="{case["mojj_error_contains"]}"):',
            f"        _ = {mojo_call(case)}",
            "",
        ]
    pipeline = successes[-1]
    lines += [
        "    # The original qualified, composed literal phrase survives description.",
        f'    assert_equal(Expr["{PIPELINE_SOURCE}"].describe(),',
        f'                 "{PIPELINE_DESCRIPTION}")',
        f'    check("pipeline_literal", Expr["{PIPELINE_SOURCE}"].value(),',
        f'          {mojo_noun(pipeline["expected"])},',
        f'          {mojo_bounds(pipeline["absolute_bounds"])})',
        "",
        f'    print("NumPy {NUMPY_VERSION}: {len(successes)} value cases, {len(failures)} rejection cases, and composed literal passed")',
        "",
    ]
    return "\n".join(lines)


def outputs() -> dict[str, str]:
    successes, failures = corpus()
    success_records = []
    for case in successes:
        result = case.evaluate()
        if result.dtype != np.dtype(np.float64):
            raise AssertionError(f"{case.name}: expected Float64 oracle result")
        item = record(case)
        item["expected"] = encoded(result)
        item["absolute_bounds"] = reduction_bounds(case, result)
        success_records.append(item)
    failure_records = []
    for case in failures:
        item = record(case)
        if case.rejection is None:
            raise AssertionError(f"{case.name}: missing Mojj rejection category")
        item["mojj_error_contains"] = case.rejection.value
        try:
            case.evaluate()
        except (ValueError, np.exceptions.AxisError) as error:
            item["error_type"] = type(error).__name__
            item["error_message"] = str(error)
        else:
            raise AssertionError(f"{case.name}: oracle did not reject input")
        failure_records.append(item)
    document = {
        "numpy_version": NUMPY_VERSION,
        "scope": "Float64 add/subtract/multiply/divide broadcasting, first diff, sum; materialized logical C order",
        "comparison": "Exact bits for broadcast arithmetic, diff and zero-bound sums; NaN class only; sum absolute bound 4*gamma_n*sum(abs(x)) + 2*n*min_subnormal, gamma_n=n*eps/(1-n*eps).",
        "successes": success_records,
        "failures": failure_records,
        "composed_literal": {
            "source": PIPELINE_SOURCE,
            "description": PIPELINE_DESCRIPTION,
            "expected": success_records[-1]["expected"],
            "absolute_bounds": success_records[-1]["absolute_bounds"],
        },
    }
    return {
        "fixtures.json": json.dumps(document, indent=2, allow_nan=False) + "\n",
        "replay.mojo": render_replay(success_records, failure_records),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="fail if checked-in outputs differ")
    parser.add_argument("--output-dir", type=Path, default=FIXTURE_DIR)
    arguments = parser.parse_args()
    if np.__version__ != NUMPY_VERSION:
        parser.error(f"NumPy {NUMPY_VERSION} required; found {np.__version__}")
    generated = outputs()
    if arguments.check:
        mismatches = [name for name, content in generated.items() if not (arguments.output_dir / name).is_file() or (arguments.output_dir / name).read_text() != content]
        if mismatches:
            parser.exit(1, "Out-of-date fixtures: " + ", ".join(mismatches) + "\n")
        print(f"NumPy {NUMPY_VERSION}: fixtures are reproducible")
        return 0
    arguments.output_dir.mkdir(parents=True, exist_ok=True)
    for name, content in generated.items():
        (arguments.output_dir / name).write_text(content)
    print(f"NumPy {NUMPY_VERSION}: wrote {', '.join(generated)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
