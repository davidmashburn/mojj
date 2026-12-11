"""Fixture-only AOT binding. No parser, process launch, NumPy, or public API."""
from array import array
import ctypes
from dataclasses import dataclass
import sys

import mojj as jj
from mojj import _native


@dataclass
class Buffer:
    values: object
    shape: tuple[int, ...]


def _view(buffer):
    # Reuse the installed pilot's Float64 conversion and snapshot, including
    # strided native buffers. The explicit shape is validated again in Mojo.
    storage = jj._prepare(buffer.values).storage
    if len(buffer.shape) > 2:
        raise ValueError("fixture descriptors support ranks zero through two")
    if any(type(d) is not int or d < 0 for d in buffer.shape):
        raise ValueError("fixture dimensions must be nonnegative integers")
    if any(d > sys.maxsize for d in buffer.shape):
        raise ValueError("fixture dimensions must fit a native signed index")
    first, second = (buffer.shape + (0, 0))[:2]
    return storage, _native.ArrayView(
        ctypes.addressof(storage), len(storage), len(buffer.shape), first, second
    )


def _copy_output(result):
    assert result.rank == 2 and result.storage == 0
    values = array("d", [0.0]) * (result.first * result.second)
    if values:
        ctypes.memmove(values.buffer_info()[0], result.data, len(values) * values.itemsize)
    return Buffer(values, (result.first, result.second))


class BillableRows:
    def __init__(self, library):
        self.library = ctypes.PyDLL(str(library))  # Same synchronous GIL policy as the pilot.
        self.library.trial_billable_rows.argtypes = [
            ctypes.POINTER(_native.ArrayView), ctypes.c_ssize_t,
            ctypes.POINTER(_native.ArrayResult), _native.BYTE_POINTER, ctypes.c_ssize_t,
        ]
        self.library.trial_billable_rows.restype = ctypes.c_int32
        self.library.trial_release.argtypes = [ctypes.c_size_t]
        self.library.trial_release.restype = None

    def __call__(self, mask, sales):
        mask_owner, mask_view = _view(mask)
        sales_owner, sales_view = _view(sales)
        views = (_native.ArrayView * 2)(mask_view, sales_view)
        result = _native.ArrayResult()
        diagnostic = (ctypes.c_uint8 * _native.DIAGNOSTIC_CAPACITY)()
        code = self.library.trial_billable_rows(
            views, len(views), ctypes.byref(result), diagnostic, len(diagnostic)
        )
        # Both Python snapshots stay alive until the synchronous call finishes.
        _native.check_status(code, diagnostic)
        try:
            return _copy_output(result)
        finally:
            self.library.trial_release(result.owner)


def prepare_billable_rows(library):
    """Bind this already-compiled dyad; this is not a proposed jj.prepare grammar."""
    return BillableRows(library)
