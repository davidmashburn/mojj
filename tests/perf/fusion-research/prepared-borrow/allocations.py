"""Count native Mojo allocation requests on macOS with count_mojo_allocs.c interposed."""
import argparse
import csv
import ctypes
from pathlib import Path
import sys

import numpy as np
from timing import load_install, owned_control


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("installation", type=Path)
    parser.add_argument("interposer", type=Path)
    args = parser.parse_args()
    module = load_install(args.installation, "_mojj_alloc_counts")
    counter = ctypes.CDLL(str(args.interposer.resolve()))
    counter.stop_measuring.argtypes = [ctypes.POINTER(ctypes.c_uint64), ctypes.POINTER(ctypes.c_uint64)]
    output = csv.writer(sys.stdout, lineterminator="\n")
    output.writerow(("case", "rows", "columns", "axis", "path", "calls", "bytes"))
    for case in ("tiny", "large", "strided", "nan", "ineligible"):
        rows, columns = (2, 3) if case == "tiny" else (257, 513)
        matrix = np.ones((rows, columns))
        offsets = np.linspace(1., 2., columns)
        if case == "nan":
            matrix[1, 0] = np.nan
        elif case == "strided":
            matrix = matrix[::-1, ::-1]
        elif case == "ineligible":
            offsets = offsets[None, :]
        for axis in (0, 1):
            source = f"numpy_sum axis {axis} numpy_diff axis {axis} A numpy_add v"
            for tag, fn in (("owned", owned_control(module, source)), ("borrow", module.prepare(source))):
                expected = fn(A=matrix, v=offsets)
                calls, nbytes = ctypes.c_uint64(), ctypes.c_uint64()
                counter.start_measuring()
                try:
                    observed = fn(A=matrix, v=offsets)
                finally:
                    counter.stop_measuring(ctypes.byref(calls), ctypes.byref(nbytes))
                assert observed.tobytes() == expected.tobytes()
                assert calls.value > 0 and nbytes.value > calls.value
                output.writerow((case, rows, columns, axis, tag, calls.value, nbytes.value))


if __name__ == "__main__":
    main()
