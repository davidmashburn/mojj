"""Time the two gathers in the normal log-CDF order check on installed wheels."""

from __future__ import annotations

import ctypes
from enum import Enum
import importlib.util
from itertools import permutations
import json
import operator
from pathlib import Path
import platform
import shutil
import statistics
import subprocess
import sys
import tempfile
from time import perf_counter_ns

import numpy as np
import scipy
from scipy import special

from check import ROOT, build_probe, check_neighbors, check_order, corpus, run
from coefficients import generate


class Route(Enum):
    BORROW = "borrow"
    COPY = "copy"
    INDEX = "index"


class Layout(Enum):
    CONTIGUOUS = "contiguous"
    REVERSED = "negative-stride"


BLOCKS = 24
REPEATS = 64
SOURCE = "A numpy.take B"


def install(work, route):
    work.mkdir()
    for name in ("src", "python"):
        shutil.copytree(ROOT / name, work / name, ignore=shutil.ignore_patterns(
            "build", "dist", "*.egg-info", "__pycache__",
        ))
    for name in ("THIRD_PARTY_NOTICES.txt", "pixi.toml"):
        shutil.copy2(ROOT / name, work / name)
    if route is Route.COPY:
        # Drop just the direct flat take shortcut. The interpreter then calls
        # ArrayView.noun twice before dispatching the same checked gather.
        path = work / "python/array_runtime.mojo"
        source = path.read_text()
        start = source.index("    if (\n        size == 5 and ArrayStep", source.index("def run_array("))
        stop = source.index("    if (\n        size == 6 and ArrayStep", start)
        assert source[start:stop].count("return _borrow_take(program, views, nviews)") == 1
        path.write_text(source[:start] + source[stop:])
    subprocess.run(["uv", "build", "--wheel", "--python", sys.executable,
                    "--out-dir", "dist", "python"], cwd=work, check=True)
    wheel, = (work / "dist").glob("*.whl")
    target = work / "installed"
    subprocess.run(["uv", "pip", "install", "--no-deps", "--python", sys.executable,
                    "--target", target, wheel], cwd=work, check=True)
    # Keep each wheel's relative imports and ctypes library together.
    spec = importlib.util.spec_from_file_location(
        "_take_" + route.value, target / "mojj/__init__.py",
    )
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    library = module._native.library
    assert Path(library._name).resolve().parent == (target / "mojj").resolve()
    return module, ctypes.cast(library.mojj_python_run_array, ctypes.c_void_p).value


def bind(module):
    evaluate = module.prepare(SOURCE)

    def take(values, indices):
        return evaluate(A=values, B=indices)

    return take


def check_case(module, take, x, values, order, layout):
    before = values.copy(), order.copy()
    adapter_bytes = 0
    arrays = module._arrays
    for indices in (order[:-1], order[1:]):
        owners, _ = arrays._inputs(
            np, ("A", "B"), dict(A=values, B=indices),
            (arrays.Step.NAME, arrays.Step.NAME_INT64),
        )
        assert owners[0].ctypes.data == values.ctypes.data
        copied = owners[1].ctypes.data != indices.ctypes.data
        assert copied == (layout is Layout.REVERSED)
        adapter_bytes += indices.nbytes if copied else 0
        result = take(values, indices)
        assert result.flags.owndata and result.dtype == np.float64
        assert not np.shares_memory(result, values)
        np.testing.assert_array_equal(result.view(np.uint64), values[indices].view(np.uint64))
    check_neighbors(x, values, order, take)
    broken = values.copy()
    broken[order[0]] = 1.
    try:
        check_neighbors(x, broken, order, take)
    except AssertionError as error:
        assert error.args == ((1, x[order[0]].hex()),), error
    else:
        raise AssertionError("missed a reversal")
    np.testing.assert_array_equal(values.view(np.uint64), before[0].view(np.uint64))
    np.testing.assert_array_equal(order, before[1])
    return adapter_bytes


def time_block(x, values, order, take):
    start = perf_counter_ns()
    for _ in range(REPEATS):
        check_neighbors(x, values, order, take)
    return perf_counter_ns() - start


def main():
    if not __debug__:
        raise SystemExit("Run without -O so the checks execute")
    assert (np.__version__, scipy.__version__) == ("2.5.5", "1.18.0")
    x = corpus()
    with np.errstate(all="ignore"):
        reference = special.log_ndtr(x)
    positions = np.argsort(x)
    positions = positions[~np.isnan(x[positions])]
    assert positions.dtype == np.int64
    with tempfile.TemporaryDirectory() as directory:
        (Path(directory) / "central.mojo").write_text(generate())
        _, values = run(build_probe(directory, ["--fp-mode", "contract=off"]), x)
        check_order(x, values)
        reference_drops = np.count_nonzero(reference[positions[:-1]] > reference[positions[1:]])
        builds = {r: install(Path(directory) / r.value, r) for r in (Route.BORROW, Route.COPY)}
        assert len({address for _, address in builds.values()}) == 2
        takes = {r: bind(module) for r, (module, _) in builds.items()}
        takes[Route.INDEX] = operator.getitem
        schedule = list(permutations(Route))
        assert BLOCKS % len(schedule) == 0
        for layout in Layout:
            order = positions if layout is Layout.CONTIGUOUS else positions[::-1].copy()[::-1]
            sizes = {check_case(module, takes[r], x, values, order, layout)
                     for r, (module, _) in builds.items()}
            assert len(sizes) == 1
            for take in takes.values():
                time_block(x, values, order, take)
            blocks = []
            for block in range(BLOCKS):
                routes = schedule[block % len(schedule)]
                elapsed = {r: time_block(x, values, order, takes[r]) for r in routes}
                blocks.append([elapsed[r] for r in Route])
            output = 2 * order[:-1].nbytes
            print(json.dumps(dict(
                platform=platform.platform(), python=platform.python_version(),
                layout=layout.value, input_count=len(x), positions=len(order),
                scipy_reversals=int(reference_drops),
                adapter_bytes=sizes.pop(), extra_noun_bytes=2 * values.nbytes + output,
                native_output_bytes=output, numpy_output_bytes=output, repeats=REPEATS,
                borrow_copy_index_ns=blocks,
                median_copy_over_borrow=statistics.median(b / a for a, b, _ in blocks),
                borrow_beats_copy=sum(a < b for a, b, _ in blocks),
                borrow_beats_index=sum(a < c for a, _, c in blocks),
            )))


if __name__ == "__main__":
    main()
