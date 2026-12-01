"""Compare preparing and invoking scalar reductions on a copied Float64 vector."""
import ctypes as c
import json
import math
from pathlib import Path
import statistics
import subprocess
import sys
import tempfile
import time

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
DOUBLE_PTR = c.POINTER(c.c_double)
WORD_PTR = c.POINTER(c.c_ssize_t)
STATIC = """from mojj import Expr

@export
def run(src: Pointer[Float64, ImmutAnyOrigin], n: Int,
        output: Pointer[Float64, MutAnyOrigin]) abi("C") -> Int32:
    try:
        var data = List[Float64](capacity=n)
        for i in range(n):
            data.append(src[unsafe_offset=i])
        output[] = Expr[PHRASE].reduce_owned(data^)
        return 0
    except:
        return 1
"""


def build(source, output):
    subprocess.run(["pixi", "run", "mojo", "build", "--emit", "shared-lib",
                    "--fp-mode", "contract=off", "-I", "src", str(source), "-o",
                    str(output)], cwd=ROOT, check=True, capture_output=True)
    return c.PyDLL(str(output))


def main(work):
    suffix = ".dylib" if sys.platform == "darwin" else ".so"
    runtime = build(HERE / "runtime.mojo", work / ("runtime" + suffix))
    runtime.prepare.argtypes = [c.c_char_p, c.c_ssize_t, WORD_PTR, c.c_ssize_t]
    runtime.prepare.restype = c.c_ssize_t
    runtime.run.argtypes = [WORD_PTR, c.c_ssize_t, DOUBLE_PTR, c.c_ssize_t, DOUBLE_PTR]
    runtime.run.restype = c.c_int32

    for i, (phrase, expected) in enumerate([
        ("sum divide tally", [math.nan, 3., -0.5]),
        ("sum of square", [0., 55., 18.]),
    ]):
        nodes = (c.c_ssize_t * 4096)()
        source = phrase.encode("ascii")
        start = time.perf_counter_ns()
        root = runtime.prepare(source, len(source), nodes, len(nodes))
        runtime_ns = time.perf_counter_ns() - start
        assert root >= 0
        path = work / f"reduction{i}.mojo"
        start = time.perf_counter_ns()
        path.write_text(STATIC.replace("PHRASE", json.dumps(phrase)))
        compiled = build(path, path.with_suffix(suffix))
        compiled.run.argtypes = [DOUBLE_PTR, c.c_ssize_t, DOUBLE_PTR]
        compiled.run.restype = c.c_int32
        compile_ns = time.perf_counter_ns() - start
        for arg, answer in zip([[], [1, 2, 3, 4, 5], [-3, 2, -2, 1]], expected):
            data = (c.c_double * len(arg))(*arg)
            for fn, prefix in [(compiled.run, ()), (runtime.run, (nodes, root))]:
                out = c.c_double()
                assert fn(*prefix, data, len(data), c.byref(out)) == 0
                assert out.value == answer or math.isnan(out.value) and math.isnan(answer)

        data = (c.c_double * 32)(*range(32))
        out = c.c_double()
        result = {}
        for label, fn, prefix in [("compiled", compiled.run, ()),
                                  ("runtime", runtime.run, (nodes, root))]:
            args = (*prefix, data, len(data), c.byref(out))
            batches = []
            for _ in range(7):
                start = time.perf_counter_ns()
                for _ in range(1000):
                    if fn(*args) != 0:
                        raise RuntimeError(f"{label} failed on the timed vector")
                batches.append((time.perf_counter_ns() - start) / 1000)
            result[label] = statistics.median(batches)
        print(json.dumps(dict(phrase=phrase, compile_ns=compile_ns,
                              runtime_prepare_ns=runtime_ns, call_ns=result)))

    invalid = b"sum of )"
    assert runtime.prepare(invalid, len(invalid), nodes, len(nodes)) < 0
    path.write_text(STATIC.replace("PHRASE", json.dumps(invalid.decode())))
    try:
        build(path, path.with_suffix(suffix))
    except subprocess.CalledProcessError as exc:
        assert b"Mojj syntax" in exc.stderr, exc.stderr.decode()
    else:
        raise AssertionError("invalid source compiled")


if __name__ == "__main__":
    if not __debug__:
        sys.exit("Run with assertions enabled to check correctness before timing.")
    with tempfile.TemporaryDirectory() as tmp:
        main(Path(tmp))
